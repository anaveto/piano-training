import XCTest

/// Run with tools/test.sh, which plays the part of the keyboard. The steps print "STEP name" for it.
final class UITests: XCTestCase {
    let app = XCUIApplication()
    var training: XCUIElement { app.buttons["Notes and chords by ear"] }

    override func setUp() {
        XCUIDevice.shared.orientation = .portrait
        continueAfterFailure = false
        // Every training would begin with one (testSkills).
        if !name.contains("testSkills") { app.launchArguments = ["-checkUp", "NO"] }
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
    }

    /// It has begun. The count itself is over while a search through a full page still runs, and that search holds up the app.
    var begun: Bool { app.buttons["Pause"].waitForExistence(timeout: 60) }
    /// Which pedal starts and pauses: before the start and in every pause.
    var sign: String { "Press the middle pedal to start. Press it again to pause." }

    func step(_ name: String) { print("STEP \(name)"); fflush(stdout) }

    /// A step that writes what the app has saved while it is closed: goes on when tools/test.sh has done it.
    func outside(_ name: String, line: UInt = #line) {
        guard let file = ProcessInfo.processInfo.environment["STEPS"] else { return XCTFail("tools/test.sh does this step", line: line) }
        func done() -> Int { ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.hasPrefix("STEP \(name)") }.count }
        let before = done(), end = Date.now + 60
        step(name)
        while done() == before, .now < end { usleep(200_000) }
        XCTAssertGreaterThan(done(), before, "\(name) was not done", line: line)
    }

    func see(_ text: String, _ seconds: Double = 15, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: seconds), "not seen: \(text)", line: line)
    }

    func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func any(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
    /// The title of a section, which stands in capitals.
    func title(_ text: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch }

    func plus(_ stepper: Int) { app.steppers.element(boundBy: stepper).buttons.element(boundBy: 1).tap() }

    func minus(_ stepper: Int) { app.steppers.element(boundBy: stepper).buttons.element(boundBy: 0).tap() }

    /// The automatic mode is on from the first start; these tests are about the settings that it takes over. A training is
    /// entered `again` after that: the keyboard may have answered before.
    func manual(again: XCUIElement? = nil, line: UInt = #line) {
        let toggle = app.switches["Automatic"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), line: line)
        XCTAssertEqual(toggle.value as? String, "1", line: line)
        let inner = toggle.switches.firstMatch
        (inner.exists ? inner : toggle).tap()
        guard let again else { return }
        app.navigationBars.buttons.firstMatch.tap()
        enter(again)
    }

    /// Into a training; one that asks begins there and then, the others have a page with settings first.
    func enter(_ button: XCUIElement) {
        button.tap()
        for _ in 0..<20 {
            if app.buttons["Begin"].exists { return app.buttons["Begin"].tap() }
            if app.buttons["Start"].exists { return }
            usleep(250_000)
        }
    }

    /// The labels of what the automatic mode is at, as "Learning F♯4: 1 of 5".
    func standing(_ start: String) -> [String] {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).allElementsBoundByIndex.map(\.label)
        print("STANDING \(found)")
        return found
    }

    func stepper(_ start: String) -> XCUIElement { app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    /// What stands behind the gear of the first page.
    /// Puts first values back: nothing changes until that is confirmed.
    func reset(_ name: String, line: UInt = #line) {
        app.buttons[name].tap()
        XCTAssertTrue(app.alerts["\(name)?"].waitForExistence(timeout: 5), line: line)
        shot("\(name) asked")
        app.alerts.buttons["Reset"].tap()
        sleep(1)
    }

    func home(_ change: () -> Void) {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        change()
        app.buttons["Done"].tap()
        sleep(1)
    }

    func play(_ output: String) { home { app.buttons[output].tap() } }

    var sheet: XCUIElement { app.descendants(matching: .any)["Sheet music"].firstMatch }
    var empty: XCUIElement { app.descendants(matching: .any)["Empty staff"].firstMatch }

    /// Right answers, all answers, per cent.
    func score() -> [Int] {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Score '")).firstMatch
        let label = text.exists ? text.label : ""
        print("SCORE \(label)")
        return label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
    }

    /// First start, defaults, wrong then right answer, sheet music, replay by the sound button, score.
    func testDefaults() {
        XCTAssertFalse(training.isEnabled)
        XCTAssertFalse(app.buttons["Chord notation"].isEnabled)
        shot("no keyboard")
        step("add A")
        see("Connected")
        XCTAssertTrue(training.isEnabled)
        shot("home")
        enter(training)
        manual(again: training)
        see("Play the note")
        XCTAssertEqual(app.steppers.count, 3)
        shot("play the note")
        XCTAssertTrue(empty.exists)
        // Nothing yet, or the keyboard's first answer.
        XCTAssertTrue([[], [0, 1, 0]].contains(score()))
        app.buttons["Play again"].tap()
        see("Incorrect")
        // The keyboard answers each question wrong, then right: only the first answer counts.
        func fits(_ score: [Int]) -> Bool { score.count == 3 && score[0] == 0 && score[1] > 0 && score[2] == 0 }
        XCTAssertTrue(fits(score()))
        shot("incorrect")
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        shot("sheet music")
        XCTAssertTrue(fits(score()))
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.exists)
        see("Incorrect")
        let before = score()
        plus(1)
        let after = score()
        XCTAssertTrue(fits(after) && after[1] >= before[1])
        app.navigationBars.buttons.firstMatch.tap()
        enter(training)
        see("Play the note")
        // The count begins anew; the keyboard may have answered again.
        XCTAssertLessThanOrEqual(score().dropFirst().first ?? 0, 1)
    }

    /// Two notes, keys, no spacing, no repetition, settings kept, landscape.
    func testSettings() {
        step("add A")
        see("Connected")
        enter(training)
        manual(again: training)
        app.buttons["Notes asked, None"].tap()
        see("No chosen note in this range")
        app.buttons["C"].tap()
        see("Play the note")
        app.buttons["E"].tap()
        app.buttons["G"].tap()
        plus(2)
        plus(2)
        see("Play the 3 notes: 0 of 3")
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        shot("three notes")
        app.buttons["Notes asked, All"].tap()
        minus(2)
        minus(2)
        step("perfect")
        minus(1)
        minus(1)
        app.switches["Play the answer"].switches.firstMatch.tap()
        see("0.0 s")
        sleep(6)
        shot("fast")
        app.terminate()
        app.launch()
        see("Connected")
        enter(training)
        see("0.0 s")
        XCTAssertEqual(app.switches["Play the answer"].value as? String, "0")
        XCTAssertEqual(app.switches["Automatic"].value as? String, "0")
        XCUIDevice.shared.orientation = .landscapeLeft
        // Without spacing the notes never stand.
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The questions on the keyboard, everything on the iPad, and the answer shown after a wrong one.
    /// What the keyboard gets stands in the piano log.
    func testSound() {
        step("add A")
        see("Connected")
        play("Everything on the keyboard")
        shot("sound")
        enter(training)
        manual(again: training)
        see("Play the note")
        app.switches["Show answer when incorrect"].switches.firstMatch.tap()
        see("Incorrect")
        XCTAssertTrue(sheet.exists)
        shot("answer shown")
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Incorrect"].exists)
        see("Incorrect")
        app.navigationBars.buttons.firstMatch.tap()
        play("Everything on the iPad")
        sleep(1)
        enter(training)
        see("Incorrect")
        app.navigationBars.buttons.firstMatch.tap()
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        sleep(1)
        app.terminate()
        app.launch()
        see("Connected")
        sleep(1)
        play("Questions on the iPad, your keys on the keyboard")
        sleep(1)
    }

    /// The right answer straight after a wrong one, without waiting for the replay: one note, then two.
    func testEager() {
        step("add A")
        see("Connected")
        step("eager")
        enter(training)
        manual(again: training)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        plus(2)
        see("Play the 2 notes: 0 of 2")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sleep(4)
    }

    func line(_ number: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Line \(number), ")).firstMatch
    }

    /// green, yellow, red, wrong keys
    func colours(_ number: Int) -> [Int] {
        let value = line(number).value as? String ?? ""
        print("COLOURS \(number) \(line(number).label): \(value)")
        // What the signs say has numbers of its own.
        return Array(value.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init).prefix(4))
    }

    /// Looks so many times at most, as long as it is so.
    func hold(_ most: Int, while goes: () -> Bool) {
        var turns = 0
        while turns < most, goes() { turns += 1; usleep(300_000) }
    }

    func accuracy() -> Int {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Accuracy '")).firstMatch
        let label = text.exists ? text.label : ""
        print("ACCURACY \(label)")
        return Int(label.filter(\.isNumber)) ?? -1
    }

    /// Sight reading as it stands after the first start: grade 2, all keys, 60 beats a minute, begun, stopped and gone on
    /// with by the middle pedal. The keyboard plays the first line right with one wrong key, nothing of the second, the
    /// third late, the others right (tools/fakepiano.swift).
    func testReading() {
        XCTAssertFalse(app.buttons["Sight reading"].isEnabled)
        step("add A")
        see("Connected")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        app.buttons["Sight reading"].tap()
        book()
        manual()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("setup")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["60 beats a minute"].exists)
        XCTAssertTrue(stepper("2 in a row").exists)
        XCTAssertTrue(app.staticTexts["Wait in the same key signature"].exists && stepper("4 beats").exists)
        XCTAssertTrue(app.staticTexts["Wait before another key signature"].exists && stepper("8 beats").exists)
        shot("setup below")
        step("pedal")
        // Each number stands there for a second, which a look at the page can miss.
        XCTAssertTrue(begun)
        shot("count")
        // Two in one key, 4 beats between them; then 8 beats, and another key. All of them stand there from the beginning.
        let keys = (1...4).map { line($0).label.components(separatedBy: ", ").last ?? "" }
        func key(_ number: Int) -> String { keys[number - 1] }
        XCTAssertEqual(key(1), key(2))
        XCTAssertNotEqual(key(2), key(3))
        XCTAssertEqual(key(3), key(4))
        sleep(14)
        shot("first line")
        shot("bar")
        shot("second line")
        XCTAssertTrue(app.staticTexts["Count 2"].waitForExistence(timeout: 50))
        shot("wait in the same key")
        // E major and C♯ minor have one signature: 4 beats come between them, too.
        let minors = ["C": "Am", "G": "Em", "D": "Bm", "A": "F♯m", "E": "C♯m", "B": "G♯m", "F♯": "D♯m", "C♯": "A♯m", "F": "Dm", "B♭": "Gm", "E♭": "Cm", "A♭": "Fm", "D♭": "B♭m", "G♭": "E♭m", "C♭": "A♭m"]
        if minors[key(2)] == key(3) || minors[key(3)] == key(2) { XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 50)) } else {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label IN {'Count 5', 'Count 6', 'Count 7', 'Count 8'}")).firstMatch.waitForExistence(timeout: 50))
        }
        shot("wait before another key")
        sleep(14)
        shot("third line")
        hold(150) { !line(4).exists || colours(4)[0] < 8 }
        step("pedal")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 3))
        shot("paused")
        // What is said of the third line, which came late.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ ?% right · [0-9]+ notes late.*'")).firstMatch.exists)
        let left = colours(4), share = accuracy()
        sleep(3)
        XCTAssertEqual(colours(4), left)
        XCTAssertEqual(accuracy(), share)
        app.scrollViews.firstMatch.swipeDown(velocity: .fast)
        app.scrollViews.firstMatch.swipeDown(velocity: .fast)
        sleep(1)
        shot("back at the top")
        let first = colours(1), second = colours(2), third = colours(3)
        XCTAssertEqual(Array(first[1...]), [0, 0, 1])
        XCTAssertGreaterThan(first[0], 10)
        XCTAssertEqual([second[1], second[3]], [0, 0])
        XCTAssertGreaterThan(second[2], 10)
        XCTAssertEqual(Array(third[2...]), [0, 0])
        XCTAssertGreaterThan(third[1], 10)
        step("pedal")
        XCTAssertTrue(begun)
        shot("count again")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 5))
        sleep(6)
        shot("goes on")
        let more = colours(4)
        XCTAssertGreaterThan(more[0], left[0])
        XCTAssertEqual(Array(more[1...]), [0, 0, 0])
        XCTAssertGreaterThan(accuracy(), share)
        step("pedal")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertTrue(app.buttons["Start"].exists)
        // The keys of this session: the second line was not played.
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Most errors"].waitForExistence(timeout: 3))
        XCTAssertGreaterThan(wrong().count, 0)
        shot("errors by key")
        step("pedal")
        XCTAssertTrue(begun)
        XCTAssertEqual(accuracy(), -1)
        for number in 1...4 { XCTAssertEqual(colours(number), [0, 0, 0, 0]) }
        shot("new session")
    }

    /// The switches for what is judged: with timing and wrong keys off, the third line, which the keyboard plays 0.2 s
    /// late, is green, and the wrong key in the first one is not marked.
    func testStrictness() {
        func flip(_ name: String) {
            let toggle = app.switches[name], inner = toggle.switches.firstMatch
            (inner.exists ? inner : toggle).tap()
        }
        step("add A")
        see("Connected")
        app.buttons["Sight reading"].tap()
        book()
        manual()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("setup")
        scroll("Wrong keys")
        shot("strictness")
        see("100 ms early or late")
        see("held up to 125%")
        for name in ["Timing", "Note length", "Rests", "Wrong keys"] { XCTAssertEqual(app.switches[name].value as? String, "1", name) }
        app.steppers["held up to 125%"].buttons.element(boundBy: 1).tap()
        see("held up to 130%")
        flip("Timing")
        flip("Wrong keys")
        XCTAssertFalse(app.staticTexts["100 ms early or late"].exists)
        shot("strictness changed")
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10))
        hold(200) { !line(3).exists || colours(3)[0] < 12 }
        shot("third line without timing")
        let third = colours(3)
        XCTAssertGreaterThan(third[0], 10)
        XCTAssertEqual([third[1], third[3]], [0, 0])
        app.terminate()
        app.launch()
        see("Connected")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        scroll("Note colors")
        see("held up to 130%")
        XCTAssertEqual(["Timing", "Note length", "Rests", "Wrong keys", "Note colors"].map { app.switches[$0].value as? String }, ["0", "1", "1", "0", "1"])
        flip("Note colors")
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10))
        hold(60) { !line(1).exists || colours(1)[0] < 5 }
        XCTAssertGreaterThan(accuracy(), 0)
        shot("without colors")
    }

    /// Grade 10 in minor keys with the metronome on the keyboard, in portrait; the keyboard goes away and comes back.
    func testReadingKeys() {
        step("add A")
        see("Connected")
        play("Everything on the keyboard")
        app.buttons["Sight reading"].tap()
        book()
        manual()
        app.buttons["5.5 (grade 10)"].tap()
        app.buttons["None"].tap()
        XCTAssertFalse(app.buttons["Start"].isEnabled)
        app.buttons["Minor"].tap()
        shot("setup minor")
        app.buttons["Start"].tap()
        see(sign)
        sleep(3)
        XCTAssertFalse(app.staticTexts["Count 4"].exists || app.staticTexts["Count 1"].exists)
        shot("waits for the pedal")
        step("pedal")
        XCTAssertTrue(begun)
        XCTAssertFalse(app.staticTexts[sign].exists)
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 5))
        sleep(14)
        shot("grade 10")
        for number in 1...4 where line(number).exists { XCTAssertTrue(line(number).label.hasSuffix("m"), line(number).label) }
        step("remove A")
        see("Keyboard disconnected")
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        step("add A")
        sleep(2)
        app.buttons["Continue"].tap()
        sleep(15)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("grade 10 landscape")
        XCUIDevice.shared.orientation = .portrait
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        see("Connected")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["5.5 (grade 10)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["5.5 (grade 10)"].isSelected)
        XCTAssertFalse(app.buttons["C"].isSelected)
        XCTAssertTrue(app.buttons["Cm"].isSelected)
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        let waits = app.switches["Wait for the pedal to start"]
        for _ in 0..<32 where !waits.isHittable { app.swipeUp() }
        waits.switches.firstMatch.tap()
        shot("settings, pedal")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Chords: the answer shown and played after a wrong one, then the correct one played again. What the keyboard gets
    /// stands in the piano log.
    func testChordAnswers() {
        step("add A")
        see("Connected")
        play("Everything on the keyboard")
        enter(app.buttons["Chord notation"])
        manual(again: app.buttons["Chord notation"])
        see("Play the chord")
        XCTAssertEqual(app.switches["Play the answer"].value as? String, "0")
        XCTAssertEqual(app.switches["Show answer when incorrect"].value as? String, "0")
        app.switches["Show answer when incorrect"].switches.firstMatch.tap()
        see("Incorrect")
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        shot("chord answer shown")
        see("Play the chord")
        XCTAssertFalse(sheet.exists)
        app.switches["Show answer when incorrect"].switches.firstMatch.tap()
        app.switches["Play the answer"].switches.firstMatch.tap()
        see("Correct")
        shot("chord repeated")
        sleep(4)
        XCUIDevice.shared.orientation = .landscapeLeft
        see("Correct")
        shot("chord repeated landscape")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launch()
        see("Connected")
        enter(app.buttons["Chord notation"])
        see("Play the chord")
        XCTAssertEqual(app.switches["Play the answer"].value as? String, "1")
        XCTAssertEqual(app.switches["Show answer when incorrect"].value as? String, "0")
    }

    /// The bars of the errors: "E♭m: 1 of 2 wrong".
    func wrong() -> [String] {
        let bars = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ' wrong'")).allElementsBoundByIndex.map(\.label)
        print("WRONG \(bars)")
        return bars
    }

    /// The errors of the session and of all time, the progress page, and what is left of them after a new start.
    func testStatistics() {
        step("add A")
        see("Connected")
        enter(app.buttons["Chord notation"])
        manual(again: app.buttons["Chord notation"])
        see("Incorrect")
        XCTAssertTrue(wrong().first?.hasSuffix(": 1 of 1 wrong") == true)
        sleep(14)
        XCTAssertGreaterThan(wrong().count, 2)
        shot("chord errors")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
        shot("chord errors landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        app.buttons["Progress"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        let still = wrong()
        sleep(4)
        XCTAssertEqual(wrong(), still)
        shot("progress")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH ' wrong'")).firstMatch.tap()
        shot("progress of one chord")
        let answers = score()
        app.buttons["Done"].tap()
        see("Play the chord")
        XCTAssertGreaterThan(score().dropFirst().first ?? 0, 2)
        // The keyboard's first answer is always wrong, the second one right: only the first one counts.
        XCTAssertEqual(score().first, 0)
        print("SCORE before \(answers)")
        app.terminate()
        app.launch()
        see("Connected")
        enter(app.buttons["Chord notation"])
        // The session is new: one chord at most.
        XCTAssertLessThan(wrong().count, 2)
        app.buttons["All time"].tap()
        XCTAssertGreaterThan(wrong().count, 2)
        app.navigationBars.buttons.firstMatch.tap()
        enter(app.buttons["Notes and chords by ear"])
        manual(again: app.buttons["Notes and chords by ear"])
        see("Incorrect")
        XCTAssertEqual(wrong().count, 1)
        shot("note errors")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
        shot("note errors landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The five most frequent chords, none twice in a row; the number and the mode are kept.
    func testFrequency() {
        step("add A")
        see("Connected")
        enter(app.buttons["Chord notation"])
        manual(again: app.buttons["Chord notation"])
        see("Play the chord")
        XCTAssertTrue(app.buttons["Chosen"].isSelected)
        app.buttons["Most frequent"].tap()
        see("G   C   D   F   A")
        XCTAssertFalse(app.buttons["Choose chords"].exists)
        shot("five most frequent")
        sleep(35)
        app.steppers.element(boundBy: 1).buttons.element(boundBy: 1).tap()
        see("G   C   D   F   A   Am")
        app.steppers.element(boundBy: 1).buttons.element(boundBy: 1).press(forDuration: 9)
        shot("many")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
        shot("many landscape")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launch()
        see("Connected")
        enter(app.buttons["Chord notation"])
        see("Play the chord")
        XCTAssertTrue(app.buttons["Most frequent"].isSelected)
        app.buttons["Chosen"].tap()
        XCTAssertTrue(app.buttons["Choose chords"].waitForExistence(timeout: 3))
    }

    /// Chords, then the keyboard away and back, then another keyboard that is still selected after a new start.
    func testChords() {
        step("add A")
        see("Connected")
        enter(app.buttons["Chord notation"])
        manual(again: app.buttons["Chord notation"])
        see("Play the chord")
        shot("chord asked")
        see("Incorrect")
        XCTAssertEqual(score(), [0, 1, 0])
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        XCTAssertEqual(score(), [0, 1, 0])
        shot("chord correct")
        app.navigationBars.buttons.firstMatch.tap()
        enter(app.buttons["Chord notation"])
        see("Play the chord")
        XCTAssertLessThan(score().dropFirst().first ?? 0, 2)
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        app.buttons["Choose chords"].tap()
        XCTAssertTrue(app.buttons["Chords, None"].waitForExistence(timeout: 5))
        shot("chord picker")
        app.buttons["Chords, None"].tap()
        app.buttons["Done"].tap()
        see("No chord is chosen")
        app.buttons["Choose chords"].tap()
        for _ in 0..<8 where !(app.buttons["Cm9"].isHittable && app.buttons["Cm9"].frame.maxY < app.frame.height * 0.88) { app.swipeUp(velocity: 400) }
        app.buttons["Cm9"].tap()
        shot("chord picker, one chosen")
        app.buttons["Done"].tap()
        see("Play the chord")
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        shot("minor ninth")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
        shot("chord landscape")
        XCUIDevice.shared.orientation = .portrait
        step("remove A")
        see("Keyboard disconnected")
        step("add A")
        see("Play the chord")
        step("add B")
        app.navigationBars.buttons.firstMatch.tap()
        home {
            app.staticTexts["Piano-B"].tap()
            shot("two keyboards")
        }
        see("Connected")
        step("remove B")
        see("Disconnected")
        shot("keyboard off")
        step("add B")
        see("Connected")
        app.terminate()
        app.launch()
        see("Connected")
        enter(training)
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
    }

    /// Transposing by ear, each kind chosen by hand: the page names both keys; after a mistake it is played where it was heard, then in the new key, and counts once. Then the automatic mode,
    /// whose first tunes sound in both keys.
    func testTransposingByEar() {
        func begin(_ own: String?, _ steps: [String]) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO"] + (own.map { ["-settings", "<" + Data("{\"autoShift\":false,\"shifted\":{\($0)}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"] } ?? [])
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            if own?.contains("phrase:5") == true { shot("home") }
            enter(app.buttons["Transposing by ear"])
        }
        func said(_ text: String, _ seconds: Double = 40, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: seconds), text, line: line)
        }
        let keys = "Heard in .* (major|minor)\\. Play it in .* (major|minor)\\."
        begin(#""kinds":["phrase"],"chosen":["phrase:5"],"spacing":2.5"#, [])
        said(keys)
        said("Play the .* notes: .*")
        shot("phrase asked")
        see("Incorrect")
        shot("phrase wrong")
        XCTAssertEqual(score(), [0, 1, 0])
        said("First in .* (major|minor), as it was heard", 10)
        shot("where it was heard")
        said("Now in .* (major|minor)", 20)
        shot("now in the new key")
        see("Correct", 20)
        said("“.*”")
        shot("phrase right")
        XCTAssertEqual(score(), [0, 1, 0])
        app.buttons["Choose"].tap()
        XCTAssertTrue(app.staticTexts["What to play back"].waitForExistence(timeout: 5))
        shot("choose")
        app.swipeUp()
        shot("choose items")
        app.buttons["Done"].tap()

        // In each kind something is answered at once.
        for (kind, item, title, answer) in [
            ("familiar", "", keys, "“.*”"), ("row", #","chosen":["row:I-V-vi-IV"]"#, keys, "Four chords: .* – .* – .*m – .*"), ("both", #","chosen":["both:2"]"#, keys, "Play it with both hands, in your own way"),
            ("bassed", "", keys, "The whole tune|Phrase 1 of 2.*"), ("chorded", "", keys, "Phrase 1 of 2: its chords"), ("memory", "", keys, "Phrase 1 of .*")] {
            begin("\"kinds\":[\"\(kind)\"]\(item),\"spacing\":2,\"tempo\":160", ["perfect"])
            said(title)
            shot("\(kind) asked")
            said(answer, 90)
            shot("\(kind) further")
        }
        begin(#""kinds":["song"],"spacing":2,"tempo":160"#, ["perfect"])
        said("Heard in .* (major|minor)\\. Play it an? .* (higher|lower)\\.")
        shot("song asked")
        app.buttons["What to do"].firstMatch.tap()
        XCTAssertTrue(any("as much higher or lower as the page says").waitForExistence(timeout: 5))
        shot("song, what to do")

        begin(nil, ["perfect"])
        said("New: “.*”")
        said("Heard in C major\\. Play it in G major\\.")
        shot("automatic, new")
        for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = way
            sleep(12)
            shot("automatic, \(way == .portrait ? "upright" : "on its side")")
        }
        XCTAssertGreaterThan(score().first ?? 0, 0)
        XCTAssertEqual(score().last, 100)
    }

    /// Ear training by itself: C, E and G are shown, then asked until each is known; then the next notes come in.
    /// Playing by ear, chosen by hand: a chord, wrong at first; then a progression, a bass line, a melody and a degree of the scale.
    func testPlayingByEar() {
        func begin(_ own: String, _ steps: [String]) {
            app.terminate()
            let isTune = own.contains("melody"), settings = isTune ? "{\"autoByEar\":false,\"byEar\":{\(own)}}" : "{\"autoNotes\":false,\"asksNotes\":false,\"heard\":{\(own)}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            enter(app.buttons[isTune ? "Playing by ear" : "Notes and chords by ear"])
        }
        func said(_ text: String, _ seconds: Double = 40, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: seconds), text, line: line)
        }
        begin(#""kinds":["chord"],"chosen":["chord:m7:2"],"spacing":2.5"#, [])
        see("Chord")
        shot("chord asked")
        see("Incorrect")
        XCTAssertEqual(score(), [0, 1, 0])
        see("Correct", 20)
        said("[A-G].?m7/[A-G].?")
        shot("chord right")
        XCTAssertEqual(score().last, 0)
        XCTAssertTrue(app.staticTexts["m7 chord, second inversion"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Choose"].tap()
        XCTAssertTrue(app.staticTexts["What to play back"].waitForExistence(timeout: 5))
        shot("choose")
        app.swipeUp()
        app.swipeUp()
        shot("choose items")
        app.buttons["Done"].tap()

        for (name, own, title, answer) in [
            ("progression", #""kinds":["progression"],"chosen":["progression:I-V-vi-IV"]"#, "Progression in .*", "Four chords: .* – .* – .*m – .*"),
            ("bass", #""kinds":["bass"],"chosen":["bass:ii7-V7-Imaj7*2"]"#, "Bass line in .*", ".*m7 – .*7 – .*maj7"),
            ("melody", #""kinds":["melody"],"chosen":["melody:6"],"tempo":120"#, "Melody in .*", "“.*”"),
            ("degree", #""kinds":["degree"],"chosen":["degree:major4","degree:minor3"]"#, "Note in .*", ".*3 in .*: .*"),
            ("interval", #""kinds":["interval"],"chosen":["interval:t9","interval:d3"]"#, "Interval", "M(ajor|inor) (sixth together|third down): .* – .*")] {
            begin(own, ["perfect"])
            said(title)
            said("Play .*")
            shot("\(name) asked")
            said(answer)
            shot("\(name) right")
            XCTAssertEqual(score().last, 100, name)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("interval landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Theory, chosen by hand: a key's signs, a chord wrong at first, a cadence, a scale, a figured bass, and chords for a tune.
    func testTheory() {
        func begin(_ kind: String, _ item: String, _ steps: [String], _ more: String = "") {
            app.terminate()
            let settings = "{\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"\(kind)\"],\"chosen\":[\"\(item)\"]\(more)}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            if kind == "signature" { shot("home") }
            enter(app.buttons["Keys, intervals, analysis"])
        }
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 40), text, line: line)
        }
        begin("numeral", "numeral:major:V7/ii", [], ",\"spacing\":2.5")
        said("Play V7/ii in .* major")
        shot("numeral asked")
        see("Incorrect")
        XCTAssertEqual(score(), [0, 1, 0])
        see("Correct", 20)
        said("[A-G].?7")
        shot("numeral right")
        app.buttons["Choose"].tap()
        XCTAssertTrue(app.staticTexts["What to ask"].waitForExistence(timeout: 5))
        shot("choose")
        app.buttons["Done"].tap()
        // What is asked by its name, found in real pieces and led on has a sum each.
        app.buttons["Progress"].tap()
        let part = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play what is named: '")).firstMatch
        XCTAssertTrue(part.waitForExistence(timeout: 5))
        shot("progress")
        part.tap()
        XCTAssertTrue(app.staticTexts["Right by day: Play what is named"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        for (kind, item, title, answer) in [
            ("signature", "signature:tonic3", "Play the tonic of the major key", "A♭ major"),
            ("far", "far:treble:17", "Play the note, treble clef", "A.?6"),
            ("far", "far:bass:-11", "Play the note, bass clef", "C.?1"),
            ("clef", "clef:tenor:8", "Play the note, tenor clef", "E.?4"),
            ("cadence", "cadence:minor:deceptive", "Play a deceptive cadence in .* minor", ".* – .*"),
            ("scale", "scale:dorian", "Play .* Dorian scale, up to the octave", "([A-G].? ?){8}"),
            ("figures", "figures:4–3", "Play the figured bass in .*", ".* – .*"),
            ("tune", "tune:3", "Find chords for the tune in .*", "“.*”(: .* – .*)?")] {
            begin(kind, item, ["perfect"], ",\"spacing\":2.5")
            said(title)
            if kind == "tune" { XCTAssertTrue(sheet.waitForExistence(timeout: 10)) }
            shot("\(item) asked")
            said(answer)
            sleep(1)
            shot("\(item) right")
            XCTAssertEqual(score().last, 100, kind)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("tune landscape")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
        shot("home landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Theory on passages of real pieces: the coloured chord, what comes after it, the key, the ending, a note outside the chord, and a change of key.
    func testTheoryPassages() {
        for (kind, item, title, answer) in [
            ("made", "made:major:V7", "Which chord is coloured\\? The key is .* major", "V7 in .* major: .*7"),
            ("leads", "leads:major:V7/V", "Which chord comes next\\?", "V7/V leads to V in .* major: .*"),
            ("home", "home:minor", "Which key is this in\\? Play its tonic", ".* minor"),
            ("ending", "ending:half", "How does it end where the notes are coloured\\?", "Half cadence in .*"),
            ("foreign", "foreign:suspension", "The coloured note is not in its chord. What does it do\\?", "Suspension"),
            ("moved", "moved:major:V", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of V")] {
            app.terminate()
            let settings = "{\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"\(kind)\"],\"chosen\":[\"\(item)\"],\"spacing\":4}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            // A choice is tapped; the others are played.
            let isTapped = kind == "foreign"
            for name in ["leave", "add A", "perfect", "silent"] { step(name) }
            see("Connected")
            enter(app.buttons["Keys, intervals, analysis"])
            func said(_ text: String) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 40), text) }
            said(title)
            XCTAssertTrue(app.descendants(matching: .any)["Line 1, bars 1 to 4"].firstMatch.waitForExistence(timeout: 5) || app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Line 1, bars 1 to'")).firstMatch.exists, item)
            sleep(1)
            shot("\(item) asked")
            XCTAssertFalse(app.staticTexts["Correct"].exists, item)
            if isTapped { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'It is held over'")).firstMatch.tap() } else {
                step("loud")
                app.buttons["Play again"].tap()
            }
            said(answer)
            sleep(1)
            shot("\(item) right")
            XCTAssertEqual(score().last, 100, item)
        }
    }

    /// A new chord in the automatic mode: its coloured notes are played first, which counts nowhere; then its name is asked for, and that counts.
    func testTheoryNewChord() {
        let settings = "{\"autoTheory\":true,\"theoryOrder\":[\"made:major:V7\"],\"theory\":{\"isTheory\":true,\"spacing\":3}}"
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A", "perfect", "silent"] { step(name) }
        see("Connected")
        enter(app.buttons["Keys, intervals, analysis"])
        func said(_ text: String) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 90), text) }
        said("Play the coloured notes as one chord")
        sleep(1)
        shot("met")
        let before = standing("Learning ")
        step("loud")
        app.buttons["Play again"].tap()
        said("V7 in .* major: .*7")
        shot("met right")
        // Not in the score, and no step of the chord.
        XCTAssertTrue(score().isEmpty, "\(score())")
        XCTAssertEqual(standing("Learning ").first, before.first)
        said("Which chord is coloured\\? The key is .* major")
        shot("named")
        said("V7 in .* major: .*7")
        shot("named right")
        XCTAssertEqual(score().last, 100)
        XCTAssertNotEqual(standing("Learning ").first, before.first)
    }

    /// By itself: the answer to something new stands there first.
    /// Over which chords, with which notes; the stand-in keyboard plays each fourth note wrong, or all by the rules.
    func testImprovisation() {
        func begin(_ way: String, _ progression: String, _ steps: [String], _ more: String = "") {
            app.terminate()
            let settings = "{\"autoSolo\":false,\"gap\":16,\"gapSame\":16,\"solo\":{\"progressions\":[\"\(progression)\"],\"ways\":[\"\(way)\"],\"goal\":\"own\",\"tempo\":180\(more)}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            if way == "tones" { shot("home") }
            // With minutes of today the last row of the buttons stands below the screen.
            if !app.buttons["Improvisation"].isHittable { app.swipeUp() }
            app.buttons["Improvisation"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'What to play'")).firstMatch.waitForExistence(timeout: 5))
            if way == "tones" { shot("choose") }
            app.buttons["Start"].tap()
            see(sign)
        }
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 60), text, line: line)
        }
        begin("tones", "I-V-vi-IV", [])
        shot("ready")
        step("pedal")
        sleep(9)
        shot("tones")
        // First the app plays alone, then the line is copied, then comes one's own.
        see("Copy the line, the app plays along", 15)
        sleep(1)
        shot("copy")
        see("Your own line now: keep going", 15)
        sleep(1)
        shot("own")
        said(".*: [0-9]+ ?% right · the line: [0-9]+ of [0-9]+ notes · .*notes fit")
        shot("tones said")
        // The pedal stops it, and begins again.
        sleep(8)
        step("pedal")
        see(sign)

        begin("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7", ["exact"], ",\"shows\":false")
        step("pedal")
        sleep(6)
        shot("scale by the symbols")
        said(".*: 100 ?% right · the line: ([0-9]+) of \\1 notes · your own without a gap · .* notes fit")

        begin("guide", "ii7-V7-Imaj7*2", ["exact"])
        step("pedal")
        sleep(6)
        shot("guide")
        said(".*: 100 ?% right · the line: ([0-9]+) of \\1 notes · your own without a gap · .*")

        begin("fours", "ii7-V7-Imaj7*2", ["exact"])
        step("pedal")
        see("The app plays", 5)
        sleep(1)
        shot("the app plays")
        see("You play", 10)
        sleep(1)
        shot("you play")
        said(".*: 100 ?% right · .* notes fit")

        begin("motif", "vi-IV-I-V", ["exact"])
        shot("motif ready")
        step("pedal")
        sleep(6)
        shot("motif")
        said(".*: [89][0-9] ?% right · the line: ([0-9]+) of \\1 notes .*|.*: 100 ?% right · the line: .*")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(8)
        shot("motif landscape")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
        shot("home landscape")
        XCUIDevice.shared.orientation = .portrait
    }
    /// From copying to one's own, by itself: an idea is heard and played back; then one thing of it is changed, then one like it is played. Neither the staff nor
    /// the keys show it while it counts. By hand each of the steps; a plain copy where something is to change.
    func testImitation() {
        func begin(_ goal: String, _ steps: [String], automatic: Bool, _ way: String = "tones") {
            app.terminate()
            let settings = "{\"autoSolo\":\(automatic),\"gap\":8,\"gapSame\":8,\"solo\":{\"progressions\":[\"I-V-vi-IV\"],\"ways\":[\"\(way)\"],\"goal\":\"\(goal)\",\"chosen\":true,\"tempo\":140,\"first\":140}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            if !app.buttons["Improvisation"].isHittable { app.swipeUp() }
            app.buttons["Improvisation"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        }
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 60), text, line: line)
        }
        func isWritten() -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Line'")).firstMatch.exists }
        func marked() -> String { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Keys that fit'")).firstMatch.value as? String ?? "none" }

        for (name, orientation) in [("upright", UIDeviceOrientation.portrait), ("on its side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = .portrait
            begin("copy", ["exact"], automatic: true)
            if name == "upright" { shot("imitation, page") }
            app.buttons["Start"].tap()
            see(sign)
            XCUIDevice.shared.orientation = orientation
            step("pedal")
            see("Listen", 10)
            // Over new chords.
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'one note of each chord'")).firstMatch.exists)
            shot("heard \(name)")
            see("Play it together with the app", 20)
            sleep(1)
            XCTAssertFalse(isWritten())
            shot("together \(name)")
            see("Now alone", 20)
            sleep(1)
            XCTAssertFalse(isWritten())
            XCTAssertEqual(marked(), "")
            shot("alone \(name)")
            said(".*: 100 ?% right · ([0-9]+) of \\1 notes of the idea · (in|from) .*")
            shot("copied \(name)")
        }
        XCUIDevice.shared.orientation = .portrait
        // The first items are copied, then the ones after them; one that was copied comes back to be changed, and then for one like it.
        said("Change its rhythm, and keep its notes|Keep it, but change its last bar|Take it through all the chords")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'two notes of each chord'")).firstMatch.exists)
        shot("changed")
        said(".*: (100|9[0-9]|8[0-9]) ?% right · (another rhythm|another end|the idea in 4 of 4 bars) · .*")
        shot("changed, said")
        see("Now one like it: keep going", 120)
        shot("one like it")
        said(".*: (100|9[0-9]|8[0-9]) ?% right · about as many notes as the idea · without a gap · .*")
        shot("one like it, said")

        begin("change", ["perfect"], automatic: false)
        shot("by hand")
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        said(".*: ([0-4]?[0-9]|50) ?% right · (the rhythm is as it was|the end is as it was|the idea in 1 of 4 bars) · .*")
        shot("a plain copy is no change")
        begin("manner", ["exact"], automatic: false, "scale")
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        said(".*: (100|9[0-9]|8[0-9]) ?% right · about as many notes as the idea · without a gap · .*")
    }

    /// Over whole songs, upright and on its side: a tune whose second half is changed, once as it is asked and once as a plain copy, a tune that is
    /// changed as a whole, and a chorus. The tune does not stand there while it is played, nor the notes that fit, where it counts.
    func testImprovisationSongs() {
        func begin(_ way: String, _ song: String, _ steps: [String], automatic: Bool = false, tempo: Int = 180) {
            app.terminate()
            let settings = "{\"autoSolo\":\(automatic),\"gap\":16,\"gapSame\":16,\"solo\":{\"progressions\":[],\"ways\":[\"\(way)\"],\"songs\":[\"\(song)\"],\"chosen\":true,\"tempo\":\(tempo),\"first\":\(tempo),\"toolProgressions\":0}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            if !app.buttons["Improvisation"].isHittable { app.swipeUp() }
            app.buttons["Improvisation"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        }
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 90), text, line: line)
        }
        /// Whether the tune can be seen, and the keys that are marked.
        func isWritten() -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Tune'")).firstMatch.exists }
        func marked() -> String { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Keys that fit'")).firstMatch.value as? String ?? "none" }

        for (name, orientation) in [("upright", UIDeviceOrientation.portrait), ("on its side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = .portrait
            begin("half", "ewld-201", ["exact"], automatic: true, tempo: 120)
            if name == "upright" { shot("page") }
            app.buttons["Start"].tap()
            see(sign)
            XCUIDevice.shared.orientation = orientation
            step("pedal")
            see("Listen to the tune", 20)
            sleep(2)
            XCTAssertTrue(isWritten())
            shot("tune heard \(name)")
            see("Play the tune as it is", 60)
            sleep(1)
            XCTAssertFalse(isWritten())
            XCTAssertEqual(marked(), "")
            shot("tune first half \(name)")
            see("Change it from here on: keep going", 20)
            sleep(1)
            shot("tune second half \(name)")
            said("Oh! Susanna: 100 ?% right · the first half is the tune · the second is changed · without a gap · ([0-9]+) of \\1 notes fit")
            shot("tune said \(name)")
        }
        XCUIDevice.shared.orientation = .portrait
        begin("half", "ewld-201", ["perfect"])
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        said("Oh! Susanna: 50 ?% right · the first half is the tune · the second is the tune as it was · .*")
        shot("a plain copy")

        begin("varied", "ewld-437", ["exact"])
        shot("chosen by hand")
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        see("Play the tune as it is", 60)
        see("Now change all of it: keep going", 60)
        sleep(1)
        shot("all changed, in three")
        said("The Holly and the Ivy: 100 ?% right · the tune: ([0-9]+) of \\1 notes · the tune is changed · .*without a gap · ([0-9]+) of \\2 notes fit")

        for (name, orientation) in [("upright", UIDeviceOrientation.portrait), ("on its side", .landscapeLeft)] {
            begin("chorus", "ewld-4400", ["exact"], automatic: true, tempo: 200)
            app.buttons["Start"].tap()
            see(sign)
            XCUIDevice.shared.orientation = orientation
            step("pedal")
            see("Listen to its first bars", 20)
            sleep(1)
            shot("chorus heard \(name)")
            see("Play its first bars back", 20)
            see("Improvise: bar 3 of 32", 30)
            shot("chorus \(name)")
            XCTAssertEqual(marked(), "")
            see("Improvise: bar 27 of 32", 60)
            shot("chorus near its end \(name)")
            said("I Wish I Was in Dixie.s Land: 100 ?% right · its first bars: ([0-9]+) of \\1 notes · to the end of the song · without a gap · ([0-9]+) of \\2 notes fit")
            shot("chorus said \(name)")
            XCUIDevice.shared.orientation = .portrait
        }

        // Any song can be chosen.
        XCUIDevice.shared.orientation = .portrait
        begin("chorus", "ewld-4400", [])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Songs'")).firstMatch
        for _ in 0..<8 where !row.isHittable { app.swipeUp(velocity: 500) }
        row.tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("Sonnymoon")
        let song = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sonnymoon For Two'")).firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 5))
        song.tap()
        XCTAssertTrue(song.isSelected)
        shot("a song is chosen")
    }

    func testAutomaticImprovisation() {
        step("add A")
        step("exact")
        see("Connected")
        app.buttons["Improvisation"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Learning One chord in C' AND label ENDSWITH ': 0 of 4'")).firstMatch.waitForExistence(timeout: 5))
        shot("new")
        XCTAssertEqual(standing("Known: ").map { $0.hasPrefix("Known: 0 of ") }, [true])
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES '.*: 100 ?% right .*'")).firstMatch.waitForExistence(timeout: 120))
        shot("said")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Errors by progression'")).firstMatch.waitForExistence(timeout: 5) || app.buttons["Start"].exists)
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Tempo at the very start"].waitForExistence(timeout: 5))
        shot("settings")
        app.buttons["Done"].tap()
        shot("after")
    }
    func testAutomaticTheory() {
        step("add A")
        step("perfect")
        see("Connected")
        enter(app.buttons["Keys, intervals, analysis"])
        // A new question comes without its answer.
        see("Play D")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'New: '")).firstMatch.exists)
        shot("new")
        XCTAssertEqual(standing("Known: ").map { $0.hasPrefix("Known: 0 of ") }, [true])
        sleep(45)
        shot("goes on")
        XCTAssertEqual(score().last, 100)
        XCTAssertGreaterThan(score().first ?? 0, 5)
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.switches["Only chosen kinds and keys"].isHittable { app.swipeUp(velocity: 500) }
        shot("settings")
        app.buttons["Done"].tap()
    }

    /// Finding mistakes: by touch and by pedals and keys, two versions and one, without the page, a check-up, and the settings.
    func testFindingMistakes() {
        func begin(_ own: String, _ steps: [String], checkUp: Bool = false) {
            app.terminate()
            app.launchArguments = ["-checkUp", checkUp ? "YES" : "NO", "-settings", "<" + Data("{\(own)}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            enter(app.buttons["Finding mistakes"])
        }
        func hand(_ step: String) -> String { "\"autoFinding\":false,\"finding\":{\"chosen\":[\"\(step)\"],\"tempo\":120,\"spacing\":3}" }
        func answered(_ seconds: Double = 60, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The first one. ' OR label BEGINSWITH 'The second one. ' OR label BEGINSWITH 'Bar ' OR label == 'Nothing was wrong'")).firstMatch.waitForExistence(timeout: seconds), "no answer", line: line)
        }
        begin(hand("place"), ["silent"])
        see("Which one is wrong, and where?")
        shot("asked")
        app.buttons["First"].tap()
        see("Tap the note, or play its key")
        shot("where")
        let page = app.descendants(matching: .any)["Marked"].firstMatch
        for (x, y) in [(0.5, 0.3), (0.6, 0.3), (0.4, 0.3), (0.5, 0.7), (0.6, 0.7), (0.4, 0.7), (0.7, 0.3), (0.7, 0.7)] where app.staticTexts["Tap the note, or play its key"].exists { page.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        answered(3)
        shot("answer by touch")
        XCTAssertEqual(score().dropFirst().first, 1)

        for (name, seconds) in [("hands", 50.0), ("alone", 60), ("heart", 60)] {
            begin(hand(name), ["perfect", "loud"])
            sleep(4)
            shot("\(name) sounds")
            answered(seconds)
            shot("\(name) right")
            XCTAssertEqual(score().last, 100, name)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        begin(hand("played"), ["silent"])
        see("Which one is wrong, where, and what is it?")
        sleep(3)
        shot("upright and on its side")
        app.buttons["First"].tap()
        XCTAssertTrue(app.buttons["Tune covered"].waitForExistence(timeout: 5))
        shot("kinds")
        app.buttons["Tune covered"].tap()
        answered(3)
        shot("covered")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("settings")
        app.buttons["Done"].tap()

        begin("\"finding\":{\"tempo\":120}", ["perfect", "loud"], checkUp: true)
        XCTAssertTrue(any("Check-up, question 1").waitForExistence(timeout: 15))
        sleep(4)
        shot("check-up")
        sleep(40)
        shot("check-up goes on")
        XCTAssertEqual(score().last, 100)
        XCTAssertGreaterThan(score().first ?? 0, 1)
        app.buttons["What to do"].tap()
        sleep(2)
        shot("guide")
        XCUIDevice.shared.orientation = .portrait
    }

    /// By itself: something new is named first; then intervals, chords and the first notes of the scale come in turns.
    func testAutomaticPlayingByEar() {
        app.terminate()
        // One area by itself, as in Automatic practice: single notes and the others stand in turns on the page.
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        step("leave")
        step("add A")
        step("perfect")
        see("Connected")
        enter(training)
        for _ in 0..<40 where !app.staticTexts["Higher, lower or the same?"].exists { sleep(1) }
        see("Higher, lower or the same?")
        shot("first")
        XCTAssertEqual(standing("Known: ").map { $0.contains(" notes, 0 of ") && $0.hasSuffix(" others") }, [true])
        sleep(60)
        shot("goes on")
        XCTAssertEqual(score().last, 100)
        XCTAssertGreaterThan(score().first ?? 0, 5)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(5)
        shot("goes on landscape")
        XCUIDevice.shared.orientation = .portrait
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Show the first note"].waitForExistence(timeout: 5) || app.staticTexts["Known"].exists)
        for _ in 0..<16 where !app.switches["Show the first note"].isHittable { app.swipeUp(velocity: 500) }
        shot("settings")
        app.buttons["Done"].tap()
    }

    func testAutomaticEar() {
        app.terminate()
        // Single notes alone; how the other questions come in between is in testAutomaticPlayingByEar.
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"heard\":{\"limited\":true,\"kinds\":[]}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        step("leave")
        step("add A")
        see("Connected")
        // The made-up player waits until the page was read.
        step("silent")
        enter(training)
        let new = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'New note: '")).firstMatch
        // It is heard first; its name comes with the first answer.
        see("A new note: play what you hear")
        XCTAssertFalse(new.exists)
        shot("new note")
        XCTAssertFalse(app.buttons["Notes asked, None"].exists || app.staticTexts["Range"].exists)
        XCTAssertEqual(app.steppers.count, 2)
        XCTAssertEqual(standing("Learning ").map { String($0.prefix(11)) }, ["Learning C4", "Learning E4", "Learning G4"])
        XCTAssertEqual(standing("Known: "), ["Known: 0 of 13 notes"])
        step("keys 61")
        see("Incorrect")
        XCTAssertTrue(new.waitForExistence(timeout: 5))
        let named = ["C4": 60, "E4": 64, "G4": 67][String(new.label.suffix(2))]
        XCTAssertNotNil(named, new.label)
        XCTAssertTrue(sheet.exists)
        shot("named")
        // Playing a new note is no answer.
        XCTAssertEqual(score(), [])
        step("perfect")
        step("loud")
        step("keys \(named ?? 60)")
        sleep(25)
        shot("goes on")
        let learning = standing("Learning ")
        // Of 13 or, once the octaves come in, of 36.
        func known() -> String { standing("Known: ")[0].components(separatedBy: " ")[1] }
        XCTAssertEqual(known(), "0")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES 'and [0-9]+ more'")).firstMatch.exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(20)
        shot("goes on landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertNotEqual(standing("Learning "), learning)
        app.terminate()
        app.launch()
        see("Connected")
        enter(training)
        // Not even a hundred right answers make a note known on the first day; one more on the next day does. The first notes need 84 questions, and rows take longer.
        sleep(70)
        XCTAssertEqual(known(), "0")
        shot("first day")
        app.terminate()
        outside("tomorrow")
        app.launch()
        see("Connected")
        enter(training)
        sleep(20)
        XCTAssertGreaterThan(Int(known()) ?? 0, 0)
        shot("next day")
        manual()
        XCTAssertTrue(app.buttons["Notes asked, None"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.steppers.count, 3)
        XCTAssertTrue(standing("Learning ").isEmpty)
        shot("off")
    }

    /// Ear beyond single notes: pairs, notes and chords in one hand, both hands and a bar of a piece; first wrong, then right, on its side and upright.
    func testEarTogether() {
        func begin(_ item: String, _ steps: [String]) {
            app.terminate()
            outside("ear \(item)")
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"spacing\":1.2,\"noteRule\":{\"fresh\":0},\"heard\":{\"limited\":true,\"kinds\":[]}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            enter(training)
        }
        func text(_ pattern: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch }
        let tasks = [("p:third:3", "Play the 3 pairs"), ("m:chord:3", "Play notes and chords"), ("b:12:2", "Play with both hands"), ("r:1", "Play the bar with both hands")]
        for perfect in [false, true] {
            for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = way
                let name = way == .portrait ? "upright" : "on its side"
                for (item, task) in tasks {
                    if perfect {
                        begin(item, ["loud", "perfect"])
                        see("Correct", 20)
                        // The bar above the page follows a moment later.
                        XCTAssertTrue(text("Score .*").waitForExistence(timeout: 5))
                        XCTAssertEqual(score().last, 100)
                        // Bars come from a piece, whose name stands there once they are played.
                        if item == "r:1" { XCTAssertTrue(text(".+: .+, bars? [0-9].*").exists) }
                        shot("\(item) right at once \(name)")
                        continue
                    }
                    begin(item, ["silent"])
                    XCTAssertTrue(text(task + ", the first note stands there: 0 of [0-9]+ notes").waitForExistence(timeout: 20), task)
                    shot("\(item) asked \(name)")
                    // Of a bar one wrong note may be let go (tools/check-course.swift).
                    guard item != "r:1" else { continue }
                    begin(item, ["loud"])
                    see("Incorrect", 20)
                    shot("\(item) wrong \(name)")
                    see("Correct", 20)
                    shot("\(item) right \(name)")
                    XCTAssertEqual(score().last, 0)
                }
            }
        }
    }

    /// Down the page until this switch is there.
    func scroll(_ name: String) { for _ in 0..<16 where !app.switches[name].isHittable { app.swipeUp(velocity: 400) } }

    /// "What to read" on the page before sight reading; back again after it.
    func reading(_ change: () -> Void) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What to read'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.switches["Everything"].waitForExistence(timeout: 10))
        change()
        app.navigationBars["What to read"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
    }

    /// Only the exercises of the book.
    func book() {
        reading { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Only Bach: BachScholar'")).firstMatch.tap() }
        XCTAssertTrue(app.buttons["What to read, Bach exercises"].exists)
    }

    /// What stands above the extracts: what each is from, and its key.
    func captions() -> [(title: String, key: String)] {
        let all = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'quarter notes a minute'")).allElementsBoundByIndex.map(\.label)
        print("CAPTIONS \(all)")
        return all.map { text in
            let lines = text.components(separatedBy: "\n")
            return (lines[0], lines.count > 1 ? lines[1].components(separatedBy: " · ")[0] : "")
        }
    }

    /// Extracts of one style in two chosen keys, two in a row in each; the selection is saved under a name. The keyboard
    /// plays the first one right with one wrong key and leaves the second out.
    func testExtracts() {
        step("add A")
        see("Connected")
        app.buttons["Sight reading"].tap()
        manual()
        reading {
            shot("what to read")
            app.buttons["Only Ragtime"].tap()
            app.buttons["Open Ragtime"].tap()
            let joplin = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Joplin'")).firstMatch
            for _ in 0..<4 where !joplin.waitForExistence(timeout: 3) { app.swipeUp(velocity: 400) }
            XCTAssertTrue(joplin.exists)
            shot("one style")
            for _ in 0..<8 where !app.buttons["Save this selection"].isHittable { app.swipeUp() }
            shot("filters")
            app.buttons["Save this selection"].tap()
            app.textFields["Name"].typeText("Rags")
            app.alerts.buttons["Save"].tap()
            XCTAssertTrue(app.buttons["Rags"].waitForExistence(timeout: 3))
            shot("saved")
        }
        XCTAssertTrue(app.buttons["What to read, Rags"].exists)
        for _ in 0..<12 { app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'to '")).firstMatch.buttons.element(boundBy: 1).tap() }
        app.buttons["None"].tap()
        for key in ["E♭", "F♯m"] { app.buttons[key].tap() }
        shot("setup")
        step("pedal")
        XCTAssertTrue(begun)
        shot("count")
        let first = captions()
        XCTAssertFalse(first.isEmpty)
        let rags = ["Eubie Blake", "Euday Bowman", "George Barnard", "George Botsford", "Henry Lodge", "Homer Denney", "James Reese Europe", "James Scott", "Joplin", "Joseph Lamb", "May Aufderheide", "Percy Wenrich", "Tom Turpin", "Various", "William Bolcom", "Zez Confrey"]
        for (title, key) in first {
            XCTAssertTrue(rags.contains { title.hasPrefix($0 + ": ") }, title)
            XCTAssertTrue(["E♭", "F♯m"].contains(key), key)
        }
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 5))
        hold(200) { !line(2).exists || colours(1)[0] < 8 }
        shot("first extract")
        XCTAssertGreaterThan(accuracy(), 70)
        sleep(20)
        shot("goes on")
        let more = captions()
        XCTAssertTrue(more.allSatisfy { ["E♭", "F♯m"].contains($0.key) })
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        see("Connected")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["What to read, Rags"].waitForExistence(timeout: 10))
    }

    /// Hymns and chorales on two, three and four staves, played as written.
    func testFourParts() {
        for (mark, words) in [("three staves", "on three staves"), ("four staves", "on four staves"), ("alto and tenor clefs", "alto and tenor clefs")] {
            app.terminate()
            let settings = "{\"autoKeys\":false,\"levelHigh\":100,\"gap\":1,\"gapSame\":1,\"sightKeys\":[4,18],\"reading\":{\"marks\":[\"\(mark)\"]}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["add A", "exact"] { step(name) }
            see("Connected")
            app.buttons["Sight reading"].tap()
            step("pedal")
            let title = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 15), mark)
            shot("\(mark), count")
            hold(200) { !line(1).exists || colours(1)[0] < 8 }
            shot(mark)
            XCTAssertGreaterThan(accuracy(), 90, mark)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A passage that is done in all keys comes from memory: half of its notes hidden in its first turn; each appears when it is played.
    func testByHeart() {
        app.terminate()
        let settings = #"{"gap":1,"gapSame":1,"passageRule":{"known":2,"nextDay":false,"few":1,"start":1,"firm":2,"distance":0},"playing":{"first":100,"apart":false,"varied":0,"within":false}}"#
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["add A", "exact"] { step(name) }
        see("Connected")
        app.buttons["Learn a piece"].tap()
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        step("keys 60 62 64 65+69")
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Eighth"].tap()
        step("keys 67 65 64 62 60 62 64 65")
        XCTAssertTrue(app.staticTexts["Bar 3, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["0 of 16 known · not clean yet"].waitForExistence(timeout: 5))
        app.terminate()
        outside("every key")
        app.launch()
        see("Connected")
        app.buttons["Learn a piece"].tap()
        XCTAssertTrue(app.staticTexts["0 of 16 known · not clean yet"].waitForExistence(timeout: 5))
        shot("in the list")
        step("pedal")
        let hidden = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'by heart'")).firstMatch
        XCTAssertTrue(hidden.waitForExistence(timeout: 90))
        shot("by heart")
        for number in 1...6 { sleep(4); shot("by heart, \(number)") }
        XCTAssertGreaterThan(accuracy(), 90)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("after")
    }

    /// What brought no gain for days comes as the part that goes wrong: some notes of a scale, some bars of a passage.
    func testSmallerPart() {
        app.terminate()
        let settings = #"{"gap":1,"gapSame":1,"playing":{"first":100,"apart":false,"varied":0,"within":false},"options":{"shaded":0},"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"]}}"#
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["add A", "exact"] { step(name) }
        see("Connected")
        app.buttons["Learn a piece"].tap()
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        step("keys 60 62 64 65+69")
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Eighth"].tap()
        step("keys 67 65 64 62 60 62 64 65")
        XCTAssertTrue(app.staticTexts["Bar 3, press the next notes"].waitForExistence(timeout: 10))
        step("keys 64 62 60 62 64 65 67 65")
        XCTAssertTrue(app.staticTexts["Bar 4, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["0 of 16 known · not clean yet"].waitForExistence(timeout: 5))
        app.terminate()
        outside("one place")
        app.launch()
        see("Connected")
        app.buttons["Learn a piece"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'where it goes wrong'")).firstMatch.waitForExistence(timeout: 10))
        sleep(12)
        shot("a passage")
        XCTAssertGreaterThan(accuracy(), 90)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("Scales and exercises")
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'only the notes where it goes wrong'")).firstMatch.waitForExistence(timeout: 10))
        sleep(14)
        shot("a scale")
        XCTAssertGreaterThan(accuracy(), 90)
    }

    /// The area of Sight reading in free tempo, by itself in Automatic practice. The music stands still in the middle of what the test keyboard
    /// plays: that bar comes once more, and where it happens again it becomes an exercise.
    func testFreeReading() {
        app.terminate()
        let others = ["solo", "mistakes", "notes", "byEar", "shift", "chords", "theory", "harmony", "leads", "spare", "rhythm", "technique", "passages"].map { "\"\($0)\"" }.joined(separator: ",")
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"practiceWithout\":[\(others)],\"practiceWithoutAreas\":[\"keys\"]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        step("add A")
        see("Connected")
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 5))
        shot("card")
        app.buttons["Begin now"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'in free tempo'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' right · ' AND label CONTAINS 'once more: bar'")).firstMatch.waitForExistence(timeout: 40))
        shot("once more")
        let made = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'wrong again: now an exercise in “Learn a piece”, bar'")).firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 90))
        shot("made")
        sleep(12)
        step("pedal")
        shot("a break")
    }

    /// Only the right hand is played: the bars with a left hand go wrong, and in a break they become an exercise in Pieces.
    func testMakeExercise() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(#"{"gap":4,"gapSame":4}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        step("add A")
        see("Connected")
        step("upper")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["What to read, Everything"].waitForExistence(timeout: 10))
        step("pedal")
        let make = app.buttons["Make an exercise"].firstMatch
        for _ in 0..<4 where !make.exists {
            sleep(25)
            step("pedal")
            if !make.waitForExistence(timeout: 4) { step("pedal") }
        }
        XCTAssertTrue(make.exists)
        shot("a break")
        make.tap()
        let made = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'In “Learn a piece”: bar'")).firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 5))
        shot("made")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Learn a piece"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'not clean yet'")).firstMatch.waitForExistence(timeout: 5))
        shot("in Pieces")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 10))
        shot("in Automatic practice")
    }

    /// The automatic mode with everything: extracts of several styles near the first level, each in the key of the course.
    /// The bars disappear, five seconds to look at each exercise first.
    func testAutomaticExtracts() {
        app.terminate()
        let settings = #"{"hidesPlayed":true,"look":5,"gap":0,"gapSame":0,"silentBars":1,"clickBars":1}"#
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        step("add A")
        see("Connected")
        step("upper")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["What to read, Everything"].waitForExistence(timeout: 10))
        shot("setup")
        app.swipeUp()
        shot("while reading")
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.waitForExistence(timeout: 15))
        var titles: Set<String> = [], keys: Set<String> = []
        for part in 0..<8 {
            for (title, key) in captions() { titles.insert(title); keys.insert(key) }
            shot("part \(part)")
            sleep(9)
        }
        print("TITLES \(titles.sorted()) KEYS \(keys.sorted())")
        XCTAssertGreaterThan(titles.count, 1)
        XCTAssertTrue(keys.isSubset(of: ["C", "Am"]), "\(keys)")
        XCTAssertGreaterThan(accuracy(), 20)
        // The levels by day, and what is harder than its level.
        app.terminate()
        outside("levels")
        app.launch()
        open("Past 7 days")
        app.buttons["Statistics"].tap()
        let reading = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sight reading: '")).firstMatch
        for _ in 0..<6 where !(reading.exists && reading.isHittable) { app.swipeUp(velocity: 400) }
        reading.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Level that you read'")).firstMatch.waitForExistence(timeout: 5))
        shot("levels")
        app.swipeUp(velocity: 400)
        XCTAssertTrue(app.staticTexts["Leaps"].waitForExistence(timeout: 5))
        shot("own results")
    }

    /// Songs in another key than written, with the singer from the app, and settings of an older version that had a share for swing; what is said of dynamics, melody and pedal; to hear an
    /// exercise again. Then one hand with the app at the other one.
    func testReadingOptions() {
        func begin(_ settings: String, _ steps: [String]) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
            app.buttons["Sight reading"].tap()
        }
        func text(_ part: String, _ seconds: Double = 60, line: UInt = #line) {
            let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: seconds), part, line: line)
            print("TEXT \(found.label)")
        }
        begin(#"{"saysWhy":true,"reading":{"kinds":["Accompaniment"]},"options":{"swing":67,"swingsAll":true,"sings":true,"transposes":true,"shift":2,"dynamics":"Shown","melody":"Counts","pedal":"Shown"}}"#, ["exact", "sings"])
        XCTAssertTrue(app.buttons["What to read, Everything with Accompaniment"].waitForExistence(timeout: 10))
        for name in ["Melody louder"] {
            for _ in 0..<24 where !app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.isHittable { app.swipeUp(velocity: 400) }
            shot(name)
        }
        step("pedal")
        text(", a whole step up", 20)
        text("The app plays the singer’s line")
        shot("song")
        // The keyboard plays the right hand louder.
        text(" louder · ")
        shot("said")
        sleep(12)
        let right = accuracy()
        XCTAssertGreaterThan(right, 85)
        step("pedal")
        let again = app.buttons["As you played it"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        again.tap()
        sleep(1)
        shot("heard again")
        app.buttons["As written"].firstMatch.tap()
        sleep(2)
        app.buttons["As written"].firstMatch.tap()
        step("pedal")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        XCTAssertFalse(again.exists)

        begin(#"{"options":{"hands":0,"accompanied":true,"dynamics":"Off"}}"#, ["upper"])
        step("pedal")
        text("The app plays the", 20)
        sleep(25)
        shot("one hand")
        XCTAssertGreaterThan(accuracy(), 90)
    }

    /// Technique by hand: what is chosen comes in the chosen keys and the order that is set, over several lines, and is judged.
    func testTechnique() {
        step("add A")
        see("Connected")
        shot("home")
        app.buttons["Scales and exercises"].tap()
        manual()
        for name in ["Harmonic minor", "Dorian", "Major triad"] {
            for _ in 0..<4 where !app.buttons[name].firstMatch.isHittable { app.swipeUp(velocity: 400) }
            app.buttons[name].firstMatch.tap()
        }
        shot("notes")
        for _ in 0..<16 where !app.buttons["Block chords"].isHittable { app.swipeUp(velocity: 400) }
        for _ in 0..<8 where !app.buttons["None"].firstMatch.isHittable { app.swipeUp(velocity: 400) }
        app.buttons.matching(identifier: "None").allElementsBoundByIndex.last { $0.isHittable }!.tap()
        for _ in 0..<8 where !app.buttons["F♯m"].isHittable { app.swipeUp(velocity: 400) }
        for key in ["E♭", "A", "F♯m"] { app.buttons[key].tap() }
        shot("keys")
        for _ in 0..<16 where !app.buttons["Staccato"].isHittable { app.swipeUp(velocity: 400) }
        app.segmentedControls.buttons["4"].firstMatch.tap()
        shot("how")
        step("pedal")
        XCTAssertTrue(begun)
        shot("count")
        func names() -> [String] {
            let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'quarter notes a minute'")).allElementsBoundByIndex.map { $0.label.components(separatedBy: "\n")[0] }
            print("NAMES \(found)")
            return found
        }
        // Two of two lines each: only whole lines stand under the next one.
        XCTAssertEqual(Array(names().prefix(2)), ["E♭ major scale", "A major scale"])
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'E♭ major scale' AND label CONTAINS '% right'")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 60))
        print("REPORT \(report.label)")
        // The figures come when the music rests.
        let figures = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'time ±'")).firstMatch
        XCTAssertFalse(figures.exists)
        step("pedal")
        XCTAssertTrue(figures.waitForExistence(timeout: 5))
        XCTAssertTrue(figures.label.contains("ms apart"), figures.label)
        shot("report")
        step("pedal")
        XCTAssertGreaterThan(accuracy(), 70)
        sleep(25)
        shot("goes on")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !app.staticTexts["Errors by exercise"].exists { app.swipeUp(velocity: 400) }
        shot("errors")
    }

    /// Major triads as in the user's own plan of them: from the symbol alone, in two parts, the left hand one position behind, by tritones, in free tempo.
    func testTriads() {
        func hex(_ text: String) -> String { "<" + Data(text.utf8).map { String(format: "%02x", $0) }.joined() + ">" }
        func begin(_ technique: String) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", hex("{\"autoTechnique\":false,\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"technique\":{\"materials\":[\"M\"],\"tempo\":80,\(technique)}}")]
            app.launch()
            see("Connected")
            app.buttons["Scales and exercises"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        }
        func caption(_ text: String) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch.waitForExistence(timeout: 10), text) }
        func report(_ text: String) {
            let found = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", text)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 60), text)
            print("REPORT \(found.label)")
            XCTAssertGreaterThan(accuracy(), 90)
        }
        step("add A")
        step("perfect")
        begin("\"forms\":[\"Outer notes, then the middle\"],\"keys\":[7,1],\"order\":\"Tritones\",\"page\":\"The chord symbol or name\",\"drill\":{\"octaves\":1,\"figure\":2,\"motion\":\"Left hand one position behind\"}")
        for _ in 0..<16 where !app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'What is on the page'")).firstMatch.isHittable { app.swipeUp(velocity: 500) }
        shot("how")
        step("pedal")
        caption("C, outer notes, then the middle")
        caption("G♭, outer notes, then the middle")
        shot("symbol")
        report("C major triad")
        shot("symbol, played")
        app.buttons["What to do"].tap()
        sleep(1)
        shot("explained")
        begin("\"forms\":[\"Broken against the direction\",\"Without the middle note\"],\"keys\":[8],\"drill\":{\"octaves\":1,\"figure\":2,\"lengths\":\"Two short, one long\"}")
        step("pedal")
        caption("G major triad, broken against the direction")
        shot("against the direction")
        report("G major triad, broken against the direction")
        report("G major triad, without the middle note")
        shot("without the middle note")
        begin("\"forms\":[\"Block chords\"],\"keys\":[7,8],\"isFree\":true,\"drill\":{\"octaves\":1,\"figure\":1}")
        step("pedal")
        caption("C major triad, block chords")
        shot("free")
        report("C major triad")
        caption("G major triad, block chords")
        shot("free, next key")
    }

    /// Leaps: other ones each time, both hands with their own, one after the other, found from off the keys, and one by one.
    func testLeaps() {
        func hex(_ text: String) -> String { "<" + Data(text.utf8).map { String(format: "%02x", $0) }.joined() + ">" }
        func begin(_ technique: String, automatic: Bool = false) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", hex("{\"autoTechnique\":\(automatic),\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Leaps, without a look at the keys\"],\"tempo\":90,\(technique)}}")]
            app.launch()
            // The keyboard still plays the exercise of before.
            for name in ["leave", "add A", "exact"] { step(name) }
            see("Connected")
            app.buttons["Scales and exercises"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        }
        func report(_ text: String) {
            let found = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", text)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 60), text)
            print("REPORT \(found.label)")
            XCTAssertGreaterThan(accuracy(), 95)
        }
        begin("\"leaps\":[\"1-1\",\"4-4\"],\"reaches\":[24],\"keys\":[1,9],\"drill\":{\"figure\":1}")
        scroll(row: "One hand after the other")
        shot("choices")
        step("pedal")
        XCTAssertTrue(begun)
        shot("notes")
        app.buttons["What to do"].tap()
        sleep(1)
        shot("explained")
        begin("\"leaps\":[\"1-1\",\"4-4\"],\"reaches\":[24],\"keys\":[1,9],\"drill\":{\"figure\":1}")
        step("pedal")
        report("G♭ major: leaps, note to note, up to two octaves")
        report("D major: leaps, whole chord to whole chord, up to two octaves")
        shot("whole chords")
        begin("\"leaps\":[\"all\"],\"reaches\":[24],\"keys\":[7,8],\"oneByOne\":true,\"drill\":{\"figure\":1}")
        step("pedal")
        XCTAssertTrue(begun)
        shot("one by one")
        sleep(4)
        shot("one by one, later")
        report("C major: leaps, notes and chords mixed")
        begin("\"leaps\":[\"f3\",\"1-3\"],\"reaches\":[12],\"keys\":[7],\"drill\":{\"figure\":1,\"leap\":{\"kind\":\"1-1\",\"reach\":12,\"isApart\":true}}")
        step("pedal")
        XCTAssertTrue(begun)
        shot("apart, find")
        report("C major: leaps, note to triad, and back, up to an octave")
        report("C major: find a triad anywhere")
        begin("\"chosen\":true,\"leaps\":[\"1-1\"],\"reaches\":[4],\"keys\":[7,8,9]", automatic: true)
        shot("automatic")
        step("pedal")
        report("C major: leaps, note to note, up to a third")
        shot("automatic, faster")
    }

    /// A session that pushes the speed of the major scale, with these settings of it.
    private func push(_ push: String, _ more: [String] = [], keys: String = "7", tempo: Int = 140, how: String) {
        func hex(_ text: String) -> String { "<" + Data(text.utf8).map { String(format: "%02x", $0) }.joined() + ">" }
        let settings = "{\"autoTechnique\":false,\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"push\":\(push),\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Scale or arpeggio\"],\"tempo\":\(tempo),\"pushes\":true,\"keys\":[\(keys)],\"drill\":{\"figure\":4,\"octaves\":2}}}"
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", hex(settings)] + (more.isEmpty ? [] : [more[0], hex(more[1])])
        app.launch()
        for name in ["leave", "add A", "exact", how] { step(name) }
        see("Connected")
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
    }

    /// Waits for the report on an exercise with this in it.
    @discardableResult private func pushed(_ part: String, _ seconds: Double = 40, line: UInt = #line) -> String {
        let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right' AND label CONTAINS %@", part)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: seconds), part, line: line)
        print("REPORT \(found.label)")
        return found.label
    }

    /// Scrolls the page of Technique to this row. A row with its value is one element, which nothing can tap.
    private func scroll(row part: String, line: UInt = #line) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        func isSeen() -> Bool { row.exists && row.frame.maxY < app.buttons["Start"].frame.minY }
        for _ in 0..<14 where !isSeen() { app.swipeUp(velocity: 400) }
        XCTAssertTrue(isSeen(), part, line: line)
    }

    /// Sixteenths at 140, pushed: uneven ones are named and marked, and are the limit of the day; before it two even ones, and the exercise is put away
    /// until tomorrow. The next day it comes again, slowly.
    func testEvenness() {
        push("{}", how: "uneven")
        step("pedal")
        let first = pushed("not clean at 140, too fast to begin with: now 130")
        shot("uneven")
        for part in ["2nd of 4 late", "3rd of 4 early"] { XCTAssertTrue(first.contains(part), first) }
        step("even")
        // The one that has begun is still uneven.
        pushed("not clean at 130, now 120")
        pushed("clean at 120, 4 more")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '120 quarter notes a minute · below the limit of 130'")).firstMatch.exists)
        shot("even")
        pushed("clean at 120, below the limit of 130: rests until tomorrow")
        shot("away")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Everything rests until tomorrow."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start"].isEnabled)
        shot("tomorrow")
        scroll(row: "Fastest clean")
        shot("pushed")
        // The day after, from 60% of the limit of 120, in larger steps than usual.
        let today = Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!, to: .now - 4 * 3600).day!
        push("{\"faster\":20}", ["-lastSpeeds", "{\"major:run:2o4:7\":{\"tempo\":111,\"limit\":120,\"isOver\":true,\"day\":\(today - 1)}}"], how: "even")
        XCTAssertTrue(app.buttons["Start"].isEnabled)
        step("pedal")
        pushed("clean at 72, now 101")
        pushed("clean at 101, now 111")
        pushed("clean at 111, now 133")
        step("uneven")
        pushed("is the limit today, back to")
        // The rest of it comes when the music rests.
        step("pedal")
        let more = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'too loud'")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(more.label.contains("time ±"), more.label)
        shot("climbed")
    }

    /// Two keys at one tempo; the one that fails at the wall comes alone, and is all that comes the next day.
    func testWall() {
        push("{}", keys: "8,9", tempo: 100, how: "even")
        step("pedal")
        pushed("clean at 100")
        pushed("clean in both keys at 100, now 108")
        step("uneven")
        let wall = pushed("alone now, from")
        XCTAssertTrue(wall.contains("108 is the limit today") || wall.contains("117 is the limit today"), wall)
        shot("wall")
        step("even")
        pushed("rests until tomorrow, then ", 90)
        shot("away")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Everything rests until tomorrow."].waitForExistence(timeout: 5))
        scroll(row: "only these keys until past this tempo")
        shot("walls")
    }

    /// Dynamics: in Technique one that is chosen, played as asked and then all the same; another one each time; and signs in Sight reading.
    func testShading() {
        func begin(_ settings: String, _ steps: [String]) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "exact"] + steps { step(name) }
            see("Connected")
        }
        func report(_ parts: [String], in training: String = "% right", line: UInt = #line) {
            let all = NSCompoundPredicate(andPredicateWithSubpredicates: ([training] + parts).map { NSPredicate(format: "label CONTAINS %@", $0) })
            let found = app.staticTexts.matching(all).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 60), "\(parts)", line: line)
            print("REPORT \(found.label)")
        }
        let common = #""autoTechnique":false,"gap":4,"gapSame":4,"waitForPedal":true,"levels":[22,32,44,56,68,82,96,110]"#
        begin("{\(common),\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Scale or arpeggio\"],\"tempo\":120,\"keys\":[7],\"times\":9,\"drill\":{\"figure\":4,\"octaves\":2,\"loudness\":\"Growing, then fading\",\"softest\":1,\"loudest\":6}}}", ["shaded"])
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        for _ in 0..<24 where !app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Each change lasts'")).firstMatch.isHittable { app.swipeUp(velocity: 400) }
        shot("chosen")
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'from pp to ff and back'")).firstMatch.waitForExistence(timeout: 20))
        shot("wave")
        report(["dynamics 2 of 2"])
        step("flat")
        report(["not louder at the crescendo"])
        shot("flat")
        begin("{\(common),\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Scale or arpeggio\"],\"tempo\":120,\"times\":1,\"changes\":true,\"drill\":{\"figure\":4,\"octaves\":2}}}", ["shaded"])
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        step("pedal")
        for name in ["first", "second", "third"] { report(["dynamics "]); shot(name); sleep(4) }
        begin("{\(common),\"autoKeys\":false,\"options\":{\"dynamics\":\"Counts\",\"shaded\":100}}", ["shaded"])
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        step("pedal")
        report([], in: "dynamics ")
        shot("reading")
        sleep(12)
        shot("reading2")
    }

    /// The other forms: chosen by hand with a finger pattern of one's own; then double notes, trills, a left-hand pattern and swing, the right hand louder;
    /// and a study from the ready ones in Pieces.
    func testTechniqueForms() throws {
        func begin(_ settings: String, _ steps: [String]) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { step(name) }
            see("Connected")
        }
        func report(_ start: String, _ parts: [String], line: UInt = #line) {
            let found = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", start)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 90), start, line: line)
            print("REPORT \(found.label)")
            for part in parts { XCTAssertTrue(found.label.contains(part), found.label, line: line) }
        }
        func reach(_ element: XCUIElement) { for _ in 0..<24 where !element.isHittable { app.swipeUp(velocity: 400) } }
        let common = #""autoTechnique":false,"gap":2,"gapSame":2,"waitForPedal":true"#
        begin("{\(common),\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Finger patterns\"],\"patterns\":[],\"tempo\":90}}", ["exact"])
        app.buttons["Scales and exercises"].tap()
        reach(app.buttons["Hanon 1"])
        shot("patterns")
        let field = app.textFields.firstMatch
        for _ in 0..<12 where !(field.exists && field.isHittable) { app.swipeUp(velocity: 400) }
        field.tap()
        field.typeText("1 3 2 5")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["1 3 2 5"].waitForExistence(timeout: 5))
        shot("own pattern")
        app.typeText("\n")
        reach(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Only these fingers'")).firstMatch)
        shot("how")
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'C major, 1 3 2 5'")).firstMatch.waitForExistence(timeout: 15))
        shot("pattern")
        report("C major, 1 3 2 5", ["100% right"])

        for (name, material, form, more, title, parts) in [
            ("thirds", "major", "Thirds", #""figure":1,"loudness":"Right hand louder""#, "C major scale in thirds", ["100% right"]),
            ("trills", "major", "Trills", #""figure":4,"hands":0"#, "C major, trills", ["100% right"]),
            ("held", "major", "One note held", #""figure":2,"motion":"Contrary""#, "C major, one note held", ["100% right"]),
            ("swing", "major", "Scale or arpeggio", #""figure":2,"swing":67,"motion":"Left hand plays ii–V–I""#, "C major scale", ["100% right"]),
            ("alberti", "cadence", "Alberti bass", #""figure":4"#, "C major: I–IV–V7–I, alberti bass", ["100% right"]),
            ("walking", "blues", "Walking bass", #""figure":2"#, "C major: 12-bar blues, walking bass", []),
            ("locked", "sixthDiminished", "Locked hands", #""figure":1"#, "C major sixth-diminished, locked hands", ["100% right"])] {
            begin("{\(common),\"technique\":{\"materials\":[\"\(material)\"],\"forms\":[\"\(form)\"],\"tempo\":120,\"drill\":{\(more),\"octaves\":1}}}", ["exact", "sings"])
            app.buttons["Scales and exercises"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            step("pedal")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch.waitForExistence(timeout: 15), title)
            shot(name)
            if !parts.isEmpty { report(title, parts) }
        }

        begin("{}", ["exact"])
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Studies"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["Studies"].tap()
        XCTAssertTrue(app.staticTexts["Hermann Berens"].waitForExistence(timeout: 5))
        shot("studies")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("arabesque")
        let study = app.staticTexts["L'arabesque, Op. 100 No. 2, 25 Easy Studies"].firstMatch
        study.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        sleep(1)
        study.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        shot("study")
    }

    /// Three against two on broken chords, then in a real piece, and quarters in a real piece: the stand-in keyboard plays them exactly.
    func testRhythmPieces() {
        for (item, name) in [("3v2:1", "3 against 2"), ("3v2:4", "3 against 2, in real pieces"), ("quarters:5", "Quarters and halves, on simple notes"), ("quarters:4", "Quarters and halves, in real pieces"),
                             ("slower:4", "Ritardando, in real pieces"), ("changing:4", "Changing metres, in real pieces")] {
            app.terminate()
            // What the one before began would come first.
            step("forget rhythm"); sleep(8)
            let settings = "{\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"rhythm\":{\"practice\":\"Off\"},\"rhythmOrder\":[\"\(item)\"]}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "exact", "add A"] { step(name) }
            see("Connected")
            app.buttons["Rhythm"].tap()
            XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
            step("pedal")
            sleep(6)
            shot(item)
            let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", name + ":")).firstMatch
            XCTAssertTrue(report.waitForExistence(timeout: 90), name)
            XCTAssertTrue(report.label.contains("100% right"), report.label)
            shot("\(item) played")
        }
    }

    /// By itself: a new rhythm is played first, then it is the user's turn. By hand: an echo, two rhythms against each other, and a metre of one's own on notes.
    func testRhythm() {
        step("exact")
        step("add A")
        see("Connected")
        shot("home")
        func report(_ start: String, _ seconds: Double = 60, line: UInt = #line) {
            let found = app.staticTexts.matching(start.isEmpty ? NSPredicate(format: "label CONTAINS '% right'") : NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", start)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: seconds), start, line: line)
            print("REPORT \(found.label)")
            XCTAssertTrue(found.label.contains("100% right"), found.label, line: line)
        }
        func caption(_ start: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch.waitForExistence(timeout: 15), start, line: line)
        }
        func go(_ name: String, _ begins: String, _ start: String) {
            step("pedal")
            caption(begins)
            shot(name)
            sleep(12)
            shot("\(name) played")
            report(start)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            step("leave")
        }
        app.buttons["Rhythm"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("page")
        step("pedal")
        caption("Quarters and halves")
        shot("counted off")
        report("Quarters and halves")
        shot("automatic")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        manual()
        shot("by hand")
        app.segmentedControls.buttons["Polyrhythm"].tap()
        app.buttons["4 against 3"].firstMatch.tap()
        shot("against")
        go("4 against 3", "4 against 3", "4 against 3")
        app.swipeDown(velocity: 3000)
        app.segmentedControls.buttons["Echo"].tap()
        go("echo", "Listen", "")
        app.swipeDown(velocity: 3000)
        app.segmentedControls.buttons["Read"].tap()
        XCTAssertTrue(app.buttons["Quarters and halves"].waitForExistence(timeout: 5))
        for name in ["Quarters and halves", "Eighths"] { app.buttons[name].firstMatch.tap() }
        for _ in 0..<16 where !app.buttons["Eighths in twos and threes"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Eighths in twos and threes"].firstMatch.tap()
        for _ in 0..<16 where !app.buttons["Another metre"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Another metre"].tap()
        for name in ["+3", "+2", "+3"] { app.buttons[name].tap() }
        shot("metre")
        app.buttons["Add"].tap()
        for _ in 0..<16 where !app.segmentedControls.buttons["Five fingers"].isHittable { app.swipeUp(velocity: 400) }
        app.segmentedControls.buttons["Five fingers"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hands'")).firstMatch.tap()
        app.buttons["Both"].firstMatch.tap()
        shot("how")
        go("on notes", "Eighths in twos and threes, both hands", "Eighths in twos and threes, both hands")
    }

    /// Held as on a music stand: each exercise that begins stands on the page as a whole. Filmed, to be looked at.
    func testTurns() {
        XCUIDevice.shared.orientation = .landscapeLeft
        step("exact")
        step("add A")
        see("Connected")
        app.buttons["Lead sheets"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        step("film")
        step("pedal")
        sleep(110)
        step("cut")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Lead sheets: the automatic mode counts off each tune; by hand, a chosen tune with chord symbols alone, whose chords
    /// appear once they are played, and one that the app plays while the chords are the user's.
    func testLeads() {
        step("exact")
        step("add A")
        see("Connected")
        func caption(_ start: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch.waitForExistence(timeout: 60), start, line: line)
        }
        func report(_ part: String, line: UInt = #line) {
            let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part + ": 100% right")).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 90), part, line: line)
            print("REPORT \(found.label)")
        }
        func way(_ name: String) -> XCUIElement { app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        func reach(_ element: XCUIElement) { for _ in 0..<28 where !element.isHittable { app.swipeUp(velocity: 500) } }
        app.buttons["Lead sheets"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("page")
        step("pedal")
        sleep(12)
        shot("automatic")
        report("")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        manual()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tunes'")).firstMatch.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("America the")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'America the Beautiful'")).firstMatch.tap()
        shot("tunes")
        app.buttons["Cancel"].firstMatch.tap()
        app.navigationBars["Tunes"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Tunes, 1 chosen"].waitForExistence(timeout: 5))
        reach(way("Tune and chords"))
        way("Tune and chords").switches.firstMatch.tap()
        way("Tune and bass notes").switches.firstMatch.tap()
        shot("ways")
        step("pedal")
        caption("America the Beautiful")
        shot("symbols")
        sleep(9)
        shot("symbols, some played")
        report("America the Beautiful in C")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        reach(way("Accompany: root and chord"))
        way("Accompany: root and chord").switches.firstMatch.tap()
        for _ in 0..<28 where !way("Tune and chords").isHittable { app.swipeDown(velocity: 500) }
        way("Tune and chords").switches.firstMatch.tap()
        step("pedal")
        caption("America the Beautiful")
        sleep(9)
        shot("accompany")
        report("America the Beautiful in C")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Lead sheets"].waitForExistence(timeout: 5))
        shot("home")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("home, on its side")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The left hand of one's own. A whole tune over several pages, with an upbeat without a chord, upright and on its side, all right; from memory until all of it is
    /// hidden; eight bars in the automatic mode; and with a wrong bass note to each chord.
    func testLeadsYours() {
        func play(_ way: String, _ tune: String, tempo: Int, _ caption: String) {
            begin("{\"gap\":2,\"gapSame\":2,\"waitForPedal\":true,\"autoLeads\":false,\"leads\":{\"ways\":[\"\(way)\"],\"keys\":[0],\"tunes\":[\"\(tune)\"],\"tempo\":\(tempo)}}", "Lead sheets")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            step("pedal")
            said("(?s)" + caption, 20)
        }
        for side in ["upright", "on its side"] {
            XCUIDevice.shared.orientation = side == "upright" ? .portrait : .landscapeLeft
            play("whole", "ewld-1110", tempo: 180, "Aloha Oe.*")
            shot("whole, \(side), begins")
            sleep(14)
            shot("whole, \(side), played")
            sleep(20)
            shot("whole, \(side), further on")
            said("(?s).*: 100 ?% right.*", 60)
            shot("whole, \(side), judged")
        }
        XCUIDevice.shared.orientation = .portrait
        play("heart", "ewld-1967", tempo: 200, ".*25 ?% hidden.*")
        shot("from memory, the first time")
        said("(?s).*75 ?% hidden.*", 90)
        sleep(4)
        shot("from memory, most of it")
        said("(?s).*all of it hidden.*", 90)
        sleep(4)
        shot("from memory, all of it")
        begin(#"{"gap":2,"gapSame":2,"waitForPedal":true,"leads":{"chosen":true,"ways":["yours"]}}"#, "Lead sheets")
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("page, automatic")
        let last = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Whole tune from memory'")).firstMatch
        for _ in 0..<14 where !last.isHittable { app.swipeUp(velocity: 500) }
        shot("the new ways")
        app.buttons["What it is"].tap()
        sleep(2)
        shot("what it is")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.96)).tap()
        sleep(1)
        step("pedal")
        said("(?s).*left hand yours.*", 20)
        sleep(6)
        shot("eight bars, automatic")
        app.buttons["What to do"].tap()
        sleep(2)
        shot("what to do")
        step("bass")
        play("whole", "ewld-1110", tempo: 180, "Aloha Oe.*")
        sleep(14)
        shot("wrong bass notes")
        said("(?s).*: [0-9]{1,2} ?% right.*", 90)
        shot("wrong bass notes, judged")
    }

    /// Styles: where they are chosen; one in Progressions and one in Lead sheets, played as written, all right; a song as a page of numbers, upright and on its side; one
    /// song in three styles, whose rhythm nobody plays here, and a whole one in a style of one's own.
    func testStyles() {
        let common = #""gap":2,"gapSame":2,"waitForPedal":true"#
        func play(_ page: String, _ settings: String, _ caption: String) {
            begin("{\(common),\(settings)}", page)
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            step("pedal")
            said("(?s)" + caption, 20)
        }
        func harmony(_ style: String, _ progression: String, _ more: String = "") -> String {
            "\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"\(progression)\"],\"voicings\":[],\"rhythms\":[\"\(style)\"],\"keys\":[7],\"tempo\":110,\"listens\":false\(more)}"
        }
        func leads(_ way: String, _ keys: String, _ tune: String, _ tempo: Int) -> String {
            "\"autoLeads\":false,\"leads\":{\"ways\":[\(way.isEmpty ? "" : "\"\(way)\"")],\"rhythms\":[\(way.isEmpty ? "\"push\"" : "")],\"keys\":[\(keys)],\"tunes\":[\(tune.isEmpty ? "" : "\"\(tune)\"")],\"tempo\":\(tempo),\"listens\":false}"
        }
        // Where they are chosen.
        begin("{\(common),\(harmony("country", "I-IV-V-I"))}", "Progressions")
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Styles'")).firstMatch
        for _ in 0..<14 where !link.isHittable { app.swipeUp(velocity: 700) }
        shot("the row of the styles")
        link.tap()
        XCTAssertTrue(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Chords on 1 and 3'")).firstMatch.waitForExistence(timeout: 5))
        shot("the styles")
        let last = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Salsa: montuno'")).firstMatch
        for _ in 0..<14 where !last.isHittable { app.swipeUp(velocity: 700) }
        shot("the last styles")
        // In Progressions.
        for (style, progression, name) in [("country", "I-IV-V-I", ".*country: bass and chord in turn.*"), ("swing", "ii7-V7-Imaj7*2", ".*swing: 1 and the and after 2.*"), ("waltz", "I-IV-V-I", ".*waltz.*"), ("bossa", "ii7-V7-Imaj7*2", ".*bossa nova.*")] {
            play("Progressions", harmony(style, progression), name)
            shot("\(style) begins")
            sleep(6)
            shot("\(style) played")
            if style == "country" {
                app.buttons["What to do"].tap()
                sleep(2)
                shot("\(style), what to do")
                begin("{\(common),\(harmony(style, progression))}", "Progressions")
                step("pedal")
            }
            said("(?s).*100 ?% right.*", 90)
        }
        // Under a tune.
        play("Lead sheets", leads("", "0", "", 110), ".*rock: 1 and the and after 2.*")
        sleep(8)
        shot("a song in a style")
        said("(?s).*: 100 ?% right.*", 90)
        // A page of numbers.
        for side in ["upright", "on its side"] {
            XCUIDevice.shared.orientation = side == "upright" ? .portrait : .landscapeLeft
            play("Lead sheets", leads("chart", "-3", "ewld-1110", 180), "Aloha Oe.*number chart.*")
            shot("numbers, \(side), begin")
            XCTAssertTrue(app.staticTexts["In E♭ major"].exists)
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Aloha' AND label CONTAINS 'major'")).firstMatch.exists, "the key stays on the page")
            sleep(12)
            shot("numbers, \(side), played")
            said("(?s).*: 100 ?% right.*", 90)
            shot("numbers, \(side), judged")
        }
        XCUIDevice.shared.orientation = .portrait
        step("bass")
        play("Lead sheets", leads("chart", "2", "ewld-1110", 180), "Aloha Oe.*number chart.*")
        said("(?s).*: [0-9]{1,2} ?% right.*", 90)
        shot("numbers with wrong bass notes, judged")
        // The rhythm is the player's.
        play("Lead sheets", leads("named", "0", "", 160), ".*one song, three styles.*")
        sleep(3)
        shot("three styles, the drums")
        sleep(8)
        shot("three styles, played")
        said("(?s).*% right.*(: more like |: not heard).*", 120)
        shot("three styles, judged")
        play("Lead sheets", leads("choice", "0", "ewld-1110", 180), "Aloha Oe.*whole song in your own style.*")
        sleep(4)
        shot("one's own style")
        said("(?s).*First half: no style that the app knows.*", 120)
        shot("one's own style, judged")
    }

    private func begin(_ settings: String, _ page: String, checkUp: Bool = false) {
        app.terminate()
        app.launchArguments = ["-checkUp", checkUp ? "YES" : "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A", "exact"] { step(name) }
        see("Connected")
        if !app.buttons[page].isHittable { app.swipeUp() }
        app.buttons[page].tap()
    }
    private func said(_ text: String, _ seconds: Double = 60, line: UInt = #line) {
        let found = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: seconds), text, line: line)
        print("SAID \(found.label)")
    }

    /// What stands before the first and after the last things of the ear and of theory.
    func testEndsAsked() {
        for (name, page, settings, title, answer) in [
            ("side", "Notes and chords by ear", #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["side"],"chosen":["side:4"],"spacing":2.5}}"#, "Higher, lower or the same.", "(Higher|Lower|The same): .*"),
            ("voices", "Notes and chords by ear", #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["voices"],"chosen":["voices:5"],"tempo":120,"spacing":2.5}}"#, "Two voices in .*", ".*[+].*"),
            ("moving", "Notes and chords by ear", #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["progression"],"chosen":["progression:MOVING"],"tempo":120,"spacing":2.5}}"#, "Progression in .*", ".* – .*"),
            ("name", "Keys, intervals, analysis", #"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["name"],"chosen":["name:F♯"],"spacing":2.5}}"#, "Play .*", "F♯"),
            ("staff", "Keys, intervals, analysis", #"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["staff"],"chosen":["staff:bass:2"],"spacing":2.5}}"#, "Play the note, bass clef", "B.?2")] {
            begin(settings.replacingOccurrences(of: "MOVING", with: "I-IV-V-I-vi-II7-V*2"), page)
            step("perfect")
            XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 5))
            step("pedal")
            said(title)
            shot("\(name) asked")
            said(answer)
            sleep(1)
            shot("\(name) right")
            XCTAssertEqual(score().last, 100, name)
        }
    }

    /// The same of what is played in time.
    func testEndsPlayed() {
        let common = #""gap":2,"gapSame":2,"waitForPedal":true"#
        for (name, page, settings, title) in [
            ("first", "Sight reading", "{\(common),\"autoKeys\":false,\"levelLow\":0,\"levelHigh\":5,\"tempo\":90,\"sightKeys\":[7]}", "First steps: .*"),
            ("five", "Scales and exercises", "{\(common),\"autoTechnique\":false,\"technique\":{\"materials\":[\"major\"],\"forms\":[\"Five fingers in one place\"],\"tempo\":100,\"drill\":{\"figure\":2}}}", "C major.*five fingers in one place.*"),
            ("repeated", "Scales and exercises", "{\(common),\"autoTechnique\":false,\"technique\":{\"materials\":[\"major\"],\"forms\":[\"One key, other fingers\"],\"tempo\":100,\"drill\":{\"figure\":4,\"octaves\":1}}}", "C major.*each key with changing fingers.*"),
            ("upper", "Progressions", "{\(common),\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"ii7-V7-Imaj7*2\"],\"voicings\":[\"upper\"],\"tempo\":140}}", ".*upper structures.*"),
            ("stride", "Lead sheets", "{\(common),\"autoLeads\":false,\"leads\":{\"ways\":[\"stride\"],\"keys\":[0],\"tempo\":140}}", ".*tune and stride.*"),
            ("walking", "Lead sheets", "{\(common),\"autoLeads\":false,\"leads\":{\"ways\":[\"walking\"],\"keys\":[0],\"tempo\":140}}", ".*tune and walking bass.*"),
            ("fills", "Lead sheets", "{\(common),\"autoLeads\":false,\"leads\":{\"ways\":[\"fills\"],\"keys\":[0],\"tempo\":140}}", ".*tune with fills.*")] {
            begin(settings, page)
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            step("pedal")
            said("(?s)" + title, 20)
            shot("\(name) begins")
            sleep(7)
            shot("\(name) played")
            if name != "first" { said("(?s).*100 ?% right.*", 90) }
        }
        for (way, progression) in [("few", "I-V-vi-IV"), ("altered", "ii7-V7-Imaj7*2")] {
            begin("{\"autoSolo\":false,\"gap\":16,\"gapSame\":16,\"solo\":{\"progressions\":[\"\(progression)\"],\"ways\":[\"\(way)\"],\"tempo\":180}}", "Improvisation")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            shot("\(way) chosen")
            step("pedal")
            sleep(8)
            shot("\(way)")
            said("(?s).*100 ?% right.*")
        }
    }

    /// Leaving notes out: the page and the first step, where the app plays the grey notes; then steps chosen by hand, in which only what counts is played and all
    /// of it is right; the grey that goes with the first beat; and in a break another line that is named as the tune.
    func testLeavingOut() {
        step("exact")
        step("add A")
        see("Connected")
        shot("home")
        func report(_ start: String, line: UInt = #line) {
            let found = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 90), start, line: line)
            print("REPORT \(found.label)")
        }
        app.buttons["Leaving notes out"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("page")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("page on its side")
        app.buttons["What it is"].firstMatch.tap()
        sleep(1)
        shot("about")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.97)).tap()
        step("pedal")
        said("(?s).*The first beat · .*", 20)
        said("Play only the lowest note of each bar, on its first beat. The app plays the grey notes.*")
        sleep(7)
        shot("the first beat")
        report("Good page: 100% of what counts")
        XCTAssertGreaterThanOrEqual(accuracy(), 100)
        XCUIDevice.shared.orientation = .portrait
        let common = #""autoSpare":false,"gap":4,"gapSame":4,"waitForPedal":true"#
        for (name, title, low, high) in [("chord", "The chord", 45, 55), ("octaves", "Without octaves", 60, 70), ("own", "Your own choice", 50, 60), ("singer", "With a singer", 50, 60), ("choir", "With a choir", 50, 60), ("stage", "Orchestra and stage", 60, 70)] {
            if name == "singer" { XCUIDevice.shared.orientation = .landscapeLeft }
            begin("{\(common),\"spare\":{\"step\":\"\(name)\",\"levelLow\":\(low),\"levelHigh\":\(high)}}", "Leaving notes out")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            if name == "chord" { shot("chosen by hand") }
            step("pedal")
            said("(?s).*\(title) · .*", 20)
            sleep(1)
            shot("\(name) counted off")
            sleep(6)
            shot("\(name) played")
            report("Good page: 100% of what counts")
            sleep(2)
            shot("\(name) after it")
            guard name == "chord" else { continue }
            step("pedal")
            // Over the first page, that one is wanted.
            let button = app.buttons["The tune is another line"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            app.scrollViews.firstMatch.swipeDown(velocity: .fast)
            sleep(1)
            shot("in a break")
            button.tap()
            let wanted = app.buttons["Tap a note of the tune"].firstMatch
            XCTAssertTrue(wanted.waitForExistence(timeout: 5))
            shot("a note is wanted")
            // Along the lower staff, until a note is hit.
            for number in 1..<24 where wanted.exists {
                line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.12 + 0.036 * Double(number), dy: 0.72)).tap()
                usleep(400_000)
            }
            XCTAssertFalse(wanted.exists, "no note was hit")
            shot("another line")
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// A check-up of Sight reading begins with one hand.
    func testFirstSteps() {
        begin("{\"gap\":1,\"gapSame\":1}", "Sight reading", checkUp: true)
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("page")
        step("pedal")
        said("(?s)First steps: one hand, three notes.*check-up", 20)
        sleep(5)
        shot("first exercise")
        // All right: the next ones are far beyond.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'level 2' OR label CONTAINS 'level 3'")).firstMatch.waitForExistence(timeout: 60))
        shot("then")
    }

    /// A progression in minor, chosen by hand.
    func testHarmonyMinor() {
        let settings = "{\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"ii7-V7-Imaj7*2\"]}}"
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["exact", "add A"] { step(name) }
        see("Connected")
        app.buttons["Progressions"].tap()
        let minor = app.buttons["iiø7 V7♭9 i7"].firstMatch
        for _ in 0..<24 where !minor.isHittable { app.swipeUp(velocity: 500) }
        minor.tap()
        app.buttons["ii7 V7 Imaj7"].firstMatch.tap()
        shot("chosen")
        step("pedal")
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'iiø7 V7♭9 i7 in C' AND label CONTAINS '100% right'")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 60))
        shot("played")
    }

    /// The automatic mode counts off a new progression; by hand two voicings, by chord symbols, whose notes come up afterwards, and by numerals in a pattern.
    func testHarmony() {
        step("exact")
        step("add A")
        see("Connected")
        shot("home")
        func caption(_ start: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch.waitForExistence(timeout: 20), start, line: line)
        }
        func report(_ start: String, line: UInt = #line) {
            let found = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", start)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 90), start, line: line)
            print("REPORT \(found.label)")
            XCTAssertTrue(found.label.contains("100% right"), found.label, line: line)
        }
        func chords(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Chords " + text)).firstMatch.waitForExistence(timeout: 10), text, line: line)
        }
        app.buttons["Progressions"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("page")
        // From the easiest on: one chord, of it the lowest note alone.
        step("pedal")
        caption("One chord")
        see("Left hand: only the note that the symbol names, D for Dm7.")
        shot("counted off")
        chords("C")
        report("One chord in C")
        shot("automatic")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        manual()
        shot("by hand")
        app.buttons["Four chords: I V vi IV"].firstMatch.tap()
        for _ in 0..<24 where !app.buttons["ii7 V7 Imaj7"].isHittable { app.swipeUp(velocity: 500) }
        app.buttons["ii7 V7 Imaj7"].firstMatch.tap()
        for _ in 0..<24 where !app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Rootless, left hand'")).firstMatch.isHittable { app.swipeUp(velocity: 500) }
        shot("voicings")
        app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Rootless, left hand'")).firstMatch.switches.firstMatch.tap()
        app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Root and close chord'")).firstMatch.switches.firstMatch.tap()
        for _ in 0..<24 where !app.segmentedControls.buttons["Chord symbols"].isHittable { app.swipeUp(velocity: 500) }
        shot("how")
        step("pedal")
        caption("ii7 V7 Imaj7")
        chords("Dm7 G7 Cmaj7")
        shot("symbols")
        sleep(14)
        shot("symbols played")
        report("ii7 V7 Imaj7 in C")
        sleep(3)
        shot("next key")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        for _ in 0..<24 where !app.segmentedControls.buttons["Numerals"].isHittable { app.swipeUp(velocity: 500) }
        app.segmentedControls.buttons["Numerals"].tap()
        app.segmentedControls.buttons["Charleston"].tap()
        step("pedal")
        chords("ii7 V7 Imaj7")
        sleep(10)
        shot("numerals")
        report("ii7 V7 Imaj7 in C")
        // A training can be taken off the home screen.
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        home {
            app.buttons["Home screen and daily targets"].firstMatch.tap()
            XCTAssertTrue(app.switches["Rhythm"].waitForExistence(timeout: 5))
            app.switches["Rhythm"].switches.firstMatch.tap()
            app.navigationBars["Home screen"].buttons.firstMatch.tap()
        }
        XCTAssertFalse(app.buttons["Rhythm"].exists)
        XCTAssertTrue(app.buttons["Progressions"].exists)
        shot("without rhythm")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Opens a card of the home screen; one that was opened stays so.
    private func open(_ card: String) {
        let head = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", card + ": ")).firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: 10), card)
        if head.value as? String == "open" { return }
        for _ in 0..<4 where !head.isHittable { app.swipeUp(velocity: 500) }
        head.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND value == 'open'", card + ": ")).firstMatch.waitForExistence(timeout: 5), "\(card) does not open")
    }

    /// The six cards of the home screen with what stands on them.
    private let cards = [("Reading", ["Sight reading", "Leaving notes out", "Lead sheets"]), ("Listening", ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes"]), ("Theory", ["Chord notation", "Progressions", "Keys, intervals, analysis"]),
                         ("Technique", ["Scales and exercises", "Rhythm"]), ("Making music", ["Improvisation"]), ("Pieces", ["Learn a piece", "Repertoire"])]

    /// Each training stands under the name of its category and no other, nothing lies over anything or beyond the edge.
    private func columns(_ way: String) {
        let heads = cards.reduce(into: [String: CGRect]()) { all, card in all[card.0] = app.staticTexts.matching(NSPredicate(format: "label == %@", card.0)).allElementsBoundByIndex.map(\.frame).min { $0.minY < $1.minY } }
        var all: [(String, CGRect)] = []
        for (card, names) in cards {
            // The repertoire has its line where the app has its list.
            for name in names where name != "Repertoire" || app.buttons[name].exists {
                let frame = app.buttons[name].frame
                // Its heading: the lowest one above it in the same column.
                let own = heads.filter { $0.value.maxY <= frame.minY + 1 && $0.value.minX >= frame.minX - 2 && $0.value.minX < frame.maxX }.max { $0.value.maxY < $1.value.maxY }?.key
                XCTAssertEqual(own, card, "\(name), \(way)")
                XCTAssertGreaterThanOrEqual(frame.height, 44, "\(name), \(way)")
                XCTAssertTrue(frame.minX >= 0 && frame.maxX <= app.frame.maxX, "\(name) is cut off, \(way)")
                for (other, there) in all { XCTAssertFalse(frame.insetBy(dx: 1, dy: 1).intersects(there), "\(name) over \(other), \(way)") }
                all.append((name, frame))
            }
        }
    }

    /// At the top of a training's page stand the others of its category: what one left there ends, and the next one hears the keys. A training that is
    /// switched off leaves its card and the switch, and a card with none goes.
    func testCategories() {
        step("add A")
        see("Connected")
        step("perfect")
        /// The name in the switch, and whether it is the page at hand.
        func chosen(_ name: String, line: UInt = #line) {
            let one = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", name)).firstMatch
            XCTAssertTrue(one.waitForExistence(timeout: 5), "\(name) is not chosen", line: line)
        }
        for way in ["upright", "on its side"] {
            XCUIDevice.shared.orientation = way == "upright" ? .portrait : .landscapeLeft
            sleep(2)
            enter(app.buttons["Notes and chords by ear"])
            sleep(8)
            XCTAssertGreaterThan(score().first ?? 0, 0, "the first one is answered, \(way)")
            chosen("Notes and chords by ear")
            shot("ear, \(way)")
            app.buttons["Playing by ear"].tap()
            chosen("Playing by ear")
            if app.buttons["Begin"].waitForExistence(timeout: 5) { app.buttons["Begin"].tap() }
            sleep(12)
            shot("playing by ear, \(way)")
            XCTAssertGreaterThan(score().first ?? 0, 0, "the next one hears the keys, \(way)")
            // One step back is the home screen, however many were opened.
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
            for (first, others) in [("Sight reading", ["Leaving notes out", "Lead sheets"]), ("Chord notation", ["Progressions", "Keys, intervals, analysis"]), ("Scales and exercises", ["Rhythm"]), ("Learn a piece", ["Repertoire"])] {
                app.buttons[first].tap()
                if first != "Learn a piece" || app.buttons["Repertoire"].exists { chosen(first) }
                shot("\(first), \(way)")
                for name in others where name != "Repertoire" || app.buttons[name].exists {
                    app.buttons[name].tap()
                    chosen(name)
                    sleep(1)
                    shot("\(name), \(way)")
                }
                app.navigationBars.buttons.firstMatch.tap()
                XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5), others.last!)
            }
            // One alone has no switch.
            app.buttons["Improvisation"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.navigationBars.buttons["Improvisation"].exists)
            shot("Improvisation, \(way)")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
        }
        XCUIDevice.shared.orientation = .portrait
        home {
            app.buttons["Home screen and daily targets"].firstMatch.tap()
            for name in ["Rhythm", "Improvisation", "Repertoire"] {
                for _ in 0..<4 where !app.switches[name].isHittable { app.swipeUp(velocity: 400) }
                if name == "Repertoire", !app.switches[name].exists { continue }
                app.switches[name].switches.firstMatch.tap()
            }
            shot("shown trainings")
            app.navigationBars["Home screen"].buttons.firstMatch.tap()
        }
        shot("without three")
        XCTAssertFalse(app.buttons["Rhythm"].exists || app.buttons["Improvisation"].exists || app.buttons["Repertoire"].exists || app.staticTexts["Making music"].exists)
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Rhythm"].exists)
    }

    /// Beside another app: two columns of cards, and the others of a category in a menu.
    func testSplitScreen() {
        step("add A")
        see("Connected")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        // As with a finger: the three dots at the top, Split View, then the other app, by its place, since its icon says that it cannot be tapped.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 12)).tap()
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard"), split = board.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Split View'")).firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 5))
        split.tap()
        sleep(3)
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 180, dy: 106)).tap()
        sleep(5)
        for way in ["on its side", "upright"] {
            XCUIDevice.shared.orientation = way == "upright" ? .portrait : .landscapeLeft
            sleep(3)
            print("SPLIT \(way): \(app.frame)")
            shot("beside another app, \(way)")
            XCTAssertLessThan(app.frame.width, 700, "it has only a part of the screen")
            columns("beside another app, \(way)")
            for (first, next) in [("Notes and chords by ear", "Playing by ear"), ("Chord notation", "Keys, intervals, analysis"), ("Learn a piece", "Repertoire")] where next != "Repertoire" || app.buttons[next].exists {
                app.buttons[first].tap()
                let menu = app.navigationBars.buttons[first]
                XCTAssertTrue(menu.waitForExistence(timeout: 5), first)
                XCTAssertTrue(menu.frame.minX >= 0 && menu.frame.maxX <= app.frame.maxX, "\(first) is cut off, \(way)")
                shot("\(first) beside another app, \(way)")
                menu.tap()
                XCTAssertTrue(app.buttons[next].waitForExistence(timeout: 5), next)
                shot("menu of \(first), \(way)")
                app.buttons[next].tap()
                XCTAssertTrue(app.navigationBars.buttons[next].waitForExistence(timeout: 5), next)
                sleep(1)
                shot("\(next) beside another app, \(way)")
                app.navigationBars.buttons.firstMatch.tap()
                XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
            }
            // What stands lower is reached by scrolling.
            let week = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Past 7 days: '")).firstMatch
            for _ in 0..<4 where !week.isHittable { app.swipeUp(velocity: 500) }
            XCTAssertTrue(week.isHittable)
            app.swipeDown()
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// The home screen: a card for each category; the numbers closed at first, opened by a tap, and as they were left at the next start.
    func testHomePage() {
        step("add A")
        see("Connected")
        app.terminate()
        outside("all history")
        app.launch()
        see("Connected")
        for name in ["Today", "Weakest area", "Past 7 days"] {
            let head = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ": ")).firstMatch
            XCTAssertTrue(head.waitForExistence(timeout: 10), name)
            XCTAssertEqual(head.value as? String, "closed", name)
            print("HOME \(head.label)")
        }
        shot("closed")
        columns("upright")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Past 7 days: '")).firstMatch.isHittable, "all of it stands on one screen")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("closed, on its side")
        columns("on its side")
        for name in ["Today", "Weakest area", "Past 7 days"] {
            open(name)
            sleep(1)
            shot("\(name) open, on its side")
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        shot("all open")
        columns("upright, all open")
        app.terminate()
        app.launch()
        see("Connected")
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        XCTAssertEqual(today.value as? String, "open", "it stays as it was left")
        today.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Scales and exercises'")).firstMatch.waitForNonExistence(timeout: 5))
        // With the largest of the usual sizes of text, and with the first of the very large ones.
        for size in ["XXXL", "AccessibilityL"] {
            app.terminate()
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size]
            app.launch()
            see("Connected")
            sleep(1)
            shot("text \(size)")
            columns("text \(size)")
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(2)
            shot("text \(size), on its side")
            columns("text \(size), on its side")
            XCUIDevice.shared.orientation = .portrait
            sleep(1)
        }
    }

    /// The first question is a check-up: all right leads to the top; then the map has numbers. Another check-up is asked for there.
    func testSkills() {
        step("perfect")
        step("add A")
        see("Connected")
        open("Weakest area")
        app.buttons["Skills"].firstMatch.tap()
        see("Nothing was played yet. What you play in any training fills this page.")
        XCTAssertFalse(app.descendants(matching: .any)["Needs attention"].exists)
        shot("nothing yet")
        app.navigationBars.buttons.firstMatch.tap()
        enter(training)
        let question = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Check-up, question'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        shot("check-up")
        XCTAssertTrue(app.staticTexts["Known"].waitForExistence(timeout: 100) || !standing("Known: ").isEmpty)
        shot("after it")
        print("STANDING \(standing("Known: ")) \(standing("Learning "))")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES 'and [0-9]{2,} more'")).firstMatch.exists)
        sleep(15)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Rhythm"].tap()
        see("Begins with a check-up")
        shot("rhythm")
        app.buttons["Leave it out"].tap()
        XCTAssertTrue(app.staticTexts["Known"].waitForExistence(timeout: 5) || !standing("Known: ").isEmpty)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Skills"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'today'")).firstMatch.waitForExistence(timeout: 10))
        shot("skills")
        app.buttons["Check up"].firstMatch.tap()
        see("The check-up comes first the next time")
        shot("asked again")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Check-up: finds where to begin'")).firstMatch.waitForExistence(timeout: 5))
        // Automatic practice takes it first.
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 15))
        shot("in automatic practice")
        // Two weeks of practice with gaps, made by tools/test.sh.
        app.terminate()
        outside("gaps")
        app.launch()
        see("Connected")
        open("Weakest area")
        shot("the weakest")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("the weakest, on its side")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        app.buttons["Skills"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Needs attention'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Left hand below the staff"].firstMatch.waitForExistence(timeout: 10))
        shot("gaps")
        app.swipeUp()
        shot("gaps below")
    }

    /// Written by hand with the keys, confirmed, practised in every key, and played in free tempo.
    /// Chords played once become an exercise; then its left hand goes under the chords of Progressions.
    func testOwnChords() {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        app.buttons["Play chords"].tap()
        see("Play two or more chords, one after the other, as fast as they should go.")
        XCTAssertFalse(app.buttons["Practise in every key"].isEnabled)
        step("keys 48+64+67+70 41+63+69+72 46+62+65+69")
        let names = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'C7' AND label CONTAINS 'F7' AND label CONTAINS 'B♭maj7'")).firstMatch
        XCTAssertTrue(line(1).waitForExistence(timeout: 5))
        sleep(2)
        shot("played")
        XCTAssertTrue(names.exists, "\(app.staticTexts.allElementsBoundByIndex.map(\.label))")
        app.buttons["Take back the last one"].tap()
        app.buttons["Take back the last one"].tap()
        step("keys 41+63+69+72 46+62+65+69")
        sleep(3)
        shot("again")
        app.buttons["Practise in every key"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("in the list")
        step("pedal")
        XCTAssertTrue(begun)
        sleep(25)
        shot("practised")
        XCTAssertGreaterThan(accuracy(), 80)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        step("leave")
        // A bar with a broken chord in the left hand.
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        app.buttons["Eighth"].tap()
        step("keys 48 55 52 55 48 55 52 55")
        sleep(5)
        shot("a left hand")
        app.buttons["Confirm"].tap()
        let own = app.staticTexts.matching(NSPredicate(format: "label MATCHES 'C · [0-9]+ bars?'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !own.isHittable { app.swipeUp(velocity: 400) }
        own.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        // Bar 1, from there to there.
        for _ in 0..<2 { line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap(); sleep(1) }
        shot("a bar chosen")
        app.buttons["Use the left hand under other chords"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'now comes in'")).firstMatch.waitForExistence(timeout: 5))
        shot("taken")
        for _ in 0..<3 where !app.buttons["Progressions"].exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
        app.buttons["Progressions"].tap()
        manual()
        let left = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Left hand in “'")).firstMatch
        for _ in 0..<30 where !left.exists { app.swipeUp(velocity: 300) }
        if !left.isHittable { app.swipeUp(velocity: 200) }
        shot("in progressions")
        left.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'As in '")).firstMatch.tap()
        shot("under progressions")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'left hand as in'")).firstMatch.waitForExistence(timeout: 15))
        step("pedal")
        sleep(20)
        shot("played with it")
    }

    func testPieces() {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        XCTAssertFalse(app.buttons["Start"].isEnabled)
        sleep(1)
        shot("empty")
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Confirm"].isEnabled)
        shot("empty editor")
        step("keys 60 62 64 65+69")
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Eighth"].tap()
        step("keys 67 65 64 62 60 62 64 65")
        XCTAssertTrue(app.staticTexts["Bar 3, press the next notes"].waitForExistence(timeout: 10))
        sleep(1)
        shot("written")
        // Back to before the last note, which goes on in the second bar.
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 5))
        app.buttons["Redo"].tap()
        XCTAssertTrue(app.staticTexts["Bar 3, press the next notes"].waitForExistence(timeout: 5))
        // One note changed with the tools.
        app.buttons["Keys change the note"].tap()
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.25)).tap()
        shot("chosen")
        app.buttons["Higher"].tap()
        shot("changed")
        app.buttons["Undo"].tap()
        app.buttons["Title, key, metre"].tap()
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("Little tune")
        shot("facts")
        app.buttons["Done"].tap()
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["Little tune"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 of 16 known · not clean yet"].exists)
        shot("in the list")
        step("pedal")
        XCTAssertTrue(begun)
        shot("practised")
        sleep(45)
        shot("goes on")
        XCTAssertGreaterThan(accuracy(), 80)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("after practice")
        for _ in 0..<6 where !app.staticTexts["C · 2 bars"].isHittable { app.swipeUp(velocity: 400) }
        app.staticTexts["C · 2 bars"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        shot("piece")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '100% right · '")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30))
        print("REPORT \(report.label)")
        XCTAssertTrue(app.buttons["Again"].exists)
        shot("free tempo")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Metronome"].waitForExistence(timeout: 5))
        app.buttons["Metronome"].tap()
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 40))
        shot("with the metronome")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Listen"].waitForExistence(timeout: 5))
        // Pushed: faster after a clean one.
        app.buttons["Once"].tap()
        app.buttons["Get faster when perfect"].tap()
        app.buttons["Play"].tap()
        let pushed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'clean at 80, now 86'")).firstMatch
        XCTAssertTrue(pushed.waitForExistence(timeout: 60))
        print("REPORT \(pushed.label)")
        shot("pushed")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Fastest clean: 80'")).firstMatch.waitForExistence(timeout: 5))
        shot("how it went")
        app.buttons["Listen"].tap()
        sleep(1)
        shot("listening")
        app.buttons["Stop"].tap()
        // The theme of two bars in both hands, a passage of its own.
        app.buttons["Theme in both hands"].tap()
        XCTAssertTrue(app.buttons["One octave apart"].waitForExistence(timeout: 5))
        shot("theme in both hands")
        app.buttons["One octave apart"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'its theme in both hands'")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let both = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Little tune, both hands one octave apart'")).firstMatch, plain = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Little tune' AND NOT (label CONTAINS 'both hands')")).firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 5))
        (plain.switches.firstMatch.exists ? plain.switches.firstMatch : plain).tap()
        shot("two passages")
        step("pedal")
        let caption = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Little tune, both hands one octave apart'")).firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 15))
        sleep(20)
        shot("both hands")
        XCTAssertGreaterThan(accuracy(), 80)
    }

    /// The beginning of Für Elise is played and found, heard, added and opened; then more of it, what no collection has, and nothing.
    func testIdentify() throws {
        step("add A")
        see("Connected")
        step("silent")
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        try XCTSkipUnless(app.buttons["What is this piece?"].waitForExistence(timeout: 10), "this copy of the app has no collection to search in")
        app.buttons["What is this piece?"].tap()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 5))
        shot("empty")
        app.buttons["Record"].tap()
        let begin = "76 75 76 75 76 71 74 72 69+45 52 57 60 64 69 71+40 52 56 64 68 71 72+45 52 57 64"
        step("keys \(begin) 76 75 76 75 76 71 74 72 69+45 52 57 60 64 69 71+40 52 56 64 72 71 69+45 52 57")
        XCTAssertTrue(app.staticTexts["Recording"].waitForExistence(timeout: 5))
        shot("recording")
        sleep(23)
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Record more"].waitForExistence(timeout: 90))
        shot("found")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Likely'")).firstMatch.exists)
        let first = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Elise'")).firstMatch
        XCTAssertTrue(first.exists)
        first.tap()
        sleep(1)
        shot("heard")
        app.buttons["Add"].firstMatch.tap()
        see("Want to play")
        app.buttons["About the piece"].firstMatch.tap()
        see("Level to play")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Record more"].waitForExistence(timeout: 5))
        XCTAssertTrue(first.exists)
        app.buttons["Record more"].tap()
        step("keys \(begin)")
        sleep(12)
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Record more"].waitForExistence(timeout: 90))
        XCTAssertTrue(first.exists)
        shot("more")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        // What no collection has: it gets a name, and the next search knows it.
        let own = "keys 60 61 73 42 90 55 37 81 66 102 48 59 71 33 64 87 45 78 52 69 94 40 75 57 83 36 62 99 50 74 43 88 65 54 79 47 91 58 70 39"
        app.buttons["Start over"].tap()
        step(own)
        sleep(18)
        app.buttons["Stop"].tap()
        XCTAssertTrue(title("Not certain, the best first").waitForExistence(timeout: 90))
        shot("not certain")
        app.buttons["It is another piece"].tap()
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("My own tune")
        shot("its name")
        app.buttons["Add “My own tune” as it is written"].tap()
        XCTAssertTrue(app.staticTexts["My own tune"].waitForExistence(timeout: 60))
        app.buttons["Start over"].tap()
        step(own)
        sleep(18)
        app.buttons["Stop"].tap()
        XCTAssertTrue(title("Likely").waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["My own tune"].exists)
        shot("known now")
        app.buttons["Start over"].tap()
        app.buttons["Stop"].tap()
        see("Too few notes to search with.", 30)
        shot("nothing played")
    }

    /// A picture from the library.
    func testIdentifyPicture() throws {
        step("picture")
        sleep(6)
        app.buttons["Repertoire"].tap()
        try XCTSkipUnless(app.buttons["What is this piece?"].waitForExistence(timeout: 10), "this copy of the app has no collection to search in")
        app.buttons["What is this piece?"].tap()
        app.buttons["Photo"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        sleep(3)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.3)).tap()
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 20))
        shot("reading")
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 400))
        sleep(1)
        shot("found")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Likely' OR label ==[c] 'By the heading'")).firstMatch.exists)
    }

    /// One of the user's own scores: bars chosen by two taps, and practised.
    /// A short piece is learned: read freely, then a section with the metronome; what it brought stands on the page.
    func testLearning() throws {
        step("add A")
        see("Connected")
        step("perfect")
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("chopin op 28 no 7")
        let prelude = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in A major'")).firstMatch
        XCTAssertTrue(prelude.waitForExistence(timeout: 10))
        prelude.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 15))
        app.buttons["Work on it"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        app.buttons["Step by step"].tap()
        XCTAssertTrue(any("First reading").waitForExistence(timeout: 10))
        shot("before")
        any("First reading").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'right'")).firstMatch.waitForExistence(timeout: 240))
        sleep(2)
        shot("read")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'First reading' AND label CONTAINS 'notes right'")).firstMatch.waitForExistence(timeout: 10))
        shot("after the first reading")
        any("Bars 1 to").tap()
        sleep(75)
        shot("section")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Bars 1 to' AND NOT label CONTAINS 'Not begun'")).firstMatch.waitForExistence(timeout: 10))
        shot("after the section")
        any("The whole piece, free").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'right'")).firstMatch.waitForExistence(timeout: 240))
        sleep(2)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Your tempo, bar by bar'")).firstMatch.waitForExistence(timeout: 10))
        shot("the tempo")
    }

    /// The page of the repertoire, without a keyboard: search with slips, the own list, next pieces, a piece, its files.
    func testRepertoire() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        shot("home")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 10))
        sleep(1)
        shot("empty")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("moonlihgt")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Beethoven'")).firstMatch.waitForExistence(timeout: 5))
        shot("search")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(title("Want to play").waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 5))
        XCTAssertTrue(title("Want to play").waitForExistence(timeout: 5))
        shot("list")
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("1 step harder").waitForExistence(timeout: 5))
        sleep(1)
        shot("harder")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'hardly practised yet'")).firstMatch.tap()
        XCTAssertTrue(any("Level to play").waitForExistence(timeout: 15))
        shot("piece")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Status'")).firstMatch.tap()
        app.buttons["Can play"].tap()
        XCTAssertTrue(app.switches["Keep it ready"].waitForExistence(timeout: 5))
        app.switches["Keep it ready"].switches.firstMatch.tap()
        app.buttons["Played today"].tap()
        XCTAssertTrue(any("Comes back").waitForExistence(timeout: 5))
        shot("can play")
        app.swipeUp()
        shot("like it")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(title("Can play").waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        // It is there after a new start.
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Can play").waitForExistence(timeout: 10))
        shot("after a new start")
        // A score that the app has opens in Pieces.
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("chopin op 28 no 4")
        let prelude = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in E minor'")).firstMatch
        XCTAssertTrue(prelude.waitForExistence(timeout: 10))
        prelude.tap()
        XCTAssertTrue(any("Level to play").waitForExistence(timeout: 10))
        XCTAssertTrue(any("first edition").exists)
        app.buttons["Print"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
        sleep(2)
        shot("print")
        app.navigationBars.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 10))
        app.buttons["Work on it"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        sleep(1)
        shot("score")
        app.buttons["Step by step"].tap()
        XCTAssertTrue(any("First reading").waitForExistence(timeout: 10))
        XCTAssertTrue(any("Bars 1 to").exists)
        shot("step by step")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Step by step"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(any("Scans at IMSLP").waitForExistence(timeout: 5))
        shot("learning")
        // One that only scans hold: the page says so and offers what there is.
        app.navigationBars.buttons.firstMatch.tap()
        app.searchFields.firstMatch.tap()
        if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }
        app.searchFields.firstMatch.typeText("rachmaninoff op 3 no 2")
        let bare = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'in C-sharp minor' AND label CONTAINS 'Moscow'")).firstMatch
        XCTAssertTrue(bare.waitForExistence(timeout: 10))
        bare.tap()
        XCTAssertTrue(any("cannot read them from a scan").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Work on it"].exists)
        shot("only a scan")
        // A sonata leads to its movements.
        app.navigationBars.buttons.firstMatch.tap()
        app.searchFields.firstMatch.tap()
        app.buttons["Clear text"].tap()
        app.searchFields.firstMatch.typeText("beethoven op 53")
        let sonata = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Waldstein'")).firstMatch
        XCTAssertTrue(sonata.waitForExistence(timeout: 10))
        sonata.tap()
        XCTAssertTrue(any("The scores are with its parts below").waitForExistence(timeout: 10))
        XCTAssertTrue(any("Allegro con brio").exists)
        shot("parts")
    }

    /// The user's books, without a keyboard: by number and by title, one that nobody knows, pieces by hand, and what follows for the other pages. The camera is not in the simulator.
    func testBooks() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        let mine = app.buttons["My books"]
        shot("Repertoire")
        mine.tap()
        XCTAssertTrue(app.navigationBars["My books"].waitForExistence(timeout: 5))
        shot("no books")
        let search = app.searchFields.firstMatch
        func type(_ text: String) { search.tap(); search.typeText(text) }
        func row(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        // A title, one tap.
        type("chopin nocturnes henle")
        XCTAssertTrue(row("HN 185").waitForExistence(timeout: 10))
        shot("typed title")
        row("HN 185").tap()
        XCTAssertTrue(title("1 book").waitForExistence(timeout: 5))
        // Numbers as under a barcode: single works, the Real Book, and one that nobody has.
        for number in ["9790201800325", "9780634060380", "9781480352636", "9790999999997"] { type(number + "\n") }
        XCTAssertTrue(title("5 books").waitForExistence(timeout: 5))
        XCTAssertTrue(row("Not found in any catalogue").waitForExistence(timeout: 40))
        shot("books")
        row("HN 185").tap()
        XCTAssertTrue(title("Pieces").waitForExistence(timeout: 5))
        shot("one book")
        app.navigationBars.buttons.firstMatch.tap()
        row("Real Book").tap()
        XCTAssertTrue(title("Also in the book, not in the list of pieces").waitForExistence(timeout: 5))
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Want to play"].waitForExistence(timeout: 5))
        shot("the Real Book")
        app.navigationBars.buttons.firstMatch.tap()
        // Pieces by the search, one tap each.
        row("Not found in any catalogue").tap()
        XCTAssertTrue(app.textFields["Title of the book"].waitForExistence(timeout: 5))
        shot("not found")
        type("fur elise")
        XCTAssertTrue(row("Beethoven").waitForExistence(timeout: 10))
        row("Beethoven").tap()
        XCTAssertTrue(row("In the book").waitForExistence(timeout: 5))
        shot("a piece by hand")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title("Pieces").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("books landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        // Next pieces out of the books only.
        let only = app.switches["Only from my books"]
        for _ in 0..<4 where !(only.waitForExistence(timeout: 1) && only.isHittable) { app.swipeUp() }
        only.switches.firstMatch.tap()
        sleep(1)
        app.swipeDown()
        shot("only from my books")
        XCTAssertTrue(row("Anthology of Easier Classical Piano").waitForExistence(timeout: 10))
        search.tap()
        search.typeText("chopin op 9 no 2")
        XCTAssertTrue(row("HN 185").waitForExistence(timeout: 10))
        shot("the book in the search")
        app.staticTexts["Nocturne in E-flat major, Op. 9 No. 2"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Level to play"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !title("In your books").waitForExistence(timeout: 1) { app.swipeUp() }
        XCTAssertTrue(title("In your books").exists)
        shot("the book on the page of a piece")
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(mine.waitForExistence(timeout: 20))
        mine.tap()
        XCTAssertTrue(title("5 books").waitForExistence(timeout: 10))
    }

    func testMyScores() throws {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["My scores"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["My scores"].tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("autumn leaves")
        shot("search")
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        shot("piece")
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        shot("first bar")
        line(2).coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        shot("chosen")
        app.buttons["Practise in every key"].tap()
        XCTAssertTrue(app.buttons["Practised in every key"].waitForExistence(timeout: 5))
        shot("practised")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 of 17 known · not clean yet"].exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("list landscape")
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        sleep(1)
        shot("piece landscape")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'right hand alone'")).firstMatch.waitForExistence(timeout: 10))
        sleep(60)
        shot("hands")
        XCTAssertGreaterThan(accuracy(), 80)
        XCUIDevice.shared.orientation = .portrait
    }

    /// Finger exercises of Brahms and Liszt among the studies: found by name, drawn, and played in free tempo.
    func testStudies() throws {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Studies"].waitForExistence(timeout: 5), "this copy of the app has none")
        for (name, title) in [("brahms", "51 Exercises, No. 24a"), ("liszt", "Technical Exercises S. 146, No. 1 (C major, held notes, one finger repeats)")] {
            app.buttons["Studies"].tap()
            app.searchFields.firstMatch.tap()
            app.searchFields.firstMatch.typeText(title)
            let study = app.staticTexts[title].firstMatch
            XCTAssertTrue(study.waitForExistence(timeout: 10), title)
            shot("\(name) found")
            study.tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            sleep(1)
            study.tap()
            XCTAssertTrue(line(1).waitForExistence(timeout: 20))
            shot(name)
            app.buttons["Free tempo"].tap()
            app.buttons["Play"].tap()
            let report = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right · '")).firstMatch
            XCTAssertTrue(report.waitForExistence(timeout: 120), title)
            print("REPORT \(report.label)")
            // One loudness for all: of the Liszt's 574 the 8 for pp and p are wrong.
            XCTAssertTrue(report.label.hasPrefix(name == "brahms" ? "100% right" : "99% right") && report.label.contains("dynamics 0 of 8") == (name == "liszt"), report.label)
            shot("\(name) played")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Metronome"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Studies"].waitForExistence(timeout: 5))
        }
    }

    /// A picture handed over by another app: Photos, its share sheet, this app.
    func testShare() throws {
        app.terminate()
        step("picture")
        sleep(6)
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.launch()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for (place, name) in [(photos, "Continue"), (system, "Don’t Allow"), (photos, "Not Now")] where place.buttons[name].waitForExistence(timeout: 3) { place.buttons[name].tap() }
        sleep(2)
        shot("photos")
        // The newest one is the last of the grid, which has nine in a row and no elements of its own.
        let count = photos.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' Photos'")).firstMatch.label.filter(\.isNumber)
        print("PHOTOS \(count)")
        photos.coordinate(withNormalizedOffset: CGVector(dx: (Double((Int(count)! - 1) % 9) + 0.5) / 9, dy: 0.555)).tap()
        sleep(2)
        shot("photo")
        print("PHOTO \(photos.buttons.allElementsBoundByIndex.map(\.label))")
        photos.buttons["Share"].firstMatch.tap()
        sleep(3)
        shot("share")
        print("SHARE \(photos.cells.allElementsBoundByIndex.map(\.label)) \(photos.buttons.allElementsBoundByIndex.map(\.label))")
        let own = photos.cells.matching(NSPredicate(format: "label CONTAINS 'Piano Training'")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        own.tap()
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 30))
        shot("reading")
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 120))
        shot("read")
    }

    /// Read from a picture, compared, changed and confirmed.
    func testPicture() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(6)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        shot("ways")
        app.buttons["Photo or screenshot"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        sleep(3)
        shot("picker")
        // The newest one; its elements change while the picker loads.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.3)).tap()
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 20))
        shot("reading")
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 120))
        sleep(2)
        shot("read")
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3)).tap()
        sleep(1)
        shot("chosen")
        app.buttons["Listen"].tap()
        sleep(2)
        shot("listening")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("saved")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Technique by itself: the easiest first, and faster after exercises without a mistake.
    func testAutomaticTechnique() {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("setup")
        XCTAssertEqual(standing("Next: "), ["Next: Major, five fingers in one place"])
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("settings")
        app.buttons["Done"].tap()
        step("pedal")
        // After the practice round in free tempo.
        XCTAssertTrue(begun)
        // What the exercises on the page say, each once: "C major scale", "2 octaves · 60 quarter notes a minute · new".
        var seen: [String] = []
        for part in 0..<10 {
            for caption in app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'quarter notes a minute'")).allElementsBoundByIndex.map(\.label) where !seen.contains(caption) { seen.append(caption) }
            shot("part \(part)")
            sleep(12)
        }
        print("SEEN \(seen)")
        // One exercise through its keys, at one tempo.
        XCTAssertTrue(seen.first?.hasPrefix("C major, five fingers in one place\n") ?? false, "\(seen)")
        XCTAssertGreaterThan(Set(seen.map { $0.components(separatedBy: "\n")[0] }).count, 4)
        XCTAssertGreaterThan(accuracy(), 97)
    }

    /// A new exercise: a practice round that is not graded, then the first tempo. The settings of it stand on the page of each training; the first tempo is that of all.
    func testPracticeRound() {
        let sign = "Practice round: this one is not graded"
        for (training, wait) in [("Scales and exercises", 60.0), ("Rhythm", 60), ("Progressions", 90)] {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(#"{"waitForPedal":false}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "exact"] { step(name) }
            see("Connected")
            app.buttons[training].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5), training)
            app.buttons["Start"].tap()
            see(sign)
            shot("\(training), practice round")
            see("Practice round: not graded", wait)
            shot("\(training), graded")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES '(.*: )?100 ?% right.*' OR label CONTAINS 'clean at '")).firstMatch.waitForExistence(timeout: wait), training)
            shot("\(training), after it")
        }
        // Settings that come with the start hide what is changed afterwards.
        app.terminate()
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        see("Connected")
        app.buttons["Progressions"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        func find(_ element: XCUIElement) { for _ in 0..<16 where !element.isHittable { app.swipeUp(velocity: 500) } }
        for name in ["Practice round before a new exercise", "First tempo", "Tries at the first tempo"] {
            let row = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            find(row)
            XCTAssertTrue(row.exists, name)
        }
        XCTAssertTrue(app.buttons["With the metronome"].isSelected)
        shot("settings")
        let first = stepper("60 beats a minute")
        find(first)
        first.buttons.element(boundBy: 1).tap()
        app.buttons["Off"].tap()
        app.buttons["Done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        // The first tempo is that of Technique, too; the practice round is not.
        app.buttons["Scales and exercises"].tap()
        app.buttons["Settings"].tap()
        find(app.buttons["In free tempo"])
        XCTAssertTrue(app.buttons["In free tempo"].isSelected)
        find(stepper("65 beats a minute"))
        XCTAssertTrue(stepper("65 beats a minute").exists)
        shot("settings of Technique")
        app.buttons["Done"].tap()
    }

    /// Another way of writing, with the usual one at the answer; an inversion with a wrong lowest note; a way that the
    /// automatic mode has not shown yet; a chord looked up in the order. The settings are given at the start.
    func testChordSymbols() {
        func start(_ settings: String) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            enter(app.buttons["Chord notation"])
        }
        func symbol(_ names: [String], line: UInt = #line) {
            let shown = app.staticTexts.matching(NSPredicate(format: "label IN %@", names)).firstMatch
            XCTAssertTrue(shown.waitForExistence(timeout: 10), "\(names)", line: line)
        }
        step("add A")
        see("Connected")
        start(#"{"chordSource":"both","autoChords":false,"byFrequency":false,"roots":[0],"chords":["maj7"],"otherWritings":100,"inversions":false,"otherBass":false,"chordSpacing":4}"#)
        symbol(["CΔ", "CΔ7", "CM7", "Cma7"])
        XCTAssertFalse(app.staticTexts["= Cmaj7"].exists)
        shot("other way of writing")
        see("= Cmaj7")
        see("Correct")
        shot("the usual way at the answer")
        step("turned")
        start(#"{"chordSource":"both","chordOrder":["0:|4","9:m|10"],"otherWritings":0,"chordHelp":false,"chordRule":{"few":4,"start":4,"most":4}}"#)
        see("The notes are right, the lowest one is not", 40)
        shot("wrong lowest note")
        symbol(["C/E", "Am/G"])
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        shot("inversion")
        step("perfect")
        start(#"{"chordSource":"both","autoFrequent":2,"otherWritings":100,"chordRule":{"firm":1}}"#)
        see("New way of writing", 40)
        shot("new way of writing")
        see("Correct")
        shot("new way of writing, answered")
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.switches["The root has to be the lowest note"].exists { app.swipeUp(velocity: 400) }
        XCTAssertTrue(app.switches["Inversions, as C/E"].exists)
        shot("settings")
        step("silent")
        start(#"{"chordSource":"both"}"#)
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.buttons["Order"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Order"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("Bb7#9")
        XCTAssertTrue(app.buttons["B♭7♯9 next"].waitForExistence(timeout: 5))
        shot("found in the order")
        app.buttons["B♭7♯9 next"].tap()
        app.navigationBars["Order"].buttons.firstMatch.tap()
        sleep(1)
        if app.navigationBars["Order"].exists { app.navigationBars["Order"].buttons.firstMatch.tap() }
        app.buttons["Done"].tap()
        sleep(1)
        XCTAssertEqual(standing("Next: "), ["Next: B♭7♯9"])
    }

    /// Chords by themselves: a new one shows its notes at a wrong answer, or when none comes; played from there it is not
    /// counted. Then right answers: more chords come in, but none is known on the first day.
    func testAutomaticChords() {
        step("add A")
        see("Connected")
        step("silent")
        enter(app.buttons["Chord notation"])
        see("New chord")
        XCTAssertFalse(sheet.exists)
        XCTAssertFalse(app.buttons["Chosen"].exists)
        XCTAssertEqual(standing("Known: "), ["Known: 0 of 2508"])
        XCTAssertEqual(standing("Learning ").map { String($0.prefix(10)) }, ["Learning G", "Learning C"])
        see("Play these notes")
        XCTAssertTrue(sheet.exists)
        XCTAssertEqual(standing("Learning ").filter { $0.hasSuffix("0 of 7") }.count, 2)
        XCTAssertEqual(score(), [])
        shot("notes without an answer")
        step("loud")
        app.navigationBars.buttons.firstMatch.tap()
        enter(app.buttons["Chord notation"])
        // Leaving the page has ended the session: the count begins anew, with the other one.
        see("Incorrect")
        shot("after a wrong answer")
        see("Correct")
        XCTAssertEqual(score(), [0, 1, 0])
        step("perfect")
        app.navigationBars.buttons.firstMatch.tap()
        enter(app.buttons["Chord notation"])
        sleep(25)
        shot("goes on")
        XCTAssertEqual(standing("Known: "), ["Known: 0 of 2508"])
        XCTAssertNotEqual(standing("Learning ").map { String($0.prefix(10)) }, ["Learning G", "Learning C"])
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("goes on landscape")
        XCUIDevice.shared.orientation = .portrait
        manual()
        XCTAssertTrue(app.buttons["Choose chords"].waitForExistence(timeout: 3))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("off landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The settings behind the gear: a rule that makes chords known on the first day, kept after a new start, then the
    /// first values again; the pages of the three trainings.
    func testOptions() {
        func set(_ start: String, _ button: Int, _ times: Int, line: UInt = #line) {
            // The row itself takes no touch, its buttons do.
            for _ in 0..<16 where !stepper(start).buttons.element(boundBy: button).isHittable { app.swipeUp(velocity: 400) }
            XCTAssertTrue(stepper(start).buttons.element(boundBy: button).isHittable, start, line: line)
            // The label changes at each tap; the place stays.
            let place = stepper(start).buttons.element(boundBy: button).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let point = place.screenPoint, window = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            for _ in 0..<times { window.withOffset(CGVector(dx: point.x, dy: point.y)).tap() }
        }
        func flip(_ name: String) {
            for _ in 0..<16 where !app.switches[name].isHittable { app.swipeUp(velocity: 400) }
            app.switches[name].switches.firstMatch.tap()
        }
        func pages(_ name: String, _ count: Int) {
            for page in 1...count { shot("\(name) \(page)"); app.swipeUp() }
            // From the top again.
            app.buttons["Done"].tap()
            app.buttons["Settings"].tap()
            sleep(1)
        }
        step("add A")
        see("Connected")
        home {
            XCTAssertTrue(stepper("soft (49 of 127)").exists)
            stepper("soft (49 of 127)").buttons.element(boundBy: 1).tap()
            XCTAssertTrue(stepper("soft (54 of 127)").waitForExistence(timeout: 3))
            shot("home settings")
        }
        play("Everything on the keyboard")
        enter(app.buttons["Chord notation"])
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        XCTAssertTrue(stepper("7 right in a row, Known after").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["At least 2, 4, 8, 16, 32 other questions between. The last one on another day."].exists)
        pages("chords", 2)
        set("7 right in a row, Known after", 0, 5)
        XCTAssertTrue(stepper("2 right in a row, Known after").waitForExistence(timeout: 3))
        flip("The last one on another day")
        XCTAssertTrue(app.staticTexts["At least 2 other questions between."].waitForExistence(timeout: 3))
        shot("chords, own rule")
        step("perfect")
        app.buttons["Done"].tap()
        sleep(25)
        shot("known on the first day")
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 2") })
        XCTAssertGreaterThan(Int(standing("Known: ")[0].components(separatedBy: " ")[1]) ?? 0, 1)
        app.terminate()
        app.launch()
        see("Connected")
        home {
            XCTAssertTrue(stepper("soft (54 of 127)").exists)
            for _ in 0..<8 where !app.buttons["Default values"].isHittable { app.swipeUp() }
            reset("Default values")
            for _ in 0..<8 where !stepper("soft (49 of 127)").exists { app.swipeDown() }
            XCTAssertTrue(stepper("soft (49 of 127)").waitForExistence(timeout: 3))
        }
        enter(training)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 7") })
        app.buttons["Settings"].tap()
        XCTAssertTrue(stepper("7 right in a row, Known after").waitForExistence(timeout: 5))
        pages("ear", 2)
        app.buttons["Done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        enter(app.buttons["Chord notation"])
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        XCTAssertTrue(stepper("2 right in a row, Known after").waitForExistence(timeout: 5))
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        app.buttons["Default values"].tap()
        app.alerts.buttons["Cancel"].tap()
        sleep(1)
        app.buttons["Done"].tap()
        sleep(1)
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 2") }, "kept at Cancel")
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        reset("Default values")
        app.buttons["Done"].tap()
        sleep(1)
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 7") })
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(stepper("80% right, Target").waitForExistence(timeout: 5))
        stepper("80% right, Target").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("81% right, Target").waitForExistence(timeout: 3))
        shot("sight reading")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The tempo stays from 76 to 86%'")).firstMatch.waitForExistence(timeout: 5))
        pages("reading", 4)
        set("4 beats, Count before the start", 0, 2)
        XCTAssertTrue(stepper("2 beats, Count before the start").waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        app.buttons["Settings"].tap()
        sleep(1)
        shot("reading landscape")
        app.buttons["Done"].tap()
        sleep(1)
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 2"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
    }

    /// Another colour for the right notes, picked as the user does; the pictures show it on the staff.
    func testColor() {
        step("add A")
        see("Connected")
        app.buttons["Sight reading"].tap()
        book()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        sleep(1)
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        app.colorWells.firstMatch.tap()
        let grid = app.otherElements["Color Spectrum"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        // A blue in the middle of the grid's second column.
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.125, dy: 0.45)).tap()
        shot("picker")
        // Beside the picker, it closes.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.45)).tap()
        sleep(1)
        shot("beside")
        print("PICKER still there: \(grid.exists)")
        func right() -> String { app.colorWells.firstMatch.value as? String ?? "" }
        XCTAssertTrue(right().contains("blue"), right())
        app.buttons["Done"].tap()
        sleep(1)
        shot("after Done")
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 8))
        sleep(10)
        shot("blue notes")
        app.terminate()
        app.launch()
        see("Connected")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        XCTAssertTrue(right().contains("blue"), right())
        reset("Default values")
        sleep(1)
        XCTAssertTrue(right().contains("green"), right())
    }

    /// Sight reading by itself, with only the upper staff played: C and Am, one after the other, slower after the first
    /// one, then the left hand alone.
    /// The order in which the chords and notes come in: one put next, one dragged, the first order again.
    func testOrder() {
        func order() {
            app.buttons["Settings"].tap()
            for _ in 0..<16 where !app.buttons["Order"].isHittable { app.swipeUp(velocity: 400) }
            app.buttons["Order"].tap()
            XCTAssertTrue(app.buttons["Default order"].waitForExistence(timeout: 5))
        }
        func close() {
            app.navigationBars["Order"].buttons.firstMatch.tap()
            app.buttons["Done"].tap()
            sleep(1)
        }
        step("add A")
        see("Connected")
        enter(app.buttons["Chord notation"])
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(Set(standing("Learning ")), ["Learning G: 0 of 7", "Learning C: 0 of 7"])
        let first = standing("Next: ")
        order()
        shot("order")
        XCTAssertFalse(app.buttons["Default order"].isEnabled)
        let chosen = app.buttons.matching(NSPredicate(format: "label ENDSWITH ' next'")).element(boundBy: 6)
        let name = String(chosen.label.dropLast(5))
        chosen.tap()
        XCTAssertTrue(app.buttons["Default order"].isEnabled)
        sleep(1)
        shot("one put next")
        close()
        XCTAssertEqual(standing("Next: "), ["Next: \(name)"])
        XCTAssertNotEqual(first, ["Next: \(name)"])
        app.terminate()
        app.launch()
        see("Connected")
        enter(app.buttons["Chord notation"])
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(standing("Next: "), ["Next: \(name)"])
        order()
        reset("Default order")
        close()
        XCTAssertEqual(standing("Next: "), first)
        app.navigationBars.buttons.firstMatch.tap()
        enter(training)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        let note = standing("Next: ")
        order()
        // The sixth row above the fourth, by the handles at the right edge.
        let handles = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        let rows = handles.count > 0 ? handles : app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        print("HANDLES \(rows.allElementsBoundByIndex.prefix(8).map(\.label))")
        XCTAssertGreaterThan(rows.count, 6)
        rows.element(boundBy: 5).press(forDuration: 0.6, thenDragTo: rows.element(boundBy: 3))
        sleep(1)
        shot("one dragged")
        XCTAssertTrue(app.buttons["Default order"].isEnabled)
        close()
        XCTAssertNotEqual(standing("Next: "), note)
    }

    /// The page itself: sizes, rows of errors, the wait before the first question, the pedal, the moving bar.
    func testPage() {
        func set(_ start: String, _ button: Int, _ times: Int, line: UInt = #line) {
            // What lies below the sheet's edge counts as hittable, too.
            func reachable() -> Bool { let it = stepper(start).buttons.element(boundBy: button); return it.isHittable && it.frame.maxY < app.frame.height * 0.88 }
            for _ in 0..<20 where !reachable() { app.swipeUp(velocity: 400) }
            XCTAssertTrue(reachable(), start, line: line)
            let point = stepper(start).buttons.element(boundBy: button).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).screenPoint
            let window = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            for _ in 0..<times { window.withOffset(CGVector(dx: point.x, dy: point.y)).tap() }
        }
        step("add A")
        see("Connected")
        home { XCTAssertTrue(stepper("20 ms").exists) }
        enter(training)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        sleep(2)
        shot("ear, first size")
        app.buttons["Settings"].tap()
        set("100%, Size of the staff", 0, 5)
        XCTAssertTrue(stepper("50%, Size of the staff").waitForExistence(timeout: 3))
        set("5, Rows", 1, 5)
        XCTAssertTrue(stepper("10, Rows").waitForExistence(timeout: 3))
        shot("ear settings")
        app.buttons["Done"].tap()
        sleep(2)
        shot("ear, half the size, 10 rows")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("ear landscape, 10 rows")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        for _ in 0..<20 where !app.switches["Cursor that moves with the music"].isHittable { app.swipeUp(velocity: 400) }
        app.switches["Cursor that moves with the music"].switches.firstMatch.tap()
        set("100% of the width, Size of the music", 0, 6)
        XCTAssertTrue(stepper("70% of the width, Size of the music").waitForExistence(timeout: 3))
        shot("reading settings, sheet music")
        for _ in 0..<20 where !app.buttons["Left"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Left"].tap()
        shot("reading settings, pedal")
        app.buttons["Done"].tap()
        sleep(1)
        see("Press the left pedal to start. Press it again to pause.", 5)
        step("pedal")
        sleep(2)
        XCTAssertTrue(app.buttons["Start"].exists, "the middle pedal does nothing now")
        step("pedal left")
        XCTAssertTrue(begun)
        sleep(9)
        shot("reading, 70%, no bar")
        step("pedal left")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 3))
    }

    /// The time of each training today and in the last seven days, its target, and the page with all statistics.
    func testPractice() {
        func label(_ start: String) -> String {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch.label
        }
        step("add A")
        see("Connected")
        open("Today")
        open("Past 7 days")
        XCTAssertEqual(label("Today Notes and chords by ear"), "Today Notes and chords by ear: 0 of 10 min")
        XCTAssertEqual(label("7 days Chord notation"), "7 days Chord notation: 0 min")
        shot("empty")
        home {
            app.buttons["Home screen and daily targets"].firstMatch.tap()
            XCTAssertTrue(app.switches["Rhythm"].waitForExistence(timeout: 5))
            // One minute is no step of the target: five are, and the days before are made by "STEP history".
            stepper("10 minutes a day, Chord notation").buttons.element(boundBy: 0).tap()
            stepper("10 minutes a day, Sight reading").buttons.element(boundBy: 0).tap()
            XCTAssertTrue(stepper("5 minutes a day, Sight reading").waitForExistence(timeout: 3))
            stepper("5 minutes a day, Sight reading").buttons.element(boundBy: 0).tap()
            XCTAssertTrue(stepper("no target, Sight reading").waitForExistence(timeout: 3))
            shot("targets")
            app.navigationBars["Home screen"].buttons.firstMatch.tap()
        }
        XCTAssertEqual(label("Today Chord notation"), "Today Chord notation: 0 of 5 min")
        // Without a target and without any time it has no row.
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Sight reading'")).firstMatch.exists)
        enter(training)
        see("Automatic")
        sleep(45)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        print("PRACTICE \(label("7 days Notes and chords by ear"))")
        XCTAssertEqual(label("7 days Notes and chords by ear"), "7 days Notes and chords by ear: 1 min")
        XCTAssertEqual(label("7 days Chord notation"), "7 days Chord notation: 0 min")
        shot("after 45 seconds")
        app.terminate()
        step("history")
        sleep(3)
        app.launch()
        see("Connected")
        print("PRACTICE \(label("Today Notes and chords by ear")) | \(label("Today Chord")) | \(label("7 days Notes and chords by ear")) | \(label("7 days Chord")) | \(label("7 days Sight"))")
        XCTAssertEqual(label("Today Notes and chords by ear"), "Today Notes and chords by ear: 7 of 10 min")
        XCTAssertEqual(label("Today Chord notation"), "Today Chord notation: 6 of 5 min, reached")
        shot("a week")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("a week, landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        app.buttons["Statistics"].tap()
        XCTAssertTrue(app.buttons["30 days"].waitForExistence(timeout: 5))
        for span in ["30 days", "7 days", "12 months", "All time"] {
            app.buttons[span].tap()
            sleep(1)
            shot("statistics, \(span)")
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notes and chords by ear: Time'")).firstMatch.tap()
        sleep(2)
        shot("one training")
        // The heading stands in capitals.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Most errors, all time'")).firstMatch.waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        app.swipeUp()
        sleep(1)
        shot("statistics, below")
        app.terminate()
        outside("all history")
        app.launch()
        see("Connected")
        XCTAssertEqual(label("7 days Scales and exercises"), "7 days Scales and exercises: 48 min")
        /// However much stands above them, each training can be tapped.
        func reach(_ way: String) {
            for name in ["Sight reading", "Leaving notes out", "Rhythm", "Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes", "Scales and exercises", "Chord notation", "Progressions", "Lead sheets", "Keys, intervals, analysis", "Learn a piece", "Improvisation"] {
                let button = app.buttons[name]
                for _ in 0..<3 where !button.isHittable { app.swipeUp() }
                XCTAssertTrue(button.isHittable, "\(name) cannot be reached, \(way)")
            }
        }
        shot("a week of all trainings")
        reach("upright")
        shot("scrolled")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        app.swipeDown()
        sleep(1)
        shot("a week of all trainings, landscape")
        reach("on its side")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A picture of what no other test shows: the pedal's signs, the top note of a chord, a tempo that changes, chords over another bass note.
    func testSigns() {
        step("silent")
        step("add A")
        see("Connected")
        func technique(_ material: String, _ form: String, _ drill: String) -> String {
            "\"autoTechnique\":false,\"technique\":{\"materials\":[\"\(material)\"],\"forms\":[\"\(form)\"],\"drill\":{\(drill)}}"
        }
        let all: [(String, String, String)] = [
            ("pedal joins chords", "Scales and exercises", technique("cadence", "Chords joined by the pedal", "")),
            ("pedal under broken chords", "Scales and exercises", technique("cadence", "Broken chords in the pedal", "")),
            ("pedal holds the bass", "Scales and exercises", technique("cadence", "Bass notes held by the pedal", "")),
            ("top note", "Scales and exercises", technique("M", "Block chords", "\"loudness\":\"Highest note of each chord louder\"")),
            ("held by the third finger", "Scales and exercises", technique("major", "One note held", "\"holder\":3")),
            ("ritardando", "Rhythm", "\"autoRhythm\":false,\"rhythm\":{\"skills\":[\"atempo\"]}"),
            ("by oneself", "Rhythm", "\"autoRhythm\":false,\"rhythm\":{\"skills\":[\"alone\"]}"),
            ("falling bass, symbols", "Progressions", "\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"I-V/3-vi-I/5-IV-I/3-ii-V\"]}"),
            ("falling bass, numerals", "Progressions", "\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"I-V/3-vi-I/5-IV-I/3-ii-V\"],\"shown\":\"Numerals\"}"),
            ("falling bass, numbers", "Progressions", "\"autoHarmony\":false,\"harmony\":{\"progressions\":[\"I-V/3-vi-I/5-IV-I/3-ii-V\"],\"shown\":\"Numerals\",\"numbers\":true}"),
        ]
        for (name, training, settings) in all {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\(settings)}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            app.buttons[training].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5), name)
            XCTAssertTrue(app.buttons["Start"].isEnabled, "\(name): nothing to play")
            app.buttons["Start"].tap()
            XCTAssertTrue(line(1).waitForExistence(timeout: 10), name)
            sleep(2)
            shot(name)
        }
    }

    /// A training whose choice holds nothing: its turn ends by itself.
    func testEmptyChoice() {
        step("silent")
        step("add A")
        see("Connected")
        app.terminate()
        // Major scales in no major key: nothing. With Theory beside it, then alone.
        for others in [["solo", "mistakes", "notes", "byEar", "shift", "chords", "harmony", "leads", "keys", "spare", "rhythm", "passages"], ["solo", "mistakes", "notes", "byEar", "shift", "chords", "harmony", "leads", "keys", "spare", "rhythm", "passages", "theory"]] {
            app.launchArguments = ["-checkUp", "YES", "-settings", "<" + Data("{\"practiceWithout\":[\(others.map { "\"\($0)\"" }.joined(separator: ","))],\"technique\":{\"chosen\":true,\"materials\":[\"major\"],\"keys\":[15,16]}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            see("Left out of Automatic practice, because nothing goes with what is chosen there: Scales and exercises")
            shot("home, \(11 - others.count) left")
            XCTAssertEqual(app.buttons["Automatic practice"].isEnabled, others.count == 10)
            if others.count == 10 {
                app.buttons["Automatic practice"].tap()
                app.buttons["Begin now"].tap()
                XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 10))
                app.buttons["Skip"].tap()
                // Theory was all there was.
                XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
                shot("over")
            }
            app.terminate()
        }
    }

    /// Bars that were chosen and are gone after "Change notes": the page goes on with what is there.
    func testBarsGone() {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        for (bar, keys) in ["60 62 64 65", "67 65 64 62", "60 64 67 72"].enumerated() {
            step("keys \(keys)")
            XCTAssertTrue(app.staticTexts["Bar \(bar + 2), press the next notes"].waitForExistence(timeout: 10))
        }
        app.buttons["Confirm"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'C · ' AND label ENDSWITH ' bars'")).firstMatch
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        print("PIECE \(piece.label)")
        piece.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        shot("last bar chosen")
        app.buttons["Change notes"].tap()
        XCTAssertTrue(app.buttons["Bar"].waitForExistence(timeout: 10))
        for _ in 0..<2 {
            app.buttons["Bar"].tap()
            app.buttons["Delete the bar"].tap()
            sleep(1)
        }
        shot("two deleted")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        shot("what is left")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right'")).firstMatch.waitForExistence(timeout: 30))
        shot("played")
    }

    /// Staves reach as far as their notes, whatever is asked, and nothing on the page tells how many signs a key has.
    func testStaves() {
        func begin(_ settings: String, _ button: String) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "perfect"] { step(name) }
            see("Connected")
            enter(app.buttons[button])
        }
        func theory(_ kind: String, _ item: String) { begin("{\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"\(kind)\"],\"chosen\":[\"\(item)\"],\"spacing\":2.5}}", "Keys, intervals, analysis") }
        func said(_ text: String, line: UInt = #line) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 40), text, line: line) }
        for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = way
            let name = way == .portrait ? "portrait" : "landscape"
            for (notes, count) in [("48", 1), ("24,28,31,96,100,103", 6), ("60,64,67", 14)] {
                begin("{\"autoNotes\":false,\"notes\":[\(notes)],\"count\":\(count),\"spacing\":1.2,\"duration\":0.2}", "Notes and chords by ear")
                see("Correct", 40)
                XCTAssertTrue(sheet.exists)
                shot("ear \(count) \(name)")
            }
            theory("signature", "signature:signs17")
            said("Play the sharps or flats of B♭ minor in their order, then B♭")
            said("Play the notes one after the other.*")
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' of 5' OR label CONTAINS ' of 6' OR label CONTAINS '·  '")).firstMatch.exists)
            shot("signs asked \(name)")
            said("B♭ E♭ A♭ D♭ G♭")
            shot("signs right \(name)")
            XCTAssertEqual(score().last, 100)
            theory("scale", "scale:halfWhole")
            said("Play .*diminished scale.*")
            shot("scale asked \(name)")
            said("([A-G].? ?){9}")
            shot("scale right \(name)")
        }
    }

    /// The page tells before the end of an exercise whether a count-off follows or the music goes on.
    func testCountOffSign() {
        func begin(_ settings: String) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "exact"] { step(name) }
            see("Connected")
            app.buttons["Sight reading"].tap()
            step("pedal")
        }
        func sign(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch }
        begin("{\"tempo\":120,\"autoKeys\":false,\"ahead\":2}")
        XCTAssertTrue(sign("Count-off, 4 beats").waitForExistence(timeout: 30))
        sleep(1)
        shot("count-off to come")
        for number in 1...6 { usleep(1_500_000); shot("count-off \(number)") }
        XCTAssertTrue(sign("Count-off, 8 beats").waitForExistence(timeout: 60))
        shot("another key")
        begin("{\"tempo\":120,\"autoKeys\":false,\"ahead\":2,\"gap\":0,\"gapSame\":0}")
        XCTAssertTrue(sign("Goes on").waitForExistence(timeout: 30))
        for number in 1...4 { usleep(2_500_000); shot("goes on \(number)") }
        // Another key is counted off all the same, by a whole bar.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Count-off'")).firstMatch.waitForExistence(timeout: 40))
        shot("another key without a wait")
    }

    /// Everything on the keyboard: the metronome and the singer sound from a piano that answers, else from the iPad (what the piano gets stands in the log of
    /// the test's keyboard), and the switch puts the metronome back on the iPad.
    func testPianoSounds() {
        func begin(_ keyboard: String, _ more: [String] = [], chooses: String? = nil) {
            app.terminate()
            let settings = #"{"tempo":100,"ahead":2,"reading":{"kinds":["Accompaniment"]},"options":{"sings":true}}"#
            app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"] + more
            app.launch()
            for name in ["leave", keyboard, "exact"] { step(name) }
            if let chooses { home { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", chooses)).firstMatch.tap() } }
            see("Connected")
            app.buttons["Sight reading"].tap()
            step("pedal")
            sleep(12)
            step("pedal")
            sleep(2)
        }
        begin("add A")
        app.navigationBars.buttons.firstMatch.tap()
        home { shot("the switch"); XCTAssertTrue(app.switches["Metronome from the piano"].exists || app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Metronome from the piano'")).firstMatch.exists) }
        begin("add A", ["-clicksOnKeyboard", "NO"])
        begin("add B", chooses: "Piano-B")
    }

    /// In the check-up of each training there is a way out of guessing: the next question comes, and soon the check-up is over.
    func testDontKnowQuestions() { dontKnow(["notes", "byEar", "shift", "chords", "theory", "mistakes"]) }
    func testDontKnowReading() { dontKnow(["keys", "spare", "rhythm", "technique"]) }
    func testDontKnowHarmony() { dontKnow(["harmony", "leads", "solo"]) }

    private func dontKnow(_ trainings: Set<String>) {
        step("silent")
        step("add A")
        see("Connected")
        let all = ["solo": "Improvisation", "mistakes": "Finding mistakes", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "shift": "Transposing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "harmony": "Progressions", "leads": "Lead sheets", "keys": "Sight reading", "spare": "Leaving notes out",
                   "rhythm": "Rhythm", "technique": "Scales and exercises"], questions: Set = ["notes", "byEar", "shift", "chords", "theory", "mistakes"]
        for (own, title) in all.sorted(by: { $0.key < $1.key }) where trainings.contains(own) {
            app.terminate()
            let others = (all.keys + ["passages"]).filter { $0 != own }.map { "\"\($0)\"" }.joined(separator: ",")
            app.launchArguments = ["-checkUp", "YES", "-settings", "<" + Data("{\"heard\":{},\"practiceWithout\":[\(others)]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            app.buttons["Automatic practice"].tap()
            XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 5), title)
            app.buttons["Begin now"].tap()
            let button = app.buttons[questions.contains(own) ? "I don’t know" : "I can’t play this"]
            XCTAssertTrue(button.waitForExistence(timeout: 20), title)
            sleep(3)
            shot("\(title) asked")
            button.tap()
            usleep(600_000)
            shot("\(title) passed")
            var taps = 1
            // Two or three kinds that are not known end it; Technique and Sight reading take some more.
            for _ in 0..<60 {
                guard button.waitForExistence(timeout: 4) else { break }
                if button.isHittable, button.isEnabled { button.tap(); taps += 1 }
                sleep(1)
            }
            print("TAPS \(title) \(taps)")
            XCTAssertFalse(button.exists, "\(title): still a check-up after \(taps)")
            XCTAssertLessThan(taps, 25, title)
            shot("\(title) after it")
        }
    }

    /// The pedal starts, pauses and goes on in every training, with one sign that says so; in Automatic practice, too.
    func testPedal() {
        step("silent")
        step("add A")
        see("Connected")
        func pedal(_ title: String) {
            see(sign, 10)
            XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 5), title)
            sleep(3)
            // Nothing is counted or asked yet.
            XCTAssertFalse(app.staticTexts["Listen"].exists || app.staticTexts["Play the note"].exists || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.exists, title)
            shot("\(title) waits")
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(title) does not begin")
            XCTAssertFalse(app.staticTexts[sign].exists, title)
            sleep(3)
            step("pedal")
            see(sign, 5)
            XCTAssertTrue(app.buttons["Continue"].exists, title)
            shot("\(title) paused")
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(title) does not go on")
            // The settings hold it, and it goes on by itself.
            if app.buttons["Settings"].exists {
                app.buttons["Settings"].tap()
                XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
                app.buttons["Done"].tap()
                XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(title) after the settings")
            }
        }
        for title in ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes", "Chord notation", "Keys, intervals, analysis", "Sight reading", "Leaving notes out", "Rhythm", "Scales and exercises", "Progressions", "Lead sheets", "Improvisation"] {
            let button = app.buttons[title]
            if !button.isHittable { app.swipeUp() }
            button.tap()
            if app.buttons["Start"].waitForExistence(timeout: 3) {
                see(sign, 5)
                shot("\(title), before")
                app.buttons["Start"].tap()
            }
            pedal(title)
            app.navigationBars.buttons.firstMatch.tap()
            if app.buttons["Start"].waitForExistence(timeout: 3) { app.navigationBars.buttons.firstMatch.tap() }
            XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
        }
        // A lost connection waits for the pedal, too.
        training.tap()
        see(sign)
        step("pedal")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        step("remove A")
        see("Keyboard disconnected")
        XCTAssertFalse(app.staticTexts[sign].exists)
        step("add A")
        see(sign)
        // Another pedal, and no wait: it begins by itself, and the pause names that pedal.
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"waitForPedal\":false,\"pedal\":67,\"options\":{}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A", "silent"] { step(name) }
        see("Connected")
        training.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == 'Play the note' OR label BEGINSWITH 'A new note' OR label BEGINSWITH 'New note'")).firstMatch.waitForExistence(timeout: 10), "it begins by itself")
        step("pedal")
        sleep(2)
        XCTAssertTrue(app.buttons["Pause"].exists, "the middle pedal does nothing now")
        step("pedal left")
        see("Press the left pedal to start. Press it again to pause.", 5)
        shot("left pedal")
    }

    /// Each training by itself in Automatic practice, from its first check-up on: it comes up and begins.
    func testEveryBlock() {
        step("silent")
        step("add A")
        see("Connected")
        let all = ["solo": "Improvisation", "mistakes": "Finding mistakes", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "shift": "Transposing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "harmony": "Progressions", "leads": "Lead sheets", "keys": "Sight reading", "spare": "Leaving notes out", "rhythm": "Rhythm", "technique": "Scales and exercises"]
        for (own, title) in all.sorted(by: { $0.key > $1.key }) {
            app.terminate()
            let others = (all.keys + ["passages"]).filter { $0 != own }.map { "\"\($0)\"" }.joined(separator: ",")
            app.launchArguments = ["-checkUp", "YES", "-settings", "<" + Data("{\"heard\":{},\"practiceWithout\":[\(others)]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            app.buttons["Automatic practice"].tap()
            XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 5), title)
            app.buttons["Begin now"].tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
            // Its own buttons come with its page.
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10), "\(title) does not begin")
            sleep(2)
            shot(title)
            // The pedal pauses, and the same question stands there after it.
            func words() -> Set<String> {
                var all: Set<String> = []
                func add(_ part: XCUIElementSnapshot) {
                    if part.elementType == .staticText { all.insert(part.label) }
                    part.children.forEach(add)
                }
                if let page = try? app.snapshot() { add(page) }
                return all.filter { !$0.isEmpty && Int($0) == nil && !$0.contains(" left") && !$0.contains(" minute") }
            }
            let before = words()
            step("pedal")
            XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5), title)
            sleep(3)
            if own == "theory" || own == "harmony" { shot("\(title), paused") }
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), title)
            sleep(3)
            let gone = before.subtracting(words())
            XCTAssertTrue(gone.isEmpty, "\(title): gone after the pause: \(gone)")
            // What is asked for, and while it is read the question waits.
            app.buttons["What to do"].tap()
            let about = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'What ' OR label BEGINSWITH 'On the page' OR label BEGINSWITH '1. Listen'")).firstMatch
            XCTAssertTrue(about.waitForExistence(timeout: 5), title)
            shot("\(title), explained")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.97)).tap()
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), title)
            XCTAssertFalse(about.exists, title)
            guard own == "theory" else { continue }
            // Closed in the middle of it: the block goes on.
            app.terminate()
            app.launch()
            see("Connected")
            app.buttons["Automatic practice"].tap()
            see("Goes on where it stopped")
            shot("goes on")
        }
    }

    /// Automatic practice: goes from training to training by itself, pauses by the pedal, leaves out, and tells at the end.
    func testAutomaticPractice() {
        step("add A")
        see("Connected")
        shot("home")
        let begin = app.buttons["Automatic practice"]
        home {
            // Blocks of one minute.
            shot("home settings")
            app.collectionViews.buttons["Automatic practice"].tap()
            // Without one training: automatic practice never takes it.
            XCTAssertTrue(app.staticTexts["Trainings it goes through"].waitForExistence(timeout: 3) || app.staticTexts["TRAININGS IT GOES THROUGH"].exists)
            for subject in ["Notes and chords by ear", "Chord notation", "Playing by ear"] { XCTAssertEqual(app.switches[subject].value as? String, "1", subject) }
            app.switches["Playing by ear"].switches.firstMatch.tap()
            XCTAssertEqual(app.switches["Playing by ear"].value as? String, "0")
            shot("trainings")
            app.buttons["Areas"].tap()
            XCTAssertTrue(app.navigationBars["Areas"].waitForExistence(timeout: 5))
            shot("areas")
            app.navigationBars["Areas"].buttons.firstMatch.tap()
            XCTAssertTrue(app.switches["Notes and chords by ear"].waitForExistence(timeout: 5))
            app.swipeUp()
            for (minutes, bound) in [3, 2].map({ ($0, "least") }) + [5, 4, 3, 2].map({ ($0, "most") }) {
                let it = stepper("\(minutes) min, An area has its turn for at \(bound)")
                XCTAssertTrue(it.waitForExistence(timeout: 3), "\(minutes) \(bound)")
                it.buttons.element(boundBy: 0).tap()
            }
            shot("settings")
            app.navigationBars["Automatic practice"].buttons["Settings"].tap()
        }
        begin.tap()
        see("First", 5)
        shot("card")
        step("perfect")
        /// The training that the block at hand is.
        func current() -> String {
            let names = ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Keys, intervals, analysis", "Chord notation", "Progressions", "Lead sheets", "Sight reading", "Leaving notes out", "Rhythm", "Scales and exercises", "Learn a piece", "Improvisation"]
            return names.first { app.staticTexts.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", $0, $0 + ": ")).firstMatch.exists } ?? "none"
        }
        var seen: [String] = []
        for number in 0..<3 {
            XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 20), "block \(number)")
            seen.append(current())
            // The card went by itself, and what comes stands there until the pedal starts it.
            see(sign, 5)
            sleep(1)
            shot("block \(number) \(seen[number]) waits")
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts[sign].exists)
            sleep(12)
            shot("block \(number) \(seen[number])")
            if number == 0 {
                step("pedal")
                see(sign, 5)
                shot("paused")
                step("pedal")
                sleep(2)
                XCTAssertFalse(app.staticTexts[sign].exists)
            }
            if number < 2 {
                see("Next", 150)
                shot("next after \(seen[number])")
            }
        }
        print("BLOCKS \(seen)")
        XCTAssertEqual(Set(seen).count, 3)
        XCTAssertFalse(seen.contains("Playing by ear"))
        app.buttons["Not today"].tap()
        see("Next", 5)
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 20))
        XCTAssertNotEqual(current(), seen[2])
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 20))
        XCTAssertNotEqual(current(), seen[2])
        app.buttons["End"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'This session'")).firstMatch.waitForExistence(timeout: 5))
        shot("end")
        app.buttons["Done"].tap()
        XCTAssertTrue(begin.waitForExistence(timeout: 5))
        shot("home after")
        XCUIDevice.shared.orientation = .landscapeLeft
        // A tap while the screen turns is lost.
        sleep(2)
        begin.tap()
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 20))
        XCTAssertNotEqual(current(), seen[2])
        sleep(5)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The pages of a ready score: each paper, the smallest and the largest staff, a fingering, the print dialogue, both ways round.
    func testPrint() throws {
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["My scores"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["My scores"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Clair de")
        let name = app.staticTexts["Clair de Lune – Debussy"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        sleep(3)
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        XCTAssertTrue(app.navigationBars.buttons["Print"].waitForExistence(timeout: 20))
        app.navigationBars.buttons["Print"].tap()
        let page = app.descendants(matching: .any)["Page 1"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 60))
        shot("A4")
        for paper in ["A3 booklet", "Henle's size"] {
            app.buttons[paper].tap()
            sleep(6)
            shot(paper)
        }
        app.buttons["A4"].tap()
        let size = stepper("Staff")
        XCTAssertTrue(size.label.hasPrefix("Staff 6"), size.label)
        for _ in 0..<8 where size.buttons.element(boundBy: 0).isEnabled { size.buttons.element(boundBy: 0).tap() }
        sleep(6)
        shot("smallest")
        XCTAssertTrue(app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Staff 5'")).firstMatch.exists)
        for _ in 0..<12 where size.buttons.element(boundBy: 1).isEnabled { size.buttons.element(boundBy: 1).tap() }
        sleep(6)
        shot("largest")
        XCTAssertTrue(app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Staff 10'")).firstMatch.exists)
        for _ in 0..<6 { size.buttons.element(boundBy: 0).tap() }
        sleep(6)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("across")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        app.switches["Write fingerings"].switches.firstMatch.tap()
        see("Tap a note.", 5)
        // The rows of the page from the top, until a note is under the finger.
        search: for y in stride(from: 0.16, through: 0.5, by: 0.01) {
            for x in [0.3, 0.4, 0.5, 0.6] {
                page.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
                if app.staticTexts["Finger"].waitForExistence(timeout: 0.4) { break search }
            }
        }
        XCTAssertTrue(app.staticTexts["Finger"].exists)
        shot("note chosen")
        app.buttons["4"].tap()
        sleep(5)
        shot("fingering")
        // The page below has a button of the same name.
        app.buttons.matching(identifier: "Print").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        sleep(8)
        shot("print dialogue")
        print("DIALOGUE \(app.debugDescription.contains("Copies")) \(app.staticTexts.allElementsBoundByIndex.map(\.label).suffix(12))")
    }

    func testAutomaticReading() {
        step("add A")
        see("Connected")
        step("upper")
        app.buttons["Sight reading"].tap()
        book()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["5.5 (grade 10)"].exists || app.buttons["Major"].exists)
        XCTAssertEqual(standing("Learning "), ["C", "Am"].map { "Learning \($0), level 1.0 to read (the book's grade 2): 0 of 4" })
        XCTAssertEqual(standing("Known: "), ["Known: 0 of 150"])
        shot("setup")
        stepper("2 in a row").buttons.element(boundBy: 0).tap()
        XCTAssertTrue(stepper("1 in a row").waitForExistence(timeout: 3))
        step("pedal")
        XCTAssertTrue(begun)
        func captions() -> [String] {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'notes a minute'")).allElementsBoundByIndex.map { $0.label.replacingOccurrences(of: "half notes", with: "quarter notes") }
        }
        // As many as fill the page, one key after the other.
        let first = captions()
        XCTAssertGreaterThanOrEqual(first.count, 2)
        XCTAssertEqual(Set(first), Set(["C", "Am"].map { "\($0) · level 1.0 to read (the book's grade 2) · 60 quarter notes a minute · new" }))
        shot("count")
        sleep(12)
        shot("first exercise")
        let alone = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'left hand alone'")).firstMatch
        // The first one that did not stand there yet follows what was played: slower, and the hand that failed by itself.
        XCTAssertTrue(alone.waitForExistence(timeout: 150))
        print("CAPTIONS \(captions())")
        XCTAssertFalse(alone.label.contains("· 60 "), alone.label)
        sleep(22)
        shot("left hand alone")
        step("pedal")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("after the session")
        stepper("1 in a row").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("2 in a row").waitForExistence(timeout: 3))
        app.swipeDown()
        app.swipeDown()
        XCTAssertEqual(standing("Learning ").map { String($0.suffix(6)) }, ["0 of 4", "0 of 4"])
        shot("after the session, top")
        step("pedal")
        XCTAssertTrue(begun)
        let pair = captions().map { $0.components(separatedBy: " · ")[0] }
        XCTAssertGreaterThanOrEqual(pair.count, 2)
        XCTAssertEqual(Set(pair.prefix(2)).count, 1)
    }
}
