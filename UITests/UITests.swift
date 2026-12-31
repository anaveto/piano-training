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

    /// Every page that opens from the first one, with its settings, upright and on its side: no button covers another one or hangs over the edge. The pictures
    /// show the rest.
    func testEveryPageUpright() throws { try everyPage(.portrait) }
    func testEveryPageAcross() throws { try everyPage(.landscapeLeft) }

    private func everyPage(_ way: UIDeviceOrientation) throws {
        step("silent")
        step("add A")
        see("Connected")
        XCUIDevice.shared.orientation = way
        sleep(2)
        var odd: [String] = [], looks = 0
        /// What can be tapped, as far as its list shows it. What scrolls under a bar is no fault.
        func look(_ page: String) throws {
            sleep(1)
            let edge = app.frame, kinds: Set<XCUIElement.ElementType> = [.button, .switch, .stepper, .textField, .searchField, .slider, .segmentedControl, .link, .menuButton, .popUpButton]
            var all: [(name: String, frame: CGRect, path: [Int], isInBar: Bool)] = []
            func walk(_ one: XCUIElementSnapshot, _ path: [Int], _ room: CGRect, _ isInBar: Bool) {
                if one.elementType == .keyboard || one.elementType == .statusBar { return }
                let scrolls = [.scrollView, .collectionView, .table].contains(one.elementType), room = scrolls ? room.intersection(one.frame) : room, frame = one.frame.intersection(room)
                if kinds.contains(one.elementType), !frame.isNull, frame.width > 8, frame.height > 8 { all.append((one.label.isEmpty ? one.identifier : one.label, frame, path, isInBar)) }
                for (number, child) in one.children.enumerated() { walk(child, path + [number], room, isInBar || one.elementType == .navigationBar || one.elementType == .toolbar) }
            }
            walk(try app.snapshot(), [], edge, false)
            looks += 1
            for (number, one) in all.enumerated() {
                if one.frame.minX < edge.minX - 1 || one.frame.maxX > edge.maxX + 1 { odd.append("\(page): \(one.name) hangs over the edge") }
                for other in all[(number + 1)...] where one.isInBar == other.isInBar && !other.path.starts(with: one.path) && !one.path.starts(with: other.path) {
                    let both = one.frame.intersection(other.frame)
                    if !both.isNull, both.width > 3, both.height > 3 { odd.append("\(page): \"\(one.name.prefix(50))\" and \"\(other.name.prefix(50))\" cover each other by \(Int(both.width)) x \(Int(both.height))") }
                }
            }
        }
        /// The page from its top to its end, at most so many screens.
        func through(_ page: String, _ most: Int) throws {
            var last = Data()
            for screen in 1...most {
                try look("\(page), screen \(screen)")
                shot("\(page) \(screen)")
                app.swipeUp(velocity: 900)
                sleep(1)
                let now = app.screenshot().pngRepresentation
                if now == last { break }
                last = now
            }
        }
        func settings(_ page: String, _ most: Int) throws {
            guard app.navigationBars.buttons["Settings"].firstMatch.exists || app.buttons["Settings"].firstMatch.exists else { return }
            app.buttons["Settings"].firstMatch.tap()
            guard app.buttons["Done"].waitForExistence(timeout: 5) else { return odd.append("\(page): its settings do not open") }
            try through("\(page), settings", most)
            app.buttons["Done"].firstMatch.tap()
            sleep(1)
        }
        try through("home", 2)
        app.swipeDown(velocity: 2000)
        try settings("home", 6)
        for title in ["Sight reading", "Lead sheets", "Notes and chords by ear", "Playing by ear", "Chord notation", "Progressions", "Keys, intervals, analysis", "Scales and exercises", "Rhythm", "Improvisation", "Learn a piece", "Repertoire"] {
            let button = app.buttons[title].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), title)
            button.tap()
            // The page before it has gone, else both are looked at.
            XCTAssertTrue(app.buttons["Automatic practice"].firstMatch.waitForNonExistence(timeout: 20), "\(title) opens")
            sleep(1)
            try through(title, 4)
            try settings(title, 8)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 10), "back from \(title)")
        }
        odd.forEach { print("ODD \($0)") }
        print("LOOKED at \(looks) screens")
        XCTAssertTrue(odd.isEmpty, "\(odd.count): \(odd.prefix(12).joined(separator: "; "))")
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

    /// Whether a text stands further down on a long page, whose rows are there only near what it shows; the page goes back as far
    /// as it came, and no further: at its top a swipe down would close it.
    func below(_ text: String) -> Bool {
        sleep(1)
        var swipes = 0
        while swipes < 10, !app.staticTexts[text].exists { app.swipeUp(velocity: 400); swipes += 1 }
        defer { for _ in 0..<swipes { app.swipeDown(velocity: 400) }; sleep(1) }
        return app.staticTexts[text].exists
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

    /// Scrolls to what stands further down: a list draws only what is near the page.
    func scroll(to element: XCUIElement, line: UInt = #line) {
        for _ in 0..<8 where !(element.waitForExistence(timeout: 1) && element.isHittable) { app.swipeUp(velocity: 500) }
        XCTAssertTrue(element.exists, "not reached: \(element)", line: line)
    }

    /// The page drawn down with a finger that begins in the list: a swipe over the whole app begins at its upper edge, where iPadOS 27 takes the window along.
    func pullDown() { func at(_ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y)) }; at(0.45).press(forDuration: 0.01, thenDragTo: at(0.9), withVelocity: 800, thenHoldForDuration: 0) }

    /// Back to where the page of the repertoire begins.
    func backUp(line: UInt = #line) {
        let first = title("Next pieces")
        for _ in 0..<8 where !(first.exists && first.isHittable) { pullDown() }
        XCTAssertTrue(first.waitForExistence(timeout: 5), line: line)
    }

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

    /// The value of a setting with a stepper: it is read with the name of the setting.
    func stands(_ value: String, line: UInt = #line) { XCTAssertTrue(stepper(value).waitForExistence(timeout: 15), "not seen: \(value)", line: line) }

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

    /// The menu bar of iPadOS 26 and later, drawn down from the upper edge: the settings of the page that is open are in it.
    func testMenuBar() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("no menu bar") }
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard"), own = app.menuBarItems["Piano Training"].firstMatch
        func at(_ y: Double) -> XCUICoordinate { board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: y)) }
        for (way, open) in [("slow", { at(1).press(forDuration: 0.1, thenDragTo: at(90), withVelocity: 150, thenHoldForDuration: 0.3) }), ("short", { at(0).press(forDuration: 0, thenDragTo: at(40), withVelocity: 300, thenHoldForDuration: 0) }),
                            ("pointer", { at(0).hover() }), ("fast", { at(2).press(forDuration: 0, thenDragTo: at(300), withVelocity: 1500, thenHoldForDuration: 0) })] as [(String, () -> Void)] where !own.exists {
            open()
            sleep(2)
            shot("menu bar \(way)")
            print("MENU \(way): app \(app.menuBarItems.count) \(app.menuItems.count), system \(board.menuBarItems.count) \(board.menuItems.count)")
        }
        // Drawn down in four ways, the simulator with 27.2 has shown none (2026-12-28).
        try XCTSkipUnless(own.exists, "the simulator shows no menu bar")
        own.tap()
        shot("menu of the app")
        app.descendants(matching: .any)["Settings of This Page…"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("settings from the menu bar")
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
        stands("0.0 s, Silence after each note")
        sleep(6)
        shot("fast")
        app.terminate()
        app.launch()
        see("Connected")
        enter(training)
        stands("0.0 s, Silence after each note")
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

    /// Writes into the search field, once it has the keyboard: on iPadOS 27 the first tap may only open it.
    func write(_ text: String) {
        let field = app.searchFields.firstMatch
        for _ in 0..<4 where field.value(forKey: "hasKeyboardFocus") as? Bool != true { field.tap(); sleep(1) }
        field.typeText(text)
    }

    func line(_ number: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Line \(number), ")).firstMatch
    }

    /// A bar on a page where bars are chosen, by its number.
    func bar(_ number: Int) -> XCUIElement { app.buttons["Bar \(number)"].firstMatch }

    /// Bars as a finger chooses them: a tap for one; for more it then rests on that one and is drawn to the last. Where notes can be chosen, too, a place without one is taken.
    func choose(_ first: Int, to last: Int? = nil, line: UInt = #line) {
        XCTAssertTrue(bar(first).waitForExistence(timeout: 20), "no bar \(first)", line: line)
        let page = app.scrollViews.firstMatch
        for _ in 0..<12 {
            let own = bar(first).frame, area = page.frame, isLow = own.midY > area.maxY - 25
            guard isLow || own.midY < area.minY + 25 else { break }
            let from = page.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: isLow ? 0.75 : 0.25))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: (isLow ? -0.45 : 0.45) * area.height)))
            usleep(600_000)
        }
        var free = CGVector(dx: 0.5, dy: 0.5)
        for place in [free, CGVector(dx: 0.96, dy: 0.5), CGVector(dx: 0.75, dy: 0.5), CGVector(dx: 0.96, dy: 0.97), CGVector(dx: 0.5, dy: 0.02)] where !bar(first).isSelected {
            free = place
            bar(first).coordinate(withNormalizedOffset: place).tap()
            sleep(1)
        }
        XCTAssertTrue(bar(first).isSelected, "bar \(first) is chosen", line: line)
        guard let last else { return }
        bar(first).coordinate(withNormalizedOffset: free).press(forDuration: 0.6, thenDragTo: bar(last).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        sleep(1)
        XCTAssertTrue(bar(last).isSelected, "bars \(first) to \(last) are chosen", line: line)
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
        XCTAssertTrue(stepper("60 quarter notes a minute").exists)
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
        // The keys of this session: the second line was not played. They stand below the choice of keys.
        app.swipeDown()
        for _ in 0..<6 where !app.staticTexts["Most errors"].exists { app.swipeUp(velocity: 400) }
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
        stands("100 ms early or late")
        stands("held up to 125%")
        for name in ["Timing", "Note length", "Rests", "Wrong keys"] { XCTAssertEqual(app.switches[name].value as? String, "1", name) }
        stepper("held up to 125%").buttons.element(boundBy: 1).tap()
        stands("held up to 130%")
        flip("Timing")
        flip("Wrong keys")
        XCTAssertFalse(stepper("100 ms early or late").exists)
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
        scroll("Wrong keys")
        stands("held up to 130%")
        XCTAssertEqual(["Timing", "Note length", "Rests", "Wrong keys"].map { app.switches[$0].value as? String }, ["0", "1", "1", "0"])
        app.buttons["Settings"].tap()
        for _ in 0..<40 where !app.switches["Note colors"].isHittable { app.swipeUp(velocity: 500) }
        XCTAssertEqual(app.switches["Note colors"].value as? String, "1")
        flip("Note colors")
        app.buttons["Done"].tap()
        sleep(1)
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
        // None of them is right at first: more than one was asked where the page is read late.
        func none() -> Bool { let own = score(); return own.count == 3 && own[0] == 0 && own[1] > 0 && own[2] == 0 }
        see("Incorrect")
        XCTAssertTrue(none())
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        XCTAssertTrue(none())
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
        passages([
            ("made", "made:major:V7", "Which chord is coloured\\? The key is .* major", "V7 in .* major: .*7"),
            ("leads", "leads:major:V7/V", "Which chord comes next\\?", "V7/V leads to V in .* major: .*"),
            ("home", "home:minor", "Which key is this in\\? Play its tonic", ".* minor"),
            ("ending", "ending:half", "How does it end where the notes are coloured\\?", "Half cadence in .*"),
            ("foreign", "foreign:suspension", "The coloured note is not in its chord. What does it do\\?", "Suspension"),
            ("moved", "moved:major:V", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of V")])
    }

    /// Theory on tunes with chord symbols, on whole tunes, and on what the hand has to do.
    func testTheorySongs() {
        passages([
            ("chart", "chart:major:V7", "(Which chord is coloured\\?|In which bar is V7\\?) The key is .* major", "V7 in .* major: .*7"),
            ("suits", "suits:major:V7/ii", ".* is V7/ii in .* major. Play a scale that goes with it, from .* to .*", "Over .*: .*"),
            ("onward", "onward:major:2", "The tune stops after the coloured chord. Go on with .* in .* major", ".* – .*"),
            ("returns", "returns:first", "The coloured part is the first one. In which line does it come back\\?", "The first part comes back in line ."),
            ("built", "built:AABA", "How is this tune built\\?.*", "A A B A"),
            ("repeats", "repeats:back", "The coloured bar is played for the .* time. Play the note with which the next bar begins", "Back to where the repeat begins: .*"),
            ("goes", "goes:major:leading", "The coloured note wants to go on. Play the note that it leads to", ".*, the leading note of .*, goes up to .*"),
            ("ornament", "ornament:rolled", "Play the coloured chord as its sign asks, one note after the other", "Rolled chord: .*"),
            ("sign", "sign:8va", "Play the coloured note in the octave in which it sounds", "8va: an octave higher than it stands"),
            ("word", "word:rit.", "What does “.*” ask for\\?", ".*: gradually slower")])
    }

    /// Theory on several bars and on whole pieces.
    func testTheoryPieces() {
        passages([
            ("chain", "chain:fifths", "How do the roots of the coloured chords move\\?", ".* – .*: down by fifths"),
            ("carry", "carry:fifths", "The roots of the coloured chords move down by fifths, in the key of the signature. Play the root of the next chord", ".* – .*"),
            ("carry", "carry:down1", "The coloured bars come again a step lower. Go on: play the next (three|four) notes at the top", "[A-G].*"),
            ("moved", "moved:major:♭VI", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of ♭VI"),
            ("modal", "modal:dorian", "Which scale does the passage keep to\\? Its tonic is .*", ".* dorian"),
            ("swap", "swap:tritone", "What does the coloured chord do here\\?", ".* before .*: in place of the dominant, a tritone away"),
            ("long", "long:sonata:recapitulation", "The first line is how the movement begins. What begins below it, from later on\\?", "The first theme again, in its own key, from bar .*"),
            ("long", "long:varied:minor", "The first line is the theme, and below it a variation begins. What has changed most\\?", "It is in minor, from bar .*"),
            ("modern", "modern:wholetone", "What are the coloured notes made of\\?", "The whole-tone scale"),
            ("subject", "subject:fifth-up", "With the coloured note a second voice brings the tune of the first one. Where does it begin\\?", "A fifth higher")])
    }

    private func passages(_ rows: [(kind: String, item: String, title: String, answer: String)]) {
        for (kind, item, title, answer) in rows {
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
            // The passage can be read: it goes over most of the page, on its side and upright.
            func width() -> Double { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Line 1, bars 1 to'")).firstMatch.frame.width }
            XCTAssertGreaterThan(width(), 600, item)
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(2)
            shot("\(item) on its side")
            XCTAssertGreaterThan(width(), 600, item)
            XCUIDevice.shared.orientation = .portrait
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
        // The pedal stops it, and it goes on with the same bar, counted off.
        sleep(8)
        step("pedal")
        see(sign)
        shot("paused")
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 4"].waitForExistence(timeout: 3))
        shot("goes on")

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
    /// The app plays the other part and says how far the two were apart: by hand each kind of step, with a stand-in keyboard that plays the user's part when it is due.
    func testWithOthers() {
        func begin(_ step: String, _ stage: Int, _ steps: [String] = ["exact"], _ more: String = "") {
            app.terminate()
            let settings = "{\"autoOthers\":false,\"gap\":16,\"others\":{\"step\":\"\(step)\",\"stage\":\(stage),\"level\":2,\"share\":100,\"tries\":1\(more)}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A"] + steps { self.step(name) }
            see("Connected")
            for _ in 0..<3 where !app.buttons["Playing with others"].isHittable { app.swipeUp() }
            app.buttons["Playing with others"].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            if step == "strict" { shot("choose") }
            if step == "strict", more.contains("pieces") {
                for _ in 0..<4 where !app.staticTexts["Pieces"].isHittable { app.swipeUp() }
                shot("choose by hand")
                app.staticTexts["Pieces"].tap()
                XCTAssertTrue(app.buttons["Clear the choice: all come"].waitForExistence(timeout: 10))
                shot("choose pieces")
                app.navigationBars.buttons.firstMatch.tap()
            }
            app.buttons["Start"].tap()
            see(sign)
            self.step("pedal")
        }
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", text)).firstMatch.waitForExistence(timeout: 90), text, line: line)
        }
        let near = "[0-9]{1,2} thousandths of a second apart.*"
        begin("strict", 1)
        sleep(6)
        shot("in strict time")
        said(near + "(9[0-9]|100)% of your notes in time.*")
        shot("in strict time, said")
        XCTAssertTrue(app.staticTexts["Well together"].exists)

        begin("goesOn", 2)
        sleep(5)
        shot("covered bars")
        said(near + "back in after ([0-9]) of \\1 covered bars?")

        begin("entries", 2)
        sleep(4)
        shot("an entry")
        said(near)

        begin("changes", 2)
        sleep(5)
        shot("written changes")
        said(near)

        begin("free", 2)
        sleep(5)
        shot("a free singer")
        said(near)

        begin("leads", 2)
        sleep(6)
        shot("the user leads")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("the user leads, on its side")
        XCUIDevice.shared.orientation = .portrait
        // The keyboard keeps one tempo, where the page asks for another one.
        said(".*you hardly slowed down where the page asks for it.*")

        begin("turns", 1)
        sleep(5)
        shot("in turns")
        said(near)

        begin("band", 2)
        sleep(6)
        shot("with a band")
        said(near)

        // By hand: one song, in A flat, four bars of it, and then the tune of it for the player. In the pause it comes once more, and the next one at once.
        begin("strict", 1, ["exact"], ",\"pieces\":[\"lieder_6583477\"],\"keys\":[-4],\"bars\":4")
        said(".*Just for Today, bars ([0-9]+) to .*")
        sleep(4)
        shot("a chosen song in a chosen key")
        said(near)
        app.buttons["Once more"].tap()
        said(".*Just for Today, bars ([0-9]+) to .*")
        app.buttons["Next"].tap()
        said(".*Just for Today, bars ([0-9]+) to .*")
        begin("strict", 1, ["exact"], ",\"pieces\":[\"lieder_6583477\"],\"part\":\"tune\"")
        said(".*Just for Today .the tune.*")
        sleep(4)
        shot("the tune for the player")
        said(near)
        begin("band", 1, ["exact"], ",\"style\":\"Waltz\"")
        sleep(6)
        shot("a waltz with the band")
        said(near)

        begin("trouble", 1)
        said("The .* (came in a bar late|left out a bar|went back [0-9] bars)")
        shot("things go wrong")
        said(near + "found each other again 1 of 1 time.*")

        // Nobody plays: the other part goes on to its end all the same.
        begin("strict", 1, ["silent"])
        said("Nothing was played")
        shot("nothing played")
    }

    /// From copying to one's own, by itself: an idea is heard and played back; then one thing of it is changed, then one like it is played. Neither the staff nor
    /// the keys show it while it counts. By hand each of the steps; a plain copy where something is to change.
    func testImitation() {
        func begin(_ goal: String, _ steps: [String], automatic: Bool, _ way: String = "tones", _ more: String = "") {
            app.terminate()
            let settings = "{\"autoSolo\":\(automatic),\"gap\":8,\"gapSame\":8,\"solo\":{\"progressions\":[\"I-V-vi-IV\"],\"ways\":[\"\(way)\"],\"goal\":\"\(goal)\",\"chosen\":true,\"tempo\":140,\"first\":140\(more)}}"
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

        // In the automatic mode without listening first: the line stands there until it was played once.
        begin("copy", ["exact"], automatic: true, "tones", ",\"listens\":false")
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        see("Play it together with the app", 20)
        sleep(1)
        XCTAssertTrue(isWritten())
        XCTAssertFalse(app.staticTexts["Listen"].exists)
        shot("read, not heard")
        see("Now alone", 20)
        sleep(1)
        XCTAssertFalse(isWritten())
        // And one's own ideas from the beginning on.
        begin("copy", ["exact"], automatic: true)
        let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What you do with an idea'")).firstMatch
        for _ in 0..<20 where !choice.isHittable { app.swipeUp(velocity: 500) }
        shot("as it goes")
        XCTAssertTrue(any("As it goes").exists)
        choice.tap()
        app.buttons["Play your own"].tap()
        app.buttons["Start"].tap()
        see(sign)
        step("pedal")
        see("Your own line now: keep going", 40)
        shot("one's own from the beginning on")
    }

    /// Over whole songs, upright and on its side: a tune whose second half is changed, once as it is asked and once as a plain copy, a tune that is
    /// changed as a whole, and a chorus. The tune does not stand there while it is played, nor the notes that fit, where it counts.
    func testImprovisationSongs() {
        func begin(_ way: String, _ song: String, _ steps: [String], automatic: Bool = false, tempo: Int = 180) {
            app.terminate()
            let settings = "{\"autoSolo\":\(automatic),\"gap\":16,\"gapSame\":16,\"solo\":{\"progressions\":[],\"ways\":[\"\(way)\"],\"songs\":[\"\(song)\"],\"chosen\":true,\"tempo\":\(tempo),\"first\":\(tempo)}}"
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
        // And in another key: I Wish I Was in Dixie's Land alone, with three flats.
        begin("chorus", "ewld-4400", ["exact"], tempo: 200)
        let flats = app.buttons["3 flats"]
        for _ in 0..<12 where !flats.isHittable { app.swipeUp(velocity: 500) }
        flats.tap()
        XCTAssertTrue(flats.isSelected)
        shot("a key for the songs")
        app.buttons["Start"].tap()
        see(sign)
        XCTAssertTrue(any("E♭ major").waitForExistence(timeout: 5))
        shot("a song in E flat")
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
        // The next key need not wait for the first one.
        let oneKey = app.switches["One key first"], inner = oneKey.switches.firstMatch
        for _ in 0..<6 where !oneKey.isHittable { app.swipeUp(velocity: 500) }
        XCTAssertEqual(oneKey.value as? String, "1")
        (inner.exists ? inner : oneKey).tap()
        XCTAssertEqual(oneKey.value as? String, "0")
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

        // The kinds of mistakes and the keys are chosen; the answer comes before the end; and a question is left, which counts as a miss.
        begin(hand("heart"), ["silent"])
        see("Is it as it is written?")
        app.buttons["Choose"].tap()
        XCTAssertTrue(app.navigationBars["What to find"].waitForExistence(timeout: 5))
        app.buttons["Loud note"].tap()
        shot("choices")
        scroll(to: app.buttons["None"])
        app.buttons["None"].tap()
        app.buttons["D"].tap()
        shot("choices, keys")
        app.buttons["Done"].tap()
        see("Without the page, Loud note")
        see("As it is written")
        app.buttons["Incorrect"].tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 3))
        shot("before the end")
        app.buttons["I don’t know"].tap()
        answered(3)
        shot("left")
        XCTAssertEqual(Array(score().prefix(2)), [0, 1])

        // A piece that was played yesterday, with a note left out: it comes where pieces and two days are chosen.
        app.terminate()
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        for name in ["leave", "add A", "exact"] { step(name) }
        see("Connected")
        app.buttons["Learn a piece"].tap()
        app.buttons["Write by hand"].tap()
        see("Bar 1, press the next notes")
        step("keys 60 62 64 65 67 65 64 62 60 64 67 72 71 67 65 62")
        see("Bar 5, press the next notes")
        app.buttons["Done"].tap()
        for _ in 0..<6 where !app.staticTexts["C · 4 bars"].isHittable { app.swipeUp(velocity: 400) }
        app.staticTexts["C · 4 bars"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 60))
        app.terminate()
        outside("yesterday")
        begin("\"autoFinding\":false,\"finding\":{\"chosen\":[\"own\"],\"tempo\":120,\"sources\":[\"pieces\"],\"days\":2}", ["perfect", "loud"])
        see("You played this yourself. What went wrong?")
        shot("own piece")
        see("Bar 2: F was missing", 30)
        shot("own piece, found")
        XCTAssertEqual(score().last, 100)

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
        scroll(to: stepper("Mistakes at most"))
        shot("settings, own playing")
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

    /// The pieces of composers whom no list knows have a tick of their own, and the widest chord for one hand is chosen.
    func testReach() {
        app.buttons["Sight reading"].tap()
        manual()
        reading {
            let others = app.buttons["Other pieces"].firstMatch, tenth = app.buttons["Tenth"].firstMatch
            for _ in 0..<12 where !others.isHittable { app.swipeUp(velocity: 400) }
            XCTAssertEqual(others.value as? String, "off")
            others.tap()
            XCTAssertEqual(others.value as? String, "on")
            for _ in 0..<12 where !tenth.isHittable { app.swipeUp(velocity: 400) }
            XCTAssertTrue(app.buttons["Ninth"].firstMatch.isSelected)
            tenth.tap()
            XCTAssertTrue(tenth.isSelected)
            shot("reach")
        }
        XCTAssertTrue(app.buttons["What to read, Everything, other pieces, too"].exists)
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
            app.buttons.matching(NSPredicate(format: "label == 'Ragtime' AND value == 'collapsed'")).firstMatch.tap()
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

    /// Extracts that change their metre: chosen by hand, played as written, and one after the other without a gap.
    func testReadingChangingMetre() {
        for gap in [1, 0] {
            app.terminate()
            let settings = "{\"autoKeys\":false,\"levelHigh\":100,\"gap\":\(gap),\"gapSame\":\(gap),\"tempo\":60,\"reading\":{\"metres\":[\"changing metre\"]}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["add A", "exact"] { step(name) }
            see("Connected")
            app.buttons["Sight reading"].tap()
            let row = app.buttons["What to read, Everything with changing metre"]
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            if gap == 1 {
                row.tap()
                let chip = app.buttons["changing metre"]
                for _ in 0..<20 where !chip.isHittable { app.swipeUp(velocity: 800) }
                XCTAssertTrue(chip.isHittable)
                shot("metres")
                app.navigationBars.buttons.firstMatch.tap()
                XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["Start"].isEnabled, "nothing to play")
            }
            step("pedal")
            XCTAssertTrue(line(1).waitForExistence(timeout: 15))
            shot("count, gap \(gap)")
            hold(200) { !line(1).exists || colours(1)[0] < 8 }
            sleep(gap == 0 ? 40 : 2)
            shot("played, gap \(gap)")
            XCTAssertGreaterThan(accuracy(), 90, "gap \(gap)")
        }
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
        app.buttons["Done"].tap()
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
        app.buttons["Done"].tap()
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
        let others = ["solo", "others", "mistakes", "notes", "byEar", "shift", "chords", "theory", "harmony", "leads", "transposing", "spare", "rhythm", "fingers", "technique", "passages", "performing"].map { "\"\($0)\"" }.joined(separator: ",")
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
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Your level to read'")).firstMatch.waitForExistence(timeout: 5))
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

        // With the steps of loudness, else these count as settings of an old version, in which loudness counted always.
        begin(#"{"levels":[22,32,44,56,68,82,96,110],"options":{"hands":0,"accompanied":true,"dynamics":"Off"}}"#, ["upper"])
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
        for _ in 0..<26 where !isSeen() { app.swipeUp(velocity: 400) }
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

    /// One text on the page with this in it.
    @discardableResult private func text(_ part: String, _ seconds: Double = 20, line: UInt = #line) -> String {
        let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: seconds), part, line: line)
        return found.exists ? found.label : ""
    }

    /// Fingering from a fresh start: the tile, a passage, its fingers on five keys and one of them corrected, another way, both at speed, and the better one kept.
    /// The next day the passage comes back without numbers, and gets faster.
    func testFingering() {
        step("add A")
        see("Connected")
        shot("home")
        app.buttons["Fingering"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("before")
        // The one look: the simulator has no camera, and nothing was seen before.
        let look = app.buttons["Look once"]
        for _ in 0..<4 where !look.exists || !look.isHittable { app.swipeUp() }
        text("By calculation the camera")
        shot("before, the camera")
        look.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        print("CAMERA \(text("camera on its front", 10))")
        text("The pictures stay on the iPad")
        shot("camera")
        app.buttons["Done"].tap()
        text("By calculation the camera")
        app.buttons["Start"].tap()
        see(sign, 5)
        step("pedal")
        text("Nothing counts yet.")
        XCTAssertTrue(app.descendants(matching: .any)["Passage"].firstMatch.waitForExistence(timeout: 10), "no music")
        sleep(1)
        shot("find")
        app.buttons["Tell my fingers"].tap()
        let done = app.buttons["That’s it"], page = app.descendants(matching: .any)["Passage"].firstMatch
        // Not this one: another passage comes, and its fingers are told.
        text("which fingers were they?")
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let typed = Date.now + 60
        while !done.isEnabled, .now < typed { usleep(300_000) }
        shot("tell, or another passage")
        app.buttons["Another passage"].tap()
        text("Nothing counts yet.")
        XCTAssertFalse(done.exists, "it was not left")
        app.buttons["Tell my fingers"].tap()
        for number in 0..<2 where number == 0 || done.exists {
            text("which fingers were they?")
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            let end = Date.now + 60
            while !done.isEnabled, .now < end { usleep(300_000) }
            XCTAssertTrue(done.isEnabled, "the fingers were not taken")
            if number == 0 {
                shot("told")
                // A tap on a note takes its finger back; the next key, or one of the buttons, says another one.
                for place in stride(from: 0.3, to: 0.9, by: 0.03) where done.isEnabled { page.coordinate(withNormalizedOffset: CGVector(dx: place, dy: 0.5)).tap(); usleep(400_000) }
                XCTAssertFalse(done.isEnabled, "no note was hit")
                shot("one corrected")
                app.buttons["Finger 3 on E"].tap()
                XCTAssertTrue(done.isEnabled, "the finger was not taken")
            }
            done.tap()
            sleep(1)
        }
        let both = app.buttons["Play both ways"]
        XCTAssertTrue(both.waitForExistence(timeout: 10), "no other way")
        print("ANSWER \(text("Another way"))")
        shot("answer")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("answer, on its side")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        both.tap()
        text("Now your fingers")
        shot("yours")
        text("Now the other way", 60)
        sleep(4)
        shot("the other way")
        let kept = text("The other way is kept", 300)
        print("KEPT \(kept)")
        XCTAssertTrue(kept.contains("It comes back tomorrow, without numbers."), kept)
        shot("kept")
        app.buttons["Next passage"].tap()
        XCTAssertTrue(app.buttons["Tell my fingers"].waitForExistence(timeout: 10), "no other passage")
        app.terminate()
        outside("tomorrow")
        app.launch()
        for name in ["leave", "add A", "exact"] { step(name) }
        see("Connected")
        app.buttons["Fingering"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("the next day, before")
        app.buttons["Start"].tap()
        see(sign, 5)
        step("pedal")
        text("from memory")
        XCTAssertTrue(app.buttons["Show my fingers"].exists)
        sleep(3)
        shot("the next day")
        print("REPORT \(text("lean at", 60))")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        shot("the next day, on its side")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        // By hand: one of the list, for the right hand, in F, at a tempo that was set; and one whose fingers were found.
        app.navigationBars.buttons.firstMatch.tap()
        let list = app.buttons["List of passages"]
        for _ in 0..<6 where !list.exists || !list.isHittable { app.swipeUp(velocity: 400) }
        list.tap()
        XCTAssertTrue(app.buttons["None"].waitForExistence(timeout: 5), "no list")
        app.segmentedControls.buttons["Right"].firstMatch.tap()
        stepper("Tempo").buttons.element(boundBy: 1).tap()
        text("20 quarter notes a minute")
        app.buttons["None"].tap()
        app.buttons["F"].firstMatch.tap()
        shot("list")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ' to read'")).firstMatch
        for _ in 0..<6 where !row.exists || !row.isHittable { app.swipeUp(velocity: 400) }
        print("LIST \(row.label)")
        shot("list, its passages")
        row.tap()
        see(sign, 5)
        step("pedal")
        text("Nothing counts yet.")
        text("right hand")
        sleep(1)
        shot("one of the list")
        app.navigationBars.buttons.firstMatch.tap()
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Passages'")).firstMatch
        for _ in 0..<8 where !menu.exists || !menu.isHittable { app.swipeDown(velocity: 800) }
        menu.tap()
        app.buttons["All whose fingers you found"].tap()
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS 'quarter notes a minute' AND label CONTAINS 'hand'")).firstMatch
        for _ in 0..<6 where !found.exists || !found.isHittable { app.swipeUp(velocity: 400) }
        print("FOUND \(found.label)")
        shot("list, those that were found")
        found.tap()
        see(sign, 5)
        step("pedal")
        text("from memory")
        XCTAssertTrue(app.buttons["Other fingers"].exists && app.buttons["Another passage"].exists)
        shot("one that was found, by a tap")
    }

    /// "Where does it stop?" on the page of an exercise: the groups, the place, what to change there, both ways, and back to the exercises. The second group always goes wrong, and the old way.
    func testWhereItStops() { whereItStops("Scales and exercises", "Each group by itself", other: ("each group goes to the next beat", "The groups do not begin on the beat")) }
    /// The same at a progression, whose groups are the changes from one chord to the next.
    func testWhereAProgressionStops() { whereItStops("Progressions", "Each change of chords by itself") }
    /// Leaps are others each time: one distance stops them.
    func testWhereLeapsStop() { whereItStops("Scales and exercises", "Each leap by itself", ",\"technique\":{\"chosen\":true,\"materials\":[\"major\"],\"forms\":[\"Leaps, without a look at the keys\"],\"leaps\":[\"1-1\"],\"reaches\":[12]}") }

    /// `other`: a change that is chosen by hand, and what the page says of it.
    private func whereItStops(_ training: String, _ each: String, _ more: String = "", other: (name: String, says: String)? = nil) {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"gap\":4,\"gapSame\":4\(more)}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A"] { step(name) }
        see("Connected")
        app.buttons[training].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        see(sign, 5)
        step("pedal")
        let ask = app.buttons["Where does it stop?"]
        XCTAssertTrue(ask.waitForExistence(timeout: 30), "it cannot be asked")
        sleep(3)
        shot("exercise")
        ask.tap()
        text(each)
        text("Group 1 of")
        shot("group")
        text("alone.", 120)
        shot("one hand")
        let change = app.buttons["What to change"]
        XCTAssertTrue(change.waitForExistence(timeout: 120), "no place")
        print("PLACE \(text("It stops"))")
        shot("place")
        change.tap()
        text("If it hurts, stop and rest.")
        shot("change")
        usleep(700_000)
        shot("change, a moment later")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("change, on its side")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        if let other {
            app.buttons["Something else"].tap()
            let choice = app.buttons[other.name]
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "it is not in the menu")
            shot("something else")
            choice.tap()
            text(other.says)
            shot("another change")
        }
        app.buttons["Play both ways"].tap()
        text("Now your way")
        text("Now the new way", 60)
        shot("the new way")
        print("KEPT \(text("The new way stays", 600))")
        shot("kept")
        app.buttons["Go on"].tap()
        XCTAssertTrue(ask.waitForExistence(timeout: 30), "the exercises do not come back")
        sleep(3)
        shot("exercises again")
    }

    /// Fingering for both hands: a tap on a note gives it to the other hand, another tap takes it back, and the fingers are asked for as the notes lie then.
    func testFingeringHands() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"autoFingers\":false,\"fingering\":{\"stages\":[\"both\"]}}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A"] { step(name) }
        see("Connected")
        app.buttons["Fingering"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        see(sign, 5)
        step("pedal")
        text("A tap on a note gives it to the other hand.")
        let page = app.descendants(matching: .any)["Passage"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10), "no music")
        sleep(1)
        shot("both hands")
        func moved() -> Bool { (page.value as? String ?? "").contains("in the other hand") }
        var hit = 0.0
        for place in stride(from: 0.2, to: 0.95, by: 0.03) where !moved() { hit = place; page.coordinate(withNormalizedOffset: CGVector(dx: place, dy: 0.3)).tap(); usleep(400_000) }
        XCTAssertTrue(moved(), "no note went to the other hand")
        print("MOVED \(page.value as? String ?? "")")
        shot("one in the other hand")
        page.coordinate(withNormalizedOffset: CGVector(dx: hit, dy: 0.3)).tap()
        sleep(1)
        XCTAssertFalse(moved(), "it was not taken back")
        page.coordinate(withNormalizedOffset: CGVector(dx: hit, dy: 0.3)).tap()
        sleep(1)
        XCTAssertTrue(moved())
        app.buttons["Tell my fingers"].tap()
        let done = app.buttons["That’s it"]
        for number in 0..<2 {
            text("which fingers were they?")
            let end = Date.now + 60
            while !done.isEnabled, .now < end { usleep(300_000) }
            XCTAssertTrue(done.isEnabled, "the fingers were not taken")
            shot("told \(number)")
            done.tap()
            sleep(1)
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label IN {'Play both ways', 'Play it at speed'}")).firstMatch.waitForExistence(timeout: 10), "no answer")
        shot("answer")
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
            ("held octaves", "major", "Octaves with held notes inside", #""figure":2"#, "C major in octaves with held notes inside", ["100% right"]),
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
        write("arabesque")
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

    /// Real pieces chosen on the page: for the left hand while the app plays the right one, for both hands, and three against two for the right hand. The stand-in keyboard plays them exactly.
    func testRhythmPiecesByHand() {
        for (name, kind, hands, title, says) in [("left", "\"skills\":[\"eighths\"]", "Left", "Eighths, in real pieces", "left hand"), ("both", "\"skills\":[\"triplets\"]", "Both", "Triplets, in real pieces", nil),
                                                 ("against", "\"kind\":\"Polyrhythm\",\"ratio\":{\"right\":3,\"left\":2,\"beats\":1}", "Right", "3 against 2, in real pieces", "right hand")] {
            app.terminate()
            let settings = "{\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"autoRhythm\":false,\"rhythm\":{\"tempo\":50,\"hands\":\"Both\",\"pair\":\"Both\",\(kind)}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "exact", "add A"] { step(name) }
            see("Connected")
            app.buttons["Rhythm"].tap()
            XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
            let real = app.segmentedControls.buttons["In real pieces"]
            for _ in 0..<20 where !real.isHittable { app.swipeUp(velocity: 400) }
            real.tap()
            if name == "against" { app.segmentedControls.buttons[hands].firstMatch.tap() } else {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hands'")).firstMatch.tap()
                XCTAssertFalse(app.buttons["Right, beat in the left"].exists, "the beat is no hand of a real piece")
                app.buttons[hands].firstMatch.tap()
            }
            stands("How hard")
            shot("\(name) chosen")
            step("pedal")
            sleep(6)
            shot(name)
            if let says { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", says)).firstMatch.exists, says) }
            let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '% right'", title + ":")).firstMatch
            XCTAssertTrue(report.waitForExistence(timeout: 90), title)
            XCTAssertTrue(report.label.contains("100% right"), report.label)
            shot("\(name) played")
        }
    }

    /// How far a ritardando and an accelerando go: set behind the gear, written above the staves of a real piece, and put back to what is usual.
    func testRitardando() {
        app.terminate()
        let settings = "{\"gap\":4,\"gapSame\":4,\"waitForPedal\":true,\"autoRhythm\":false,\"rhythm\":{\"on\":\"In real pieces\",\"skills\":[\"slower\"]}}"
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "exact", "add A"] { step(name) }
        see("Connected")
        app.buttons["Rhythm"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        let all = [("A ritardando within a bar", 70, 4, 0), ("A ritardando over two bars or more", 60, 2, 0), ("An accelerando within a bar", 140, 1, 1), ("An accelerando over two bars or more", 160, 1, 1)]
        func each(_ body: (String, Int, Int, Int) -> Void) { for (name, usual, times, button) in all { body(name, usual, times, button) } }
        func row(_ value: Int, _ name: String) -> XCUIElement {
            let own = stepper("to \(value)% of the tempo, \(name)")
            for _ in 0..<16 where !own.isHittable { app.swipeUp(velocity: 500) }
            XCTAssertTrue(own.exists, "\(name): \(value)")
            return own
        }
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        each { name, usual, times, button in
            let own = row(usual, name)
            for _ in 0..<times { own.buttons.element(boundBy: button).tap() }
            _ = row(usual + (button == 0 ? -5 : 5) * times, name)
        }
        shot("settings")
        app.buttons["Done"].tap()
        step("pedal")
        sleep(6)
        shot("a ritardando to half the tempo")
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Ritardando' AND label CONTAINS '% right'")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 120))
        XCTAssertTrue(report.label.contains("100% right"), report.label)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        reset("Default values")
        app.buttons["Done"].tap()
        app.buttons["Settings"].tap()
        each { name, usual, _, _ in _ = row(usual, name) }
        app.buttons["Done"].tap()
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

    /// Transposition: the page says in which key to play, the keys of that one are right, a key as it is written is not; by hand only the music and the distance that are chosen.
    func testTransposition() {
        step("exact")
        step("add A")
        see("Connected")
        func text(_ format: String, _ words: String, line: UInt = #line) -> String {
            let found = app.staticTexts.matching(NSPredicate(format: "label \(format) %@", words)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 90), words, line: line)
            return found.exists ? found.label : ""
        }
        func reach(_ element: XCUIElement) { for _ in 0..<28 where !element.isHittable { app.swipeUp(velocity: 500) } }
        app.buttons["Transposing at sight"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        shot("page")
        step("pedal")
        // The first tune was never played: it comes as it is written, and after it in the other key.
        _ = text("CONTAINS", ": first as it is written")
        let target = text("BEGINSWITH", "Play it in ")
        shot("automatic")
        print("TARGET \(target)")
        XCTAssertTrue(target.hasSuffix(" up") || target.hasSuffix(" down"), target)
        print("REPORT \(text("CONTAINS", "100% right · in "))")
        shot("automatic, one judged")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        manual()
        // One line, a whole step down, and nothing else.
        for name in ["Five fingers", "A tune with the main chords", "A line in each hand", "A tune over chords", "A lead sheet", "A hymn", "A song’s accompaniment", "A part for a wind instrument", "Music of all kinds"] {
            let own = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            reach(own); own.switches.firstMatch.tap()
        }
        shot("music")
        for name in ["Half step", "Minor third", "Major third", "Fourth", "Tritone", "Fifth", "Minor sixth", "Major sixth"] { let own = app.buttons[name]; reach(own); own.tap() }
        let down = app.buttons["Down"]; reach(down); down.tap()
        shot("distances")
        step("pedal")
        for _ in 0..<2 {
            let own = text("BEGINSWITH", "Play it in ")
            XCTAssertTrue(own.hasSuffix("a whole step down"), own)
            _ = text("CONTAINS", " to read in ")
            sleep(9)
        }
        shot("by hand")
        print("REPORT \(text("CONTAINS", "100% right · in "))")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        // What it is, and its settings.
        app.buttons["What it is"].tap()
        _ = text("BEGINSWITH", "By interval and finger")
        shot("about")

        // How hard the music is: only between the levels that are set, in the key that is played.
        func begin(_ settings: String) {
            app.terminate()
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "exact"] { step(name) }
            see("Connected")
        }
        let own = "\"autoTransposing\":false,\"transposing\":{\"far\":[2],\"way\":\"Up\",\"tempo\":100,\"music\":"
        begin("{\(own)[\"hymns\"],\"levelLow\":50,\"levelHigh\":60}}")
        app.buttons["Transposing at sight"].tap()
        see("Level to read")
        shot("levels")
        app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'to '")).firstMatch.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["to 7.0"].waitForExistence(timeout: 5) || app.steppers["to 7.0"].exists)
        step("pedal")
        _ = text("MATCHES", "(?s).*level (4\\.[89]|[56]\\.[0-9]|7\\.[0-2]) to read in .*")
        shot("levels, by hand")

        // Both keys by their names, seven sharps, an octave; heard first and in free tempo.
        begin("{\(own)[\"line\"],\"signs\":6}}")
        app.buttons["Transposing at sight"].tap()
        let far = app.buttons["Octave"]; reach(far); far.tap()
        let whole = app.buttons["Whole step"]; whole.tap()
        for title in ["Keys of the page", "Keys to play in"] { reach(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", title)).firstMatch) }
        let none = app.buttons.matching(NSPredicate(format: "label == 'None'")), sharp = app.buttons.matching(NSPredicate(format: "label == 'C♯'"))
        reach(sharp.element(boundBy: 1))
        for index in 0..<2 { none.element(boundBy: index).tap(); sharp.element(boundBy: index).tap() }
        shot("keys by name")
        for name in ["Free tempo", "Listen first"] { let own = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch; reach(own); own.switches.firstMatch.tap() }
        shot("heard first, in free tempo")
        step("pedal")
        _ = text("BEGINSWITH", "Listen: ")
        XCTAssertEqual(text("BEGINSWITH", "It sounds in "), "It sounds in C♯, an octave up")
        shot("heard first")
        XCTAssertEqual(text("BEGINSWITH", "Play it in "), "Play it in C♯, an octave up")
        print("REPORT \(text("CONTAINS", "100% right · in C♯"))")
        shot("in free tempo")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        // The tempo of the automatic mode.
        begin("{\"autoTransposing\":true}")
        app.buttons["Transposing at sight"].tap()
        let tempo = app.steppers["Tempo"]; reach(tempo)
        XCTAssertTrue(app.staticTexts["as it goes"].exists)
        for _ in 0..<3 { tempo.buttons.element(boundBy: 1).tap() }
        XCTAssertTrue(app.staticTexts["30 quarter notes a minute"].waitForExistence(timeout: 5))
        shot("tempo, automatic")

        // The chords that the user finds for a tune in Theory, played in another key.
        begin("{\(own)[\"own\"]},\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"tune\"],\"chosen\":[\"tune:1\"],\"spacing\":2.5}}")
        app.buttons["Transposing at sight"].tap()
        let chords = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Your own chords under a tune'")).firstMatch
        XCTAssertTrue(chords.waitForExistence(timeout: 5))
        XCTAssertTrue(chords.label.contains("There are none yet"), chords.label)
        XCTAssertFalse(app.buttons["Start"].isEnabled)
        shot("own chords, none yet")
        app.navigationBars.buttons.firstMatch.tap()
        step("perfect")
        enter(app.buttons["Keys, intervals, analysis"])
        _ = text("BEGINSWITH", "Find chords for the tune in ")
        _ = text("MATCHES", "“.*”(: .* – .*)?")
        shot("own chords, found")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        step("exact")
        app.buttons["Transposing at sight"].tap()
        XCTAssertTrue(chords.waitForExistence(timeout: 5))
        XCTAssertFalse(chords.label.contains("There are none yet"), chords.label)
        step("pedal")
        _ = text("CONTAINS", ": with your own chords")
        XCTAssertTrue(text("BEGINSWITH", "Play it in ").hasSuffix("a whole step up"))
        shot("own chords, in another key")
        print("REPORT \(text("CONTAINS", "100% right · in "))")
        for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = way
            sleep(3)
            shot("own chords, \(way == .portrait ? "upright" : "on its side")")
        }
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
        // Swing or even: as the tune is known, and turned round by a tap, which chooses no tune.
        write("Autumn")
        let swing = app.buttons["Swing, Autumn Leaves"], even = app.buttons["Swing, Autumn In New York"]
        XCTAssertTrue(swing.waitForExistence(timeout: 5) && even.exists)
        XCTAssertTrue(swing.isSelected && !even.isSelected)
        shot("swing")
        swing.tap()
        even.tap()
        XCTAssertTrue(!swing.isSelected && even.isSelected)
        swing.tap()
        even.tap()
        XCTAssertTrue(swing.isSelected && !even.isSelected)
        app.searchFields.firstMatch.buttons.firstMatch.tap()
        write("America the")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'America the Beautiful'")).firstMatch.tap()
        shot("tunes")
        endSearch()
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
        func play(_ way: String, _ tune: String, tempo: Int, whole: Bool = false, _ caption: String) {
            begin("{\"gap\":2,\"gapSame\":2,\"waitForPedal\":true,\"autoLeads\":false,\"leads\":{\"whole\":\(whole),\"ways\":[\"\(way)\"],\"keys\":[0],\"tunes\":[\"\(tune)\"],\"tempo\":\(tempo)}}", "Lead sheets")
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
        play("shell", "ewld-1110", tempo: 180, whole: true, "Aloha Oe.*")
        said("(?s).*: 100 ?% right.*", 90)
        shot("a whole tune with shells")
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
        func leads(_ way: String, _ keys: String, _ tune: String, _ tempo: Int, _ styles: [String] = []) -> String {
            "\"autoLeads\":false,\"leads\":{\"ways\":[\(way.isEmpty ? "" : "\"\(way)\"")],\"rhythms\":[\((way.isEmpty ? ["push"] : styles).map { "\"\($0)\"" }.joined(separator: ","))],\"keys\":[\(keys)],\"tunes\":[\(tune.isEmpty ? "" : "\"\(tune)\"")],\"tempo\":\(tempo),\"listens\":false}"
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
        // The song that was chosen, in the styles that are ticked; one in 3/4 in the two that there are, one in 2/4 in the ticked ones, too.
        for (tune, title, names) in [("ewld-1110", "Aloha Oe", ["Country", "Bossa nova", "Funk"]), ("ewld-1093", "The Black Velvet Band", ["Waltz", "Ballad"]), ("ewld-900", "I Want a Girl", ["Country", "Bossa nova", "Funk"])] {
            play("Lead sheets", leads("named", "0", tune, 180, ["country", "bossa", "funk"]), title + ".*one song, three styles.*")
            sleep(6)
            shot("\(title) in chosen styles")
            said("(?s)" + names.map { "(?=.*\($0)(:| right))" }.joined() + ".*% right.*", 120)
            shot("\(title) in chosen styles, judged")
        }
        play("Lead sheets", leads("choice", "0", "ewld-1110", 180), "Aloha Oe.*whole song in your own style.*")
        sleep(4)
        shot("one's own style")
        said("(?s).*First half: no style that the app knows.*", 120)
        shot("one's own style, judged")
    }

    /// A firm progression in a real song, as Automatic practice brings it: eight bars, and later all of the tune. The page names the progression.
    func testLeadsSequence() {
        let others = Set(["solo", "notes", "byEar", "theory", "keys", "rhythm", "technique", "fingers", "passages", "performing"]).map { "\"\($0)\"" }.joined(separator: ",")
        app.terminate()
        step("firm")
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"gap\":2,\"gapSame\":2,\"practiceWithout\":[\(others)]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A", "exact"] { step(name) }
        see("Connected")
        app.buttons["Automatic practice"].tap()
        // What comes of the two others is skipped.
        let begin = app.buttons["Begin now"], card = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Lead sheets'")).firstMatch
        XCTAssertTrue(begin.waitForExistence(timeout: 10))
        for _ in 0..<8 where !card.exists {
            begin.tap()
            XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 10))
            app.buttons["Skip"].tap()
            XCTAssertTrue(begin.waitForExistence(timeout: 10))
        }
        XCTAssertTrue(card.exists)
        begin.tap()
        said("(?s).*I V vi IV in G · .*", 20)
        sleep(6)
        shot("eight bars")
        said("(?s).*: [0-9]{1,3} ?% right.*", 60)
        XCUIDevice.shared.orientation = .landscapeLeft
        let whole = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'I V vi IV in G · '"))
        for _ in 0..<30 where whole.count < 1 { sleep(2) }
        sleep(50)
        shot("further on")
        XCUIDevice.shared.orientation = .portrait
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
        // By hand: the music, the key, the hand, listened to first, without a beat; behind the gear what comes after a stop.
        func flip(_ name: String) {
            let toggle = app.switches[name], inner = toggle.switches.firstMatch
            for _ in 0..<40 where !toggle.isHittable { app.swipeUp(velocity: 400) }
            (inner.exists ? inner : toggle).tap()
        }
        begin("{\(common),\"spare\":{\"step\":\"chord\",\"levelLow\":40,\"levelHigh\":60}}", "Leaving notes out")
        reading { app.buttons["Only Romantic"].tap() }
        XCTAssertTrue(app.buttons["What to read, Romantic"].exists)
        for _ in 0..<8 where !app.buttons["None"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["None"].tap()
        XCTAssertFalse(app.buttons["Start"].isEnabled)
        app.buttons["E♭"].tap()
        XCTAssertTrue(app.buttons["Start"].isEnabled)
        shot("music and key by hand")
        for _ in 0..<16 where !app.buttons["Free tempo"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Free tempo"].tap()
        flip("Listen first")
        shot("free tempo, heard first")
        for _ in 0..<16 where !app.buttons["Right"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Right"].tap()
        shot("while reading")
        app.buttons["Settings"].tap()
        flip("Easier page after a stop")
        XCTAssertEqual(app.switches["Easier page after a stop"].value as? String, "0")
        shot("no easier page")
        app.buttons["Done"].tap()
        sleep(1)
        step("pedal")
        said("(?s).*The chord · E♭ · .*in free tempo · right hand alone · Listen", 20)
        shot("heard first")
        said("(?s).*The chord · E♭ · .*in free tempo · right hand alone · Your turn", 20)
        report("100% of what counts")
        shot("without a beat")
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

    /// A chosen progression in a tune that has it: eight bars, then all of it.
    func testHarmonyInSong() {
        begin(#"{"gap":2,"gapSame":2,"autoHarmony":false,"harmony":{"progressions":["I-V-vi-IV"]}}"#, "Progressions")
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS 'In a song'")).firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 5))
        XCTAssertTrue(song.isEnabled && song.isHittable && song.label.contains("I V vi IV in "), song.label)
        shot("page")
        song.tap()
        said("(?s).*I V vi IV in [A-G][♭♯]? · .*", 20)
        sleep(6)
        shot("eight bars")
        said("(?s).*: [0-9]{1,3} ?% right.*", 60)
        sleep(20)
        shot("all of it")
        app.navigationBars.buttons.firstMatch.tap()
        step("leave")
        XCTAssertTrue(song.waitForExistence(timeout: 5) && song.isEnabled)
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
        for _ in 0..<12 where !app.segmentedControls.buttons["Charleston"].isHittable { app.swipeUp(velocity: 400) }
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
            app.navigationBars["Home screen and daily targets"].buttons.firstMatch.tap()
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
        if head.value as? String == "expanded" { return }
        for _ in 0..<4 where !head.isHittable { app.swipeUp(velocity: 500) }
        head.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND value == 'expanded'", card + ": ")).firstMatch.waitForExistence(timeout: 5), "\(card) does not open")
    }

    /// The six cards of the home screen with what stands on them.
    private let cards = [("Reading", ["Sight reading", "Leaving notes out", "Lead sheets", "Transposing at sight"]), ("Listening", ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes"]), ("Theory", ["Chord notation", "Progressions", "Keys, intervals, analysis"]),
                         ("Technique", ["Scales and exercises", "Fingering", "Rhythm"]), ("Making music", ["Improvisation", "Playing with others"]), ("Pieces", ["Learn a piece", "Repertoire", "Great performances"])]
    /// Two of them have their line where the app has their files.
    private let lists = ["Repertoire", "Great performances"]

    /// Each training stands under the name of its category and no other, nothing lies over anything or beyond the edge.
    private func columns(_ way: String) {
        let heads = cards.reduce(into: [String: CGRect]()) { all, card in all[card.0] = app.staticTexts.matching(NSPredicate(format: "label == %@", card.0)).allElementsBoundByIndex.map(\.frame).min { $0.minY < $1.minY } }
        var all: [(String, CGRect)] = []
        for (card, names) in cards {
            for name in names where !lists.contains(name) || app.buttons[name].exists {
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
            for (first, others) in [("Sight reading", ["Leaving notes out", "Lead sheets", "Transposing at sight"]), ("Chord notation", ["Progressions", "Keys, intervals, analysis"]), ("Scales and exercises", ["Fingering", "Rhythm"]), ("Learn a piece", ["Repertoire", "Great performances"])] {
                app.buttons[first].tap()
                if first != "Learn a piece" || lists.contains(where: { app.buttons[$0].exists }) { chosen(first) }
                shot("\(first), \(way)")
                for name in others where !lists.contains(name) || app.buttons[name].exists {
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
            app.navigationBars["Home screen and daily targets"].buttons.firstMatch.tap()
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
            XCTAssertEqual(head.value as? String, "collapsed", name)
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
        XCTAssertEqual(today.value as? String, "expanded", "it stays as it was left")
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
        // Notes, intervals, chords and more in one check-up.
        XCTAssertTrue(app.staticTexts["Known"].waitForExistence(timeout: 400) || !standing("Known: ").isEmpty)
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
        app.buttons["Done"].tap()
        let own = app.staticTexts.matching(NSPredicate(format: "label MATCHES 'C · [0-9]+ bars?'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !own.isHittable { app.swipeUp(velocity: 400) }
        own.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        choose(1)
        shot("a bar chosen")
        app.buttons["Use the left hand under other chords"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'now comes in'")).firstMatch.waitForExistence(timeout: 5))
        shot("taken")
        for _ in 0..<3 where !app.buttons["Progressions"].exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
        app.buttons["Progressions"].tap()
        manual()
        let left = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Left hand in “'")).firstMatch
        for _ in 0..<30 where !left.exists { app.swipeUp(velocity: 300) }
        // All of the row above the bar with "Start".
        for _ in 0..<6 where left.frame.maxY > app.buttons["Start"].frame.minY - 10 { app.swipeUp(velocity: 200) }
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
        XCTAssertFalse(app.buttons["Done"].isEnabled)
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
        app.buttons["Keyboard"].tap()
        app.buttons["Keys change the note"].tap()
        app.buttons["Notes"].firstMatch.tap()
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.25)).tap()
        shot("chosen")
        app.buttons["Higher"].tap()
        shot("changed")
        app.buttons["Undo"].tap()
        app.buttons["Title, key, metre"].tap()
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("Little tune")
        shot("facts")
        app.navigationBars["Title, key, metre"].buttons["Done"].tap()
        app.buttons["Done"].tap()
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
        // Swing or even: as the score has it, and turned round by a tap.
        let swing = app.buttons["Swing"], word = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Swing' AND elementType != %d", XCUIElement.ElementType.button.rawValue)).firstMatch
        XCTAssertTrue(swing.isHittable && !swing.isSelected && !word.exists)
        swing.tap()
        XCTAssertTrue(word.waitForExistence(timeout: 10) && swing.isSelected)
        shot("swing")
        swing.tap()
        XCTAssertTrue(word.waitForNonExistence(timeout: 10) && !swing.isSelected)
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '100% right · '")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30))
        print("REPORT \(report.label)")
        // On iPadOS 27 the buttons of the bar change with a movement.
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 5))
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
        // The buttons of a row that opens a page stand inside it.
        let row = app.cells.containing(NSPredicate(format: "label CONTAINS 'Elise, WoO 59'")).firstMatch
        row.buttons["Play"].firstMatch.tap()
        XCTAssertTrue(row.buttons["Stop"].firstMatch.waitForExistence(timeout: 5))
        shot("heard")
        row.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(row.staticTexts["Want to play"].waitForExistence(timeout: 5))
        // One that stands in no list.
        let states = app.staticTexts.matching(identifier: "Want to play"), before = states.count
        app.cells.containing(.button, identifier: "plus.circle").firstMatch.buttons["Add"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(states.count, before + 1)
        shot("added")
        row.tap()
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
        photo("Photo")
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 20))
        shot("reading")
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 400))
        sleep(1)
        shot("found")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Likely' OR label ==[c] 'By the heading'")).firstMatch.exists)
    }

    /// One of the user's own scores: bars chosen by a finger, and practised.
    /// A short piece is learned: read freely, then a section with the metronome; what it brought stands on the page.
    func testLearning() throws {
        step("add A")
        see("Connected")
        step("perfect")
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        write("chopin op 28 no 7")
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

    /// A piece that was learned and rested for eight days: its hard spots come first, then the whole.
    func testReturn() throws {
        step("add A")
        see("Connected")
        // Every key right from the first exercise on.
        step("exact")
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        func open() {
            app.buttons["Repertoire"].tap()
            app.searchFields.firstMatch.tap()
            app.searchFields.firstMatch.typeText("chopin op 28 no 7")
            let prelude = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in A major'")).firstMatch
            XCTAssertTrue(prelude.waitForExistence(timeout: 10))
            prelude.tap()
            XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 15))
            app.buttons["Work on it"].tap()
            XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        }
        open()
        app.terminate()
        outside("learned")
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
        open()
        app.buttons["Step by step"].tap()
        XCTAssertTrue(title("It comes back today").waitForExistence(timeout: 10))
        shot("it comes back")
        func spot(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bar' AND label CONTAINS %@", text)).firstMatch }
        let first = spot("Once right, or three tries").label
        XCTAssertTrue(first.hasPrefix("Bars 2 to 3"), first)
        for _ in 0..<2 {
            XCTAssertTrue(spot("Once right, or three tries").isSelected, "the next hard spot is the one to play")
            spot("Once right, or three tries").tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'right'")).firstMatch.waitForExistence(timeout: 120))
            sleep(3)
            shot("a hard spot")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(spot("Played today").waitForExistence(timeout: 10))
        }
        let whole = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'The whole piece with the metronome'")).firstMatch
        XCTAssertTrue(whole.isSelected, "then the whole piece")
        shot("then the whole")
    }

    /// A piece that the list does not hold: the libraries are asked by themselves, and "Add" puts it on the user's list with an estimated level.
    func testLookUp() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        search.tap()
        // What the list has is not looked up.
        search.typeText("debussy clair de lune")
        XCTAssertTrue(app.buttons["Add"].firstMatch.waitForExistence(timeout: 5))
        sleep(3)
        XCTAssertFalse(title("Found online").exists || app.staticTexts["Looking online …"].exists)
        app.buttons["Clear text"].firstMatch.tap()
        search.typeText("koyama kagome")
        XCTAssertTrue(title("Found online").waitForExistence(timeout: 40))
        shot("found online")
        let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'to play about' AND label CONTAINS 'swisscovery'")).firstMatch
        XCTAssertTrue(found.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'The words of your search went to'")).firstMatch.exists)
        // The lowest one on the page: the rows do not come in their order.
        app.buttons.matching(identifier: "Add").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }!.tap()
        endSearch()
        // The own list stands below the next pieces.
        scroll(to: title("Want to play"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'to play about'")).firstMatch.waitForExistence(timeout: 5))
        shot("on the list")
        // Nowhere to be found: it can be added by hand.
        backUp()
        search.tap()
        search.typeText("xqzwv kjhgf")
        XCTAssertTrue(app.staticTexts["Nothing found, here or online."].waitForExistence(timeout: 40))
        shot("nowhere")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'by hand'")).firstMatch.exists)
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
        endSearch()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 5))
        scroll(to: title("Want to play"))
        shot("list")
        backUp()
        scroll(to: app.steppers.firstMatch)
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("1 step harder").waitForExistence(timeout: 5))
        sleep(1)
        backUp()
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
        scroll(to: title("Can play"))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        backUp()
        scroll(to: title("Can play"))
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        // It is there after a new start.
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 10))
        scroll(to: title("Can play"))
        shot("after a new start")
        // A score that the app has opens in Pieces.
        write("chopin op 28 no 4")
        let prelude = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in E minor'")).firstMatch
        XCTAssertTrue(prelude.waitForExistence(timeout: 10))
        prelude.tap()
        XCTAssertTrue(any("Level to play").waitForExistence(timeout: 10))
        XCTAssertTrue(any("first edition").exists)
        app.buttons["Print"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
        sleep(2)
        shot("print")
        app.navigationBars.buttons["Close"].firstMatch.tap()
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
        XCTAssertTrue(any("Get it from IMSLP").waitForExistence(timeout: 5))
        shot("learning")
        // One that only scans hold: the page says so and offers what there is.
        app.navigationBars.buttons.firstMatch.tap()
        searchAnew("medtner op 55")
        let bare = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Theme and Variations in C-sharp minor'")).firstMatch
        XCTAssertTrue(bare.waitForExistence(timeout: 10))
        bare.tap()
        XCTAssertTrue(any("reads them from the pages at IMSLP").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Work on it"].exists)
        shot("only a scan")
        // A sonata leads to its movements.
        app.navigationBars.buttons.firstMatch.tap()
        searchAnew("beethoven op 53")
        let sonata = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Waldstein'")).firstMatch
        XCTAssertTrue(sonata.waitForExistence(timeout: 10))
        sonata.tap()
        XCTAssertTrue(any("The scores are with its parts below").waitForExistence(timeout: 10))
        XCTAssertTrue(any("Allegro con brio").exists)
        shot("parts")
        // One of the user's own scores stands for its piece: it opens without a download.
        app.navigationBars.buttons.firstMatch.tap()
        searchAnew("tiersen comptine")
        let known = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Comptine'")).firstMatch
        XCTAssertTrue(known.waitForExistence(timeout: 10))
        known.tap()
        XCTAssertTrue(any("of your own scores").waitForExistence(timeout: 10))
        app.buttons["Work on it"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        shot("own score")
        let page = app.windows.firstMatch.frame.insetBy(dx: 8, dy: 0)
        for own in [app.switches["Repeats as printed"], app.buttons["Both"]] { XCTAssertTrue(own.exists && page.contains(own.frame), "\(own) stands on the page") }
    }

    /// A piece that the app has no notes of gets them from a picture of the user's book, and keeps its name.
    func testFromBook() throws {
        step("picture")
        sleep(6)
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("berlin squirrels at play")
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Squirrels at Play'")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10))
        piece.tap()
        let choose = app.buttons["Choose pictures of them"]
        scroll(to: choose)
        shot("no notes")
        XCTAssertFalse(app.buttons["Work on it"].exists)
        choose.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        sleep(4)
        XCTAssertTrue(newest.waitForExistence(timeout: 30))
        newest.tap()
        sleep(1)
        app.buttons["Add"].firstMatch.tap()
        // "Done" where nothing is left to look at.
        let end = app.buttons.matching(NSPredicate(format: "label IN {'Confirm', 'Done'}")).firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 600))
        XCTAssertTrue(any("Squirrels at Play").exists, "the piece's own name")
        shot("read")
        end.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        shot("the piece")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 10))
        shot("tied to it")
    }

    /// The menu "Period" of the repertoire: two of them chosen.
    func testPeriod() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        try period()
    }

    func period() throws {
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Period' OR label == 'All'")).firstMatch
        scroll(to: menu)
        // At the lower edge a tap goes to the system's bar.
        if menu.frame.maxY > app.windows.firstMatch.frame.maxY - 80 { app.swipeUp(velocity: 300) }
        menu.tap()
        XCTAssertTrue(app.buttons["Baroque"].waitForExistence(timeout: 5))
        shot("periods")
        for name in ["Baroque", "Romantic"] { XCTAssertTrue(app.buttons[name].firstMatch.isEnabled, "\(name) can be chosen"); app.buttons[name].firstMatch.tap() }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.14)).tap()
        // More suggestions push the row down.
        scroll(to: any("Baroque, Romantic"))
        shot("two periods")
    }

    /// A piece is rated and given its reasons; the suggestions show them, and a word is left out.
    func testTaste() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        func search(_ text: String, _ title: String) {
            app.searchFields.firstMatch.tap()
            if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }
            app.searchFields.firstMatch.typeText(text)
            let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 10), title)
            found.tap()
        }
        search("chopin op 28 no 7", "Prelude in A major")
        XCTAssertTrue(app.buttons["5 stars"].waitForExistence(timeout: 10))
        app.buttons["5 stars"].tap()
        for tag in ["Romantic", "Short", "Chords"] { app.buttons[tag].firstMatch.tap(); XCTAssertTrue(app.buttons["\(tag), liked"].waitForExistence(timeout: 5), tag) }
        app.buttons["Major"].firstMatch.tap()
        app.buttons["Major, liked"].tap()
        XCTAssertTrue(app.buttons["Major, not liked"].waitForExistence(timeout: 5))
        shot("rated")
        app.navigationBars.buttons.firstMatch.tap()
        endSearch()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', liked' OR label CONTAINS ', not liked'")).firstMatch.waitForExistence(timeout: 15), "the suggestions carry the marks")
        shot("suggestions")
        let taste = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your taste'")).firstMatch
        for _ in 0..<4 where !taste.isHittable { app.swipeUp(velocity: 400) }
        taste.tap()
        XCTAssertTrue(app.navigationBars["Your taste"].waitForExistence(timeout: 5))
        shot("your taste")
        app.buttons["Set another word"].tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5))
        func word(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        XCTAssertTrue(word("Dance: By your ratings").waitForExistence(timeout: 10))
        shot("words")
        for (name, choice) in [("Dance", "Not for now"), ("Leaps", "Never")] {
            let row = word("\(name): By your ratings")
            scroll(to: row)
            row.tap()
            app.buttons[choice].firstMatch.tap()
            XCTAssertTrue(word("\(name): \(choice)").waitForExistence(timeout: 5), name)
        }
        app.buttons["Done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(any("Leaps needs work, but you left it out").waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Bring back Dance"].exists)
        shot("left out")
        app.buttons["Bring back Dance"].tap()
        XCTAssertTrue(app.buttons["Bring back Dance"].waitForNonExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        // Everything can be worked on, not only what is counted in the notes.
        let work = app.buttons["Your weakest areas"].firstMatch
        for _ in 0..<4 where !work.isHittable { app.swipeUp(velocity: 300) }
        work.tap()
        app.buttons["Sight reading"].firstMatch.tap()
        shot("work on")
        app.buttons["In the playing"].firstMatch.tap()
        app.buttons["Rubato"].firstMatch.tap()
        shot("rubato")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.14)).tap()
        if app.buttons["Rubato"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.14)).tap() }
        for _ in 0..<4 { app.swipeDown(velocity: 800) }
        XCTAssertTrue(any("Rubato").waitForExistence(timeout: 15))
        shot("next pieces for rubato")
        // Every other menu of the page: what is chosen stands in its row.
        try period()
        for _ in 0..<6 where !any("Most listed pieces").isHittable { app.swipeUp(velocity: 500) }
        any("Most listed pieces").tap()
        XCTAssertTrue(app.navigationBars["Most listed pieces"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' lists'")).firstMatch.waitForExistence(timeout: 15))
        shot("most listed")
    }

    /// A book that no source knows: a picture of its contents page gives its pieces, and a tap takes away a wrong one.
    func testBookPages() throws {
        step("picture")
        sleep(6)
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.buttons["My books"].waitForExistence(timeout: 20))
        app.buttons["My books"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("9790999999997\n")
        func row(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        XCTAssertTrue(row("979-0-999999997").waitForExistence(timeout: 10))
        for _ in 0..<40 where row("Looking it up").exists { sleep(1) }
        row("979-0-999999997").tap()
        XCTAssertTrue(app.buttons["Choose pictures of them"].waitForExistence(timeout: 30))
        shot("no contents")
        app.buttons["Choose pictures of them"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        sleep(4)
        XCTAssertTrue(newest.waitForExistence(timeout: 30))
        newest.tap()
        sleep(1)
        shot("picker")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 90))
        shot("read")
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take out '")).firstMatch, name = first.label
        first.tap()
        XCTAssertTrue(app.buttons[name].waitForNonExistence(timeout: 5), name)
        shot("one taken out")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take out '")).firstMatch.waitForNonExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("landscape")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.buttons["My books"].waitForExistence(timeout: 20))
        app.buttons["My books"].tap()
        XCTAssertTrue(row("979-0-999999997").waitForExistence(timeout: 10))
        XCTAssertTrue(row("pieces").exists)
        shot("after a new start")
    }

    /// The user's books, without a keyboard: by number and by title, one that nobody knows, pieces by hand, and what follows for the other pages. The camera is not in the simulator.
    /// How many books stand in "My books".
    func shelf() -> Int {
        let header = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES[c] '[0-9]+ books?'")).firstMatch
        return header.exists ? Int(header.label.components(separatedBy: " ")[0]) ?? 0 : 0
    }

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
        sleep(2)
        // Books that the table gives are there from the start.
        let given = shelf()
        func type(_ text: String) { search.tap(); search.typeText(text) }
        func row(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        // A title, one tap.
        type("chopin nocturnes henle")
        XCTAssertTrue(row("HN 185").waitForExistence(timeout: 10))
        shot("typed title")
        row("HN 185").tap()
        XCTAssertTrue(title("\(given + 1) book\(given == 0 ? "" : "s")").waitForExistence(timeout: 5))
        // Numbers as under a barcode: single works, the Real Book, and one that nobody has.
        for number in ["9790201800325", "9780634060380", "9781554407125", "9790999999997"] { type(number + "\n") }
        XCTAssertTrue(title("\(given + 5) books").waitForExistence(timeout: 5))
        XCTAssertTrue(row("Not found in any catalogue").waitForExistence(timeout: 40))
        shot("books")
        row("HN 185").tap()
        XCTAssertTrue(title("Pieces").waitForExistence(timeout: 5))
        shot("one book")
        app.navigationBars.buttons.firstMatch.tap()
        row("Real Book").tap()
        XCTAssertTrue(title("Pieces").waitForExistence(timeout: 5))
        // "Easy Living" and "Beauty and the Beast" are by others than the pieces of that name in the list.
        for own in ["Charlton", "Menken"] { XCTAssertFalse(any(own).exists, own) }
        shot("the Real Book, its pieces")
        // Below the pieces of the list.
        scroll(to: title("Also in the book, not in the list of pieces"))
        scroll(to: app.buttons["Add"].firstMatch)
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
        endSearch()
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
        scroll(to: only)
        only.switches.firstMatch.tap()
        sleep(1)
        backUp()
        shot("only from my books")
        XCTAssertTrue(row("Piano Repertoire 4").waitForExistence(timeout: 10))
        search.tap()
        search.typeText("chopin op 9 no 2")
        XCTAssertTrue(row("HN 185").waitForExistence(timeout: 10))
        shot("the book in the search")
        app.staticTexts["Nocturne in E-flat major, Op. 9 No. 2"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Level to play"].waitForExistence(timeout: 10))
        scroll(to: title("In your books"))
        shot("the book on the page of a piece")
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(mine.waitForExistence(timeout: 20))
        mine.tap()
        XCTAssertTrue(title("\(given + 5) books").waitForExistence(timeout: 10))
    }

    /// The books of an older version (tools/test.sh puts the file $BOOKS there): the new table mends them and gives those that the camera refused.
    func testBooksRenewed() throws {
        XCTAssertTrue(app.buttons["Repertoire"].waitForExistence(timeout: 20))
        app.terminate()
        outside("own books")
        func open() {
            app.launch()
            XCTAssertTrue(app.buttons["Repertoire"].waitForExistence(timeout: 20))
            app.buttons["Repertoire"].tap()
            XCTAssertTrue(app.buttons["My books"].waitForExistence(timeout: 20))
            app.buttons["My books"].tap()
        }
        open()
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 10))
        sleep(3)
        let all = shelf()
        print("BOOKS \(all)")
        shot("books")
        var seen: [String] = []
        for _ in 0..<40 {
            let before = seen.count
            for label in app.cells.buttons.allElementsBoundByIndex.map(\.label) where !seen.contains(label) { seen.append(label) }
            if seen.count == before { break }
            app.swipeUp(velocity: 700)
        }
        for label in seen { print("BOOK \(label)") }
        shot("the last books")
        app.terminate()
        open()
        // A title that is not certain: another book in its place, with its pieces, or "This is the book"; both stay.
        func kawai(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kawai' AND label CONTAINS %@", text)).firstMatch }
        let unsure = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Not certain'")).firstMatch
        if unsure.exists {
            kawai("Inventionen").tap()
            XCTAssertTrue(app.buttons["This is the book"].waitForExistence(timeout: 5))
            shot("not certain")
            app.buttons["Another book"].tap()
            let sonatinas = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sonatinen'")).firstMatch
            XCTAssertTrue(sonatinas.waitForExistence(timeout: 5))
            shot("the choices")
            sonatinas.tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sonatinen'")).firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(unsure.waitForNonExistence(timeout: 5))
            shot("another book")
            app.navigationBars.buttons.firstMatch.tap()
            kawai("Etudes de M").tap()
            app.buttons["This is the book"].tap()
            XCTAssertTrue(unsure.waitForNonExistence(timeout: 5))
            app.terminate()
            open()
            XCTAssertTrue(kawai("Sonatinen").waitForExistence(timeout: 10))
            XCTAssertFalse(kawai("Inventionen").exists)
            XCTAssertFalse(kawai("Etudes de M").label.contains("Not certain"))
            shot("the books after it")
        } else {
            // The table is sure of every book: none asks for a tap.
            XCTAssertTrue(kawai("Inventionen").waitForExistence(timeout: 5))
            XCTAssertTrue(kawai("Sonatinen").exists)
        }
        // A refused book: its pieces, taken away, away for good, and there again by its number.
        let own = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kawai' AND label CONTAINS 'Chopin' AND label CONTAINS '12 pieces'")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 10))
        XCTAssertEqual(shelf(), all)
        own.tap()
        XCTAssertTrue(app.staticTexts["Pieces"].firstMatch.waitForExistence(timeout: 5))
        shot("a refused book")
        scroll(to: app.buttons["Remove this book"])
        app.buttons["Remove this book"].tap()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(title("\(all - 1) books").waitForExistence(timeout: 5))
        app.terminate()
        open()
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 10))
        sleep(3)
        XCTAssertEqual(shelf(), all - 1)
        for number in ["818717\n", "038081032634\n"] {
            app.searchFields.firstMatch.tap()
            app.searchFields.firstMatch.typeText(number)
            sleep(2)
            shot("typed \(number.dropLast())")
        }
        XCTAssertTrue(title("\(all) books").waitForExistence(timeout: 5))
    }

    func testMyScores() throws {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["My scores"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["My scores"].tap()
        write("autumn leaves")
        shot("search")
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Swing"].isHittable && app.buttons["Swing"].isSelected)
        shot("piece")
        choose(2)
        shot("first bar")
        choose(2, to: 5)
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

    /// A pianist and the player side by side: the piece is found from easy to hard, the playing by itself, and the louder bars first on the list.
    /// A recording without a score, learned from it note for note.
    func testSideBySideJazz() throws {
        step("add A")
        see("Connected")
        try XCTSkipUnless(app.buttons["Great performances"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["Great performances"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        app.buttons["Pop"].tap()
        shot("pop")
        app.buttons["Jazz"].tap()
        shot("jazz")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("Blue Monk")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Blue Monk,'")).firstMatch.tap()
        let pianists = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pianist '"))
        XCTAssertTrue(pianists.firstMatch.waitForExistence(timeout: 20))
        sleep(5)
        shot("the recording")
        step("play Blue_Monk 0 8 12")
        let place = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'louder here than'")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 90))
        shot("compared")
        // Its own notes were played with one place louder: that place alone is left.
        XCTAssertLessThan(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'place '")).count, 3)
        app.swipeUp()
        app.buttons["In the video"].firstMatch.tap()
        sleep(6)
        shot("the passage in the video")
        app.swipeDown()
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Next piece'")).firstMatch.tap()
        XCTAssertFalse(app.navigationBars["Blue Monk"].waitForExistence(timeout: 2))
        shot("next tune")
    }
    func testSideBySide() throws {
        step("add A")
        see("Connected")
        try XCTSkipUnless(app.buttons["Great performances"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["Great performances"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        shot("from easy to hard")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("Op. 28 No. 7")
        shot("search")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Op. 28 No. 7'")).firstMatch.tap()
        let pianists = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pianist '"))
        XCTAssertTrue(pianists.firstMatch.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(pianists.count, 1)
        sleep(8)
        shot("before playing")
        step("play chopin-op28-7 1 12 17")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Playing: '")).firstMatch.waitForExistence(timeout: 10))
        shot("playing")
        let places = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'place '"))
        XCTAssertTrue(places.firstMatch.waitForExistence(timeout: 90))
        shot("compared")
        app.swipeUp()
        sleep(1)
        shot("compared below")
        places.element(boundBy: 1).tap()
        app.buttons["hear first"].firstMatch.tap()
        sleep(3)
        shot("hearing")
        app.swipeDown()
        // At half its tempo a playing takes twice as long.
        let hear = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hear '")).firstMatch, tempo = app.steppers["Tempo"].firstMatch
        XCTAssertTrue(tempo.exists)
        for _ in 0..<10 { tempo.buttons.firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["50%"].exists)
        hear.tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5))
        shot("at half the tempo")
        app.buttons["Stop"].firstMatch.tap()
        // The second pianist, whose own notes were played with one place louder: that place alone is left.
        pianists.element(boundBy: 1).tap()
        sleep(4)
        shot("the one played after")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'louder here than'")).firstMatch.exists)
        XCTAssertLessThan(places.count, 3)
        if app.buttons["In the video"].firstMatch.exists { app.buttons["In the video"].firstMatch.tap(); sleep(6) }
        shot("video")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Next'")).firstMatch.tap()
        sleep(2)
        shot("next")
    }

    /// A sound file from the iPad's files: its notes are written down, it gets a name and stands beside the pianists, and the bars played louder are found against it.
    func testOwnRecording() throws {
        step("add A")
        see("Connected")
        try XCTSkipUnless(app.buttons["Great performances"].waitForExistence(timeout: 5), "this copy of the app has none")
        step("sound chopin-op28-7 1 45 45")
        app.buttons["Great performances"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        try XCTSkipUnless(app.buttons["My recordings"].exists, "this copy of the app writes no notes down")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("Op. 28 No. 7")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Op. 28 No. 7'")).firstMatch.tap()
        let add = app.buttons["Add a recording"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        shot("file or room")
        app.buttons["Sound file"].tap()
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'Recording'")).firstMatch
        if !file.waitForExistence(timeout: 10), app.buttons["Browse"].exists { app.buttons["Browse"].firstMatch.tap() }
        if !file.waitForExistence(timeout: 5) { app.staticTexts["On My iPad"].firstMatch.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        shot("files")
        file.tap()
        if app.buttons["Open"].waitForExistence(timeout: 2) { app.buttons["Open"].tap() }
        let name = app.textFields["Who plays"]
        XCTAssertTrue(name.waitForExistence(timeout: 180))
        name.tap()
        name.typeText("My teacher")
        shot("written down")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["pianist My teacher"].waitForExistence(timeout: 10))
        step("play chopin-op28-7 1 12 17")
        let places = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'place '"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'louder here than'")).firstMatch.waitForExistence(timeout: 90))
        shot("beside the own recording")
        XCTAssertTrue(places.firstMatch.label.contains("louder here than"))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["My recordings"].tap()
        shot("my recordings")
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

    /// Whether the words at a place stay there: pictures of the screen one after the other, for what is over before the page is still again.
    private final class Watch {
        private var goes = true
        private let ended = DispatchGroup()
        /// Of each picture, whether the words stood there.
        private(set) var there: [Bool] = []
        var gone: Int { there.filter { !$0 }.count }

        /// Which points of a place on the screen are dark.
        static func ink(_ frame: CGRect, in app: CGRect, of picture: XCUIScreenshot = XCUIScreen.main.screenshot()) -> [Bool]? {
            // The screen as the app stands on it: the picture itself may lie on its side.
            let own = picture.image, size = CGSize(width: Int(frame.width), height: Int(frame.height))
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let part = UIGraphicsImageRenderer(size: size, format: format).image { _ in own.draw(in: CGRect(x: -frame.minX, y: -frame.minY, width: app.width, height: app.height)) }
            guard let data = part.cgImage, let grey = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: Int(size.width), space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
            grey.draw(data, in: CGRect(origin: .zero, size: size))
            let bytes = grey.data!.bindMemory(to: UInt8.self, capacity: Int(size.width * size.height))
            return (0..<Int(size.width * size.height)).map { bytes[$0] < 110 }
        }

        init(_ frame: CGRect, in app: CGRect) {
            let first = Self.ink(frame, in: app) ?? [], all = first.filter { $0 }.count
            print("WATCHED \(all) dark points in \(frame)")
            DispatchQueue.global(qos: .userInitiated).async(group: ended) { [self] in
                while goes {
                    guard let now = Self.ink(frame, in: app) else { continue }
                    there.append(zip(first, now).filter { $0 && $1 }.count * 2 > all)
                }
            }
        }

        func stop() { goes = false; ended.wait() }
    }

    /// A row that is deleted stays until the question is answered, leaves once, and the question stands beside it.
    func testDelete() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Studies"].waitForExistence(timeout: 5), "this copy of the app has none")
        let titles = ["51 Exercises, No. 1a", "51 Exercises, No. 24a"]
        for title in titles {
            app.buttons["Studies"].tap()
            app.searchFields.firstMatch.tap()
            app.searchFields.firstMatch.typeText(title)
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 10), title)
            app.staticTexts[title].firstMatch.tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            sleep(1)
        }
        let rows = titles.map { app.staticTexts[$0].firstMatch }.sorted { $0.frame.minY < $1.frame.minY }, gone = rows[0], stays = rows[1], name = gone.label
        shot("two pieces")
        step("film")
        addTeardownBlock { self.step("cut"); sleep(1) }
        sleep(2)
        for isMeant in [false, true] {
            let place = stays.frame
            gone.swipeLeft(velocity: .slow)
            let delete = app.buttons["Delete"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            shot("swiped")
            let watch = Watch(place, in: app.frame)
            delete.tap()
            let question = app.sheets["Delete “\(name)”?"].firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            sleep(1)
            watch.stop()
            shot("asked")
            print("ASKED at \(question.frame), row \(gone.frame), below it \(stays.frame); \(watch.gone) of \(watch.there.count) pictures without the row below")
            XCTAssertTrue(gone.exists)
            XCTAssertEqual(watch.gone, 0, "the row below moved before the answer")
            XCTAssertGreaterThan(watch.there.count, 5)
            XCTAssertLessThan(abs(question.frame.midY - gone.frame.midY), 160, "the question stands away from its row")
            if isMeant { app.buttons.matching(identifier: "Delete").allElementsBoundByIndex.last!.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap() }
            XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            XCTAssertFalse(question.waitForExistence(timeout: 2), "the question comes once more")
            shot(isMeant ? "deleted" : "kept")
            XCTAssertEqual(gone.exists, !isMeant)
            XCTAssertTrue(stays.exists)
        }
        sleep(1)
    }

    /// A row that is swiped away goes, others may come, and every one stands where the list has it: no hole in between. Suggestions, the user's own pieces, books.
    func testRefuse() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        let search = app.searchFields.firstMatch
        func type(_ text: String) { search.tap(); search.typeText(text) }
        func away(_ button: String, _ part: String, _ times: Int) {
            let rows = app.cells.containing(NSPredicate(format: "label CONTAINS %@", part))
            scroll(to: rows.firstMatch)
            sleep(2)
            for _ in 0..<times {
                let name = rows.firstMatch.staticTexts.firstMatch.label
                rows.firstMatch.swipeLeft(velocity: .slow)
                XCTAssertTrue(app.buttons[button].firstMatch.waitForExistence(timeout: 5))
                app.buttons[button].firstMatch.tap()
                // What cannot be brought back is asked about.
                if button == "Remove" {
                    XCTAssertTrue(app.sheets.matching(NSPredicate(format: "label BEGINSWITH %@", "Remove “")).firstMatch.waitForExistence(timeout: 5))
                    XCTAssertTrue(rows.firstMatch.exists)
                    app.buttons.matching(identifier: button).allElementsBoundByIndex.last!.tap()
                }
                sleep(2)
                // Before anything is asked of the page, which can set it right.
                let picture = XCUIScreen.main.screenshot()
                shot("\(button): \(name)")
                let names = rows.allElementsBoundByIndex.map(\.staticTexts.firstMatch).filter { $0.frame.maxY < app.frame.maxY - 30 }
                let bare = names.filter { (Watch.ink($0.frame, in: app.frame, of: picture) ?? []).filter { $0 }.count < 40 }.map(\.label)
                print("AWAY \(button) \(name): now \(names.map { "\($0.label) at \(Int($0.frame.minY))" }), not drawn there \(bare)")
                XCTAssertFalse(names.contains { $0.label == name })
                XCTAssertEqual(bare, [], "a hole in the list")
            }
        }
        step("film")
        addTeardownBlock { self.step("cut"); sleep(1) }
        sleep(1)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' to play '")).firstMatch.waitForExistence(timeout: 20))
        away("Not this one", " to play ", 3)
        type("clementi op 36")
        XCTAssertTrue(app.buttons["Add"].firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<4 { app.buttons["Add"].firstMatch.tap() }
        endSearch()
        away("Remove", "Op. 36", 2)
        app.buttons["My books"].tap()
        XCTAssertTrue(app.navigationBars["My books"].waitForExistence(timeout: 5))
        for number in ["9790201800325", "9780634060380", "9781554407125"] { type(number + "\n") }
        XCTAssertTrue(title("3 books").waitForExistence(timeout: 5))
        away("Remove", " piece", 2)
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
        // The newest one is the last of the grid.
        let all = photos.images.matching(identifier: "PXGGridLayout-Info")
        print("PHOTOS \(all.count)")
        all.element(boundBy: all.count - 1).tap()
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
        // The app has to come by itself; the picture shows what stands there instead.
        if !app.wait(for: .runningForeground, timeout: 30) { shot("the app does not come") }
        whole()
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 30))
        shot("reading")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 120))
        shot("read")
    }

    /// After a photo in Pieces: all of it.
    func whole(line: UInt = #line) {
        let all = app.buttons["The whole piece"]
        XCTAssertTrue(all.waitForExistence(timeout: 60), "the choice after the photo", line: line)
        shot("all or some")
        all.tap()
    }

    /// With the pieces of the folder $PIECES, as if the app had them already.
    func stored() {
        app.terminate()
        outside("stored pieces")
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
    }

    /// The search is left: "Cancel" beside the field, or, from iPadOS 27 on, the sign in it that also clears it.
    func endSearch() { let cancel = app.buttons["Cancel"].firstMatch; (cancel.exists ? cancel : app.buttons["Clear text"].firstMatch).tap() }

    /// Another search in place of the one that stands there. Where the sign in the field also leaves the search, the field is tapped again.
    func searchAnew(_ text: String) {
        let field = app.searchFields.firstMatch
        field.tap()
        if app.buttons["Clear text"].waitForExistence(timeout: 2) { app.buttons["Clear text"].tap() }
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) { field.tap() }
        field.typeText(text)
    }

    /// The picture that stands first in the photo library. Its name does not begin with "Photo, " in every version of iPadOS.
    var newest: XCUIElement { app.images.matching(identifier: "PXGGridLayout-Info").firstMatch }

    /// The newest picture of the photo library, from the button that stands on the page; so many taps.
    @discardableResult func photo(_ button: String = "Photo or screenshot", line: UInt = #line) -> Int {
        app.buttons[button].tap()
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 120), "the photo library", line: line)
        // Just after its start the simulator shows other pictures before the one of today.
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        for _ in 0..<60 where !photo.label.contains(today) { sleep(1) }
        sleep(2)
        print("PICTURE \(photo.label)")
        XCTAssertTrue(photo.label.contains(today), "\(photo.label) is not of today, \(today)", line: line)
        photo.tap()
        return 2
    }

    /// Bars in the picture, from the first to the last one by a finger that rests and draws, or one by a tap; the editor shows them and no other. So many touches.
    @discardableResult func bars(_ first: Int, _ last: Int, at place: CGVector = CGVector(dx: 0.5, dy: 0.5), _ name: String, line: UInt = #line) -> Int {
        func bar(_ number: Int) -> XCUIElement { app.descendants(matching: .any)["Bar \(number) in the picture"].firstMatch }
        XCTAssertTrue(bar(1).waitForExistence(timeout: 60), "the bars of the picture", line: line)
        sleep(1)
        shot("\(name), the picture")
        for _ in 0..<12 where !app.windows.firstMatch.frame.insetBy(dx: 0, dy: 130).contains(CGPoint(x: bar(last).frame.midX, y: bar(last).frame.midY)) { app.swipeUp(velocity: 300) }
        let from = bar(first).coordinate(withNormalizedOffset: place)
        if first == last { from.tap() } else { from.press(forDuration: 0.7, thenDragTo: bar(last).coordinate(withNormalizedOffset: place)) }
        let count = last - first + 1, read = app.buttons["Read \(count) bar\(count == 1 ? "" : "s")"]
        XCTAssertTrue(read.waitForExistence(timeout: 5), "\(count) bars are chosen", line: line)
        for number in first...last { XCTAssertTrue(bar(number).isSelected, "bar \(number)", line: line) }
        shot("\(name), chosen")
        let began = Date.now
        read.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 240), "the editor", line: line)
        print("READ in \(Date.now.timeIntervalSince(began)) s after the tap")
        XCTAssertTrue(self.line(1).waitForExistence(timeout: 30), line: line)
        sleep(2)
        shot("\(name), to correct")
        XCTAssertTrue(self.bar(count).exists, "\(count) bars", line: line)
        XCTAssertFalse(self.bar(count + 1).exists, "only \(count) bars", line: line)
        return 2
    }

    /// From the page Technique to an exercise from a few bars of a photo, upright and across; Pieces has no new piece, and the minutes count for Technique. $PICTURE: a page whose first line has five bars.
    func testFewBars() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(8)
        step("exact")
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.staticTexts["Make an exercise from your music"].waitForExistence(timeout: 10))
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        shot("Technique")
        photo()
        bars(1, 5, at: CGVector(dx: 0.5, dy: 0.5), "upright")
        // One of them is corrected as in any piece.
        choose(1)
        app.buttons["Touch"].firstMatch.tap()
        app.buttons["Tenuto"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        app.buttons["Undo"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(title("Your exercises").waitForExistence(timeout: 10))
        // Its name comes from the heading of the page.
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Start Sonatina'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isEnabled)
        shot("kept")
        // The same across, another line, and it begins at once.
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("Technique, across")
        var taps = photo()
        // Of two pages one far down, else the second line.
        XCTAssertTrue(app.descendants(matching: .any)["Bar 1 in the picture"].firstMatch.waitForExistence(timeout: 60))
        let first = app.descendants(matching: .any)["Bar 40 in the picture"].firstMatch.exists ? 40 : 7
        taps += bars(first, first + 1, at: CGVector(dx: 0.2, dy: 0.1), "across")
        app.buttons["Practise"].tap()
        taps += 1
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 20))
        print("TAPS from Technique to the exercise: \(taps)")
        XCTAssertLessThanOrEqual(taps, 5)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Scales and exercises'")).firstMatch.exists || any("Scales and exercises").exists)
        shot("ready, across")
        app.buttons["Begin"].tap()
        sleep(25)
        shot("played, across")
        app.navigationBars.buttons.firstMatch.tap()
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        shot("back in Technique")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Learn a piece"].waitForExistence(timeout: 10))
        let today = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Scales and exercises'")).firstMatch
        if !today.exists { any("Today").tap(); sleep(1) }
        print("TODAY \(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today '")).allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(today.waitForExistence(timeout: 5), "the minutes count for Technique")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Learn a piece'")).firstMatch.exists, "not for Pieces")
        shot("home")
        app.buttons["Learn a piece"].tap()
        XCTAssertTrue(app.buttons["Write by hand"].waitForExistence(timeout: 10))
        sleep(1)
        shot("Pieces")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sonatina'")).firstMatch.exists, "no piece was added")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch.exists, "no piece was added")
    }

    /// In Pieces a photo can become a piece, or an exercise from some bars; and some bars of a piece that is there become an exercise from Technique.
    func testFewBarsPieces() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        photo()
        let some = app.buttons["Only some bars"]
        XCTAssertTrue(some.waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["The whole piece"].exists)
        shot("all or some")
        some.tap()
        // A tap chooses, a tap on another bar chooses that one instead, a tap on the only one takes it away.
        let two = [2, 7].map { app.descendants(matching: .any)["Bar \($0) in the picture"].firstMatch }
        XCTAssertTrue(two[0].waitForExistence(timeout: 60))
        for own in two { own.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1) }
        XCTAssertEqual(two.map(\.isSelected), [false, true])
        two[1].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        XCTAssertEqual(two.map(\.isSelected), [false, false])
        // The knobs at both ends change the choice: below the last bar, above the first one.
        let near = (1...4).map { app.descendants(matching: .any)["Bar \($0) in the picture"].firstMatch }, middle = CGVector(dx: 0.5, dy: 0.5)
        near[2].coordinate(withNormalizedOffset: middle).tap()
        XCTAssertTrue(app.buttons["Read 1 bar"].waitForExistence(timeout: 5))
        near[2].coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: 0, dy: 7)).press(forDuration: 0.1, thenDragTo: near[3].coordinate(withNormalizedOffset: middle))
        XCTAssertTrue(app.buttons["Read 2 bars"].waitForExistence(timeout: 5), "the end is drawn on")
        near[2].coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 0, dy: -7)).press(forDuration: 0.1, thenDragTo: near[0].coordinate(withNormalizedOffset: middle))
        XCTAssertTrue(app.buttons["Read 4 bars"].waitForExistence(timeout: 5), "the beginning is drawn on")
        shot("drawn by its ends")
        // One bar alone.
        bars(3, 3, "from Pieces")
        app.buttons["Done"].tap()
        XCTAssertTrue(any("is kept in Scales and exercises").waitForExistence(timeout: 10))
        shot("kept in Technique")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch.exists, "no piece was added")
        // A piece that is there, from the shelves.
        try XCTSkipUnless(app.buttons["Studies"].exists, "no pieces in this copy")
        app.buttons["Studies"].tap()
        let study = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Op. 29 No. 3'")).firstMatch
        XCTAssertTrue(study.waitForExistence(timeout: 10))
        study.tap()
        sleep(2)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["From one of your pieces"].waitForExistence(timeout: 10))
        shot("Technique with a piece")
        app.buttons["From one of your pieces"].tap()
        XCTAssertTrue(any("Tap a bar.").waitForExistence(timeout: 20))
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).press(forDuration: 0.7, thenDragTo: line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        shot("bars of a piece")
        app.buttons["Practise"].tap()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 20))
        shot("ready")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(title("Your exercises").waitForExistence(timeout: 10))
        sleep(1)
        shot("two exercises")
        // Its notes, and away with it.
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More for '")), before = more.count
        XCTAssertEqual(before, 2)
        more.firstMatch.tap()
        app.buttons["Change notes"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        sleep(1)
        shot("changed")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(more.firstMatch.waitForExistence(timeout: 10))
        more.firstMatch.tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.sheets.matching(NSPredicate(format: "label BEGINSWITH 'Delete “'")).firstMatch.waitForExistence(timeout: 5))
        shot("deleting")
        app.buttons.matching(identifier: "Delete").allElementsBoundByIndex.last!.tap()
        sleep(1)
        XCTAssertEqual(more.count, before - 1)
        shot("one left")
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
        photo()
        whole()
        XCTAssertTrue(app.staticTexts["Reading the notes"].waitForExistence(timeout: 20))
        shot("reading")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 120))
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
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        shot("saved")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A photo of a page gets its name by itself; a tap on the name offers others. The photo library has the page as its newest picture.
    func testPhotoName() throws {
        step("picture")
        sleep(6)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        photo()
        whole()
        // A blurred page is read as it is.
        if app.buttons["Read it as it is"].waitForExistence(timeout: 15) { app.buttons["Read it as it is"].tap() }
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 400))
        sleep(2)
        shot("named")
        XCTAssertFalse(app.navigationBars["New piece"].exists)
        app.buttons["Name of the piece"].tap()
        XCTAssertTrue(app.buttons["Another name"].waitForExistence(timeout: 5))
        shot("other names")
        app.buttons["Another name"].tap()
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        shot("written by hand")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Photo or screenshot"].waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertFalse(app.staticTexts["Without a name"].exists)
        shot("saved")
    }

    /// A scanned page beside its reading: notes chosen by a finger drawn over them, whole bars by their numbers, one tap for a sign, and Undo. The photo library has the page as its newest picture.
    func testScanEditor() throws {
        step("picture")
        sleep(6)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["Photo or screenshot"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        // The newest one stands first.
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        sleep(2)
        photo.tap()
        whole()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 240))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        sleep(2)
        shot("read, upright")
        let state = app.staticTexts["State"], undo = app.buttons["Undo"]
        XCTAssertTrue(app.descendants(matching: .any)["Picture"].firstMatch.exists, "the scan stands beside the reading")
        for way in ["upright", "across"] {
            if way == "across" { XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); shot("read, across") }
            // A finger that comes down on a note and moves on scrolls: nothing is chosen, nothing changes.
            let first = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', bar 1, right hand, 1'")).firstMatch, before = first.frame.minY
            first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.01, thenDragTo: first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -9)))
            sleep(1)
            print("SCROLLED \(before) to \(first.exists ? "\(first.frame.minY)" : "out of sight")")
            XCTAssertTrue(!first.exists || first.frame.minY < before - 20, "a plain drag scrolls")
            XCTAssertFalse(undo.isEnabled, "and changes nothing")
            app.scrollViews.firstMatch.swipeDown(velocity: .fast)
            sleep(1)
            // An ornament on chosen notes: a finger that rests on the first and goes to the last, one tap.
            let last = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', bar 2, right hand, 1'")).firstMatch
            first.press(forDuration: 0.7, thenDragTo: last)
            sleep(1)
            print("CHOSEN \(state.label)")
            XCTAssertTrue(state.label.contains("notes in bar"), state.label)
            shot("notes chosen, \(way)")
            app.buttons["Trill"].firstMatch.tap()
            sleep(1)
            print("TRILL \(state.label) \(app.buttons["Trill"].isSelected)")
            XCTAssertTrue(app.buttons["Trill"].isSelected)
            shot("trill, \(way)")
            XCTAssertTrue(undo.isEnabled)
            undo.tap()
            sleep(1)
            XCTAssertFalse(app.buttons["Trill"].isSelected)
            // An octave line over bars of one hand: the first bar, the last bar, the hand, the line.
            choose(1, to: 3)
            print("BARS \(state.label)")
            XCTAssertTrue(state.label.hasPrefix("Bars 1 to 3"), state.label)
            app.buttons["Right"].firstMatch.tap()
            app.buttons["8va"].tap()
            sleep(1)
            XCTAssertTrue(app.buttons["8va"].isSelected)
            shot("8va, \(way)")
            undo.tap()
            app.buttons["Both"].firstMatch.tap()
            for group in ["Ornaments", "Octaves", "Fingers", "Loudness", "Touch", "Repeats", "Words", "Bars", "Notes"] {
                app.buttons[group].firstMatch.tap()
                sleep(1)
                shot("\(group), \(way)")
            }
            // A tap on the scan chooses the note there; the fingers follow each other, by the buttons and by the numbers of a keyboard.
            app.descendants(matching: .any)["Picture"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
            sleep(1)
            print("IN THE SCAN \(state.label)")
            XCTAssertTrue(state.label.hasPrefix("Bar "), state.label)
            app.buttons["Fingers"].tap()
            for finger in ["Finger 1", "Finger 2", "Finger 3"] { app.buttons[finger].tap() }
            for key in ["4", "5"] { app.typeKey(key, modifierFlags: []) }
            sleep(1)
            print("FINGERS \(app.staticTexts["Said"].label)")
            XCTAssertEqual(app.staticTexts["Said"].label, "Type the fingers one after the other.")
            shot("fingers, \(way)")
            var taps = 0
            while undo.isEnabled, taps < 9 { undo.tap(); taps += 1 }
            print("UNDONE \(taps)")
            XCTAssertEqual(taps, 5, "one Undo for each finger")
            app.buttons["Notes"].firstMatch.tap()
        }
        app.buttons["Picture above the notes"].tap()
        sleep(1)
        shot("above, across")
        app.buttons["Picture beside the notes"].tap()
        app.buttons["What the signs mean"].tap()
        XCTAssertTrue(app.staticTexts["Signs"].waitForExistence(timeout: 5))
        XCTAssertTrue(any("Rest your finger, then draw").exists, "the gestures are explained")
        shot("signs")
        app.buttons["Done"].tap()
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        // What is not part of the piece goes in one step.
        choose(2)
        app.buttons["Bars"].firstMatch.tap()
        app.buttons["The piece begins here"].tap()
        sleep(1)
        shot("begins here")
        app.buttons["Done"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        sleep(2)
        shot("the piece")
        app.buttons["Change notes"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Picture"].firstMatch.waitForExistence(timeout: 10), "the scan is there again")
        sleep(2)
        shot("changed again")
    }

    /// Every kind of correction, on the first of two pieces that were read from photos: what is there after it, and that three taps are enough. $PIECES: a folder with a piece of 28 and one of 77 bars, which are not in the repository.
    func testCorrectPage() throws { try correctPage() }
    func testCorrectPageAcross() throws { try correctPage(.landscapeLeft) }
    func testCorrectWhole() throws { try correctWhole() }
    func testCorrectWholeAcross() throws { try correctWhole(.landscapeLeft) }

    /// The rows below the notes with the longest that can stand in them, upright and across: no button lies on another one. $PIECES as for testCorrectPage.
    func testEditorRows() throws {
        stored()
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '28 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the two pieces are not there")
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        app.buttons["Change notes"].tap()
        continueAfterFailure = true
        let hand = Corrections(self)
        XCTAssertTrue(hand.state.waitForExistence(timeout: 15))
        for (way, name) in [(UIDeviceOrientation.portrait, "upright"), (.landscapeLeft, "across")] {
            XCUIDevice.shared.orientation = way
            sleep(3)
            hand.tap(4, "right", 2)
            hand.uncovered("\(name), a note with one slur")
            // The first note gets an accent and a finger beside its slur and its p.
            hand.tap(1, "right", 1)
            for (group, sign) in [("Touch", "Accent"), ("Fingers", "Finger 1")] where hand.here(sign).isEmpty {
                hand.open(group)
                hand.tap(sign)
                hand.tap(1, "right", 1)
            }
            hand.open("Notes")
            hand.uncovered("\(name), a note with four signs")
            // The middle of each name takes it away, not what is beside it.
            let slurs = hand.here("Slur").count
            hand.tap(hand.here("Slur")[0])
            XCTAssertEqual(hand.here("Slur").count, slurs - 1, "\(name): a tap on the middle of a name")
            hand.undo.tap()
            sleep(1)
            hand.tap(5, "right", 1)
            hand.uncovered("\(name), a note in a bar that does not add up")
            hand.tap(bar: 5)
            hand.uncovered("\(name), a bar that does not add up")
            hand.tap(bar: 6)
            hand.uncovered("\(name), a bar")
            hand.tap(1, "right", 2)
            XCTAssertTrue(app.descendants(matching: .any)["Stroke at all small notes"].firstMatch.exists, "the switch at a small note, though another note was tapped before it")
            hand.uncovered("\(name), a small note")
            hand.tap(1, "right", 1); hand.tap(2, "right", 1)
            XCTAssertTrue(app.buttons["Choose up to here"].exists)
            hand.uncovered("\(name), a second note")
            for group in ["Ornaments", "Loudness", "Words", "Keyboard"] { hand.open(group); hand.uncovered("\(name), \(group)") }
            hand.open("Notes")
        }
    }

    private func correctPage(_ way: UIDeviceOrientation = .portrait) throws {
        stored()
        XCUIDevice.shared.orientation = way
        sleep(2)
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '28 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the two pieces are not there")
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        sleep(2)
        // Bars that are chosen in the piece are chosen in the editor.
        choose(6)
        shot("chosen in the piece")
        app.buttons["Change notes"].tap()
        // The other corrections are tried even if one fails.
        continueAfterFailure = true
        let hand = Corrections(self), state = hand.state, undo = hand.undo
        XCTAssertTrue(state.waitForExistence(timeout: 15))
        sleep(3)
        print("OPENED \(state.label)")
        shot("opened")
        XCTAssertTrue(state.label.hasPrefix("Bar"), state.label)
        hand.uncovered("bar 6")
        // The bar that does not add up has the longest state, and all buttons beside it.
        hand.tap(5, "right", 1)
        hand.uncovered("a note of bar 5")
        hand.tap(bar: 5)
        hand.uncovered("bar 5")
        hand.begin()

        // One slur of the left hand from bar 1 to bar 2, where the reader had two short ones: the finger rests on the first chord and goes to the last.
        hand.draw(1, "left", 1, 1, to: 2); hand.tap("Slur")
        hand.fixed("slur of the left hand, bars 1 to 2", hand.here("Slur").count == 1 && hand.here("Slur")[0].contains("bars 1 to 2"))
        // The two of bars 5 to 8, one after the other; whatever stood there goes first.
        for (number, index) in [(5, 1), (6, 1), (7, 1), (8, 1)] {
            hand.tap(number, "right", index)
            hand.begin()
            while let own = hand.here("Slur").first { hand.tap(own); hand.fixed("away: \(own)", !hand.here("Slur").contains(own)) }
        }
        hand.tap(5, "right", 1); hand.tap("Slur"); hand.tap(6, "right", 1)
        hand.fixed("slur from the half G to the half C", hand.here("Slur G–C, bars 5 to 6").count == 1)
        hand.tap(6, "right", 1); hand.tap("Slur"); hand.tap(8, "right", 2)
        hand.fixed("the next one from the half C to the quarter G", hand.here("Slur C–G, bars 6 to 8").count == 1 && hand.here("Slur G–C, bars 5 to 6").count == 1)
        // One inside: each has its name, and the outer one goes alone.
        hand.tap(7, "right", 1); hand.tap("Slur"); hand.tap(7, "right", 4)
        hand.fixed("one inside another", hand.here("Slur").count == 2)
        hand.tap(7, "right", 2)
        hand.tap(hand.here("Slur").first { $0.contains("bars") } ?? "none")
        hand.fixed("the outer one away", hand.here("Slur").count == 1)
        undo.tap()
        // A tie, on and off.
        hand.tap(2, "right", 3); hand.tap("Tie")
        hand.fixed("tie", hand.on("Tie"))
        hand.tap(2, "right", 3); hand.tap("Tie")
        hand.fixed("tie away", !hand.on("Tie"))
        // Where no such note follows it says so.
        hand.tap(8, "right", 1); hand.tap("Tie")
        hand.fixed("no tie to another note", !hand.on("Tie") && app.staticTexts["Said"].exists)
        // Bar 5: too short, its eighths in two pairs.
        hand.tap(bar: 5)
        if app.buttons["Make it fit"].exists { hand.tap("Make it fit") }
        hand.fixed("bar 5 adds up", !state.label.contains("too short") && !app.buttons["Make it fit"].exists)
        hand.draw(5, "right", 3, 4); hand.tap("Separate")
        hand.fixed("eighths in two pairs", hand.on("Separate"))
        hand.draw(5, "right", 3, 6); hand.tap("Join")
        hand.fixed("four eighths under one beam", hand.on("Join"))
        // Small notes.
        hand.tap(1, "right", 2); hand.tap("Short grace note")
        hand.fixed("a small note with its stroke", hand.on("Short grace note"))
        hand.tap(1, "right", 2); hand.tap("Stroke at all small notes")
        hand.fixed("all small notes with their stroke", hand.on("Short grace note"))
        // Signs before a note, on and off.
        hand.tap(3, "right", 3)
        hand.tap("Natural")
        hand.fixed("natural sign", hand.on("Natural"))
        hand.tap(3, "right", 3); hand.tap("Natural")
        hand.fixed("natural sign away", !hand.on("Natural"))
        hand.tap(3, "right", 3); hand.tap("Sharp")
        hand.fixed("sharp", hand.on("Sharp"))
        hand.tap(3, "right", 3); hand.tap("Sharp")
        hand.fixed("sharp away", !hand.on("Sharp"))
        // Loudness, touch, fingers, words.
        hand.tap(2, "right", 1); hand.open("Loudness"); hand.tap("mf")
        hand.fixed("mf", hand.on("mf"))
        hand.tap(2, "right", 2); hand.tap("Softer"); hand.tap(2, "right", 7)
        hand.fixed("softer", !hand.here("Softer").isEmpty)
        hand.uncovered("several signs")
        hand.tap(3, "right", 1); hand.tap("Louder"); hand.tap(3, "right", 6)
        hand.fixed("louder", !hand.here("Louder").isEmpty)
        hand.tap(4, "right", 1); hand.open("Touch"); hand.tap("Accent")
        hand.fixed("accent", hand.on("Accent"))
        hand.tap(4, "right", 2); hand.open("Fingers"); hand.tap("Finger 4")
        hand.fixed("a finger", app.staticTexts["Said"].exists)
        hand.tap(17, "right", 1); hand.open("Words"); hand.tap("dolce")
        hand.fixed("dolce", hand.on("dolce") || !hand.here("“dolce”").isEmpty)
        // Words that no button has.
        hand.tap(21, "right", 1); hand.tap("Words of your own")
        app.typeText("poco cresc.")
        hand.tap("Write")
        hand.fixed("poco cresc.", !hand.here("“poco cresc.”").isEmpty)
        // Bars.
        hand.tap(bar: 9); if !hand.on("Repeat begins") { hand.tap("Repeat begins") }
        hand.fixed("repeat begins", hand.on("Repeat begins"))
        hand.tap(bar: 24); if !hand.on("Repeat ends") { hand.tap("Repeat ends") }
        hand.fixed("repeat ends", hand.on("Repeat ends"))
        // A whole block with one tap: draw over its bars, then the button.
        hand.tap(bar: 9); hand.draw(bars: 9, to: 11); hand.tap("Repeat these bars")
        hand.fixed("a block repeated", hand.on("Repeat these bars") && hand.on("Repeat begins") && hand.on("Repeat ends") && state.label == "Bars 9 to 11")
        undo.tap()
        hand.tap(bar: 28); if !hand.on("Final bar line") { hand.tap("Final bar line") }
        hand.fixed("final bar line", hand.on("Final bar line"))
        hand.tap(bar: 1); hand.tap("Tempo word")
        app.typeText("Moderato")
        hand.tap("Write")
        hand.fixed("Moderato", !hand.here("“Moderato”").isEmpty)
        hand.tap(bar: 25); hand.tap("Name of a movement")
        app.typeText("Romanze")
        hand.tap("Write")
        hand.fixed("name of a movement", !hand.here("“Romanze”").isEmpty)
        // A length, and a note's place.
        hand.tap(27, "right", 1); hand.open("Notes"); hand.tap("Quarter")
        hand.fixed("another length", hand.on("Quarter"))
        undo.tap()
        hand.tap(3, "right", 1)
        // By its height against a note beside it: 30 points are an octave on some pages, and the letter stays.
        func above() -> Double { hand.height(3, "right", 3, isSeen: false) - hand.height(3, "right", 1, isSeen: false) }
        let old = above()
        hand.lift(3, "right", 1, 30)
        sleep(1)
        let new = above()
        print("LIFTED \(old) to \(new)")
        hand.fixed("a note dragged up", new > old + 15 && hand.here("Slur").count == 1)
        undo.tap()
        hand.tap(bar: 24); hand.tap("Double bar line")
        hand.fixed("double bar line", hand.on("Double bar line"))
        undo.tap()
        // A place beside the notes is the bar.
        hand.tapBeside(3)
        hand.fixed("a tap beside the notes", state.label == "Bar 3")
        XCTAssertTrue(app.buttons["Repeat begins"].exists, "the signs of a bar stand in the row")
        // A finger that comes down on a note and moves on scrolls: nothing is chosen, nothing changes.
        let chosen = state.label, before = hand.height(3, "right", 1)
        hand.scroll(from: 3, "right", 1)
        let after = hand.height(3, "right", 1, isSeen: false)
        print("SCROLLED \(before) to \(after)")
        XCTAssertTrue(after < before - 60, "a plain drag scrolls: \(before) to \(after)")
        XCTAssertEqual(state.label, chosen, "and chooses nothing")
        // One Undo for each step.
        hand.tap(4, "right", 1); hand.tap("Slur"); hand.tap(4, "right", 5)
        hand.tap("Undo")
        XCTAssertTrue(hand.here("Slur A–B").isEmpty, "\(hand.here("Slur"))")
        hand.begin()
        // Each correction stands in the log, with what was there and what came.
        print("LOGGED \(hand.logged.count) of \(hand.corrections)")
        XCTAssertEqual(hand.logged.count, hand.corrections, "every correction is in the log")
        // What was confirmed is there when the piece is opened again.
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        sleep(2)
        shot("the piece")
        app.swipeUp(velocity: 600)
        sleep(1)
        shot("the piece, further down")
        // From bar 6 to a later one: all of them stay chosen when the notes are opened, and are seen.
        for _ in 0..<3 { app.scrollViews.firstMatch.swipeDown(velocity: .fast) }
        sleep(1)
        choose(6, to: 8)
        shot("bars chosen in the piece")
        app.buttons["Change notes"].tap()
        XCTAssertTrue(state.waitForExistence(timeout: 15))
        sleep(3)
        print("OPENED \(state.label)")
        shot("opened at these bars")
        XCTAssertEqual(state.label, "Bars 6 to 8")
    }

    /// The same on both pages of the piece: what the first one has none of.
    private func correctWhole(_ way: UIDeviceOrientation = .portrait) throws {
        stored()
        XCUIDevice.shared.orientation = way
        sleep(2)
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '77 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the two pieces are not there")
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        sleep(3)
        // From one bar to another: all of them stay chosen in the editor.
        choose(9, to: 12)
        shot("bars chosen in the whole piece")
        app.buttons["Change notes"].tap()
        continueAfterFailure = true
        let hand = Corrections(self), state = hand.state, undo = hand.undo
        XCTAssertTrue(state.waitForExistence(timeout: 20))
        sleep(4)
        print("OPENED \(state.label)")
        shot("opened at several bars")
        XCTAssertEqual(state.label, "Bars 9 to 12")
        // A natural sign that stands there, away and back.
        hand.tap(5, "left", 6)
        XCTAssertTrue(hand.on("Natural"), "the natural sign that stands there is lit")
        hand.tap("Natural")
        hand.fixed("the natural sign that was read, away", !hand.on("Natural"))
        undo.tap()
        // The end of the first movement and the name of the second.
        hand.tap(bar: 34); hand.tap("Final bar line")
        hand.fixed("final bar line of the first movement", hand.on("Final bar line"))
        hand.tap(bar: 35); hand.tap("Name of a movement")
        app.typeText("Romanze")
        hand.tap("Write")
        hand.fixed("the second movement by its name", hand.here("“Romanze”").count == 1 && state.label == "Bar 35")
        hand.tap(bar: 43); hand.tap("Repeat ends")
        hand.fixed("repeat ends in the second movement", hand.on("Repeat ends"))
        hand.tap(bar: 44); hand.tap("Repeat begins")
        hand.fixed("repeat begins after it", hand.on("Repeat begins") && !state.label.contains("too short"))
        // Every slur over a bar, by its name.
        hand.tap(bar: 45)
        let slurs = hand.here("Slur")
        if let long = slurs.first { hand.tap(long); hand.fixed("a slur over the bar away: \(long)", hand.here("Slur") == Array(slurs.dropFirst())) }
        // An eighth that was read as another length.
        hand.tap(46, "right", 2); hand.tap("Half")
        hand.fixed("an eighth as a half note", hand.on("Half"))
        hand.tap(46, "right", 2); hand.tap("Eighth")
        hand.fixed("and as an eighth again", hand.on("Eighth"))
        // The rolled chords stand there: away and back.
        hand.tap(53, "left", 1)
        XCTAssertTrue(hand.on("Rolled chord"), "the rolled chord that stands there is lit")
        hand.tap("Rolled chord")
        hand.fixed("rolled chord away", !hand.on("Rolled chord"))
        hand.tap(53, "left", 1); hand.tap("Rolled chord")
        hand.fixed("rolled chord", hand.on("Rolled chord"))
        // Two small notes under one beam.
        hand.draw(67, "right", 3, 4); hand.tap("Short grace note")
        hand.fixed("two small notes", hand.on("Short grace note"))
        // What has no button of its own is typed; the return key ends it.
        hand.tap(49, "right", 1); hand.open("Loudness"); hand.tap("Other loudness")
        app.typeText("mfp\n")
        hand.fixed("a loudness that is typed", hand.here("mfp").count == 1)
        hand.tap(bar: 52); hand.open("Repeats"); hand.tap("Other ending")
        app.typeText("1.-3.\n")
        hand.fixed("an ending for three times", hand.here("Ending 1.-3.").count == 1)
        hand.draw(56, "right", 1, 3); hand.open("Ornaments"); hand.tap("Small notes beside the piece")
        hand.fixed("notes beside the piece", hand.on("Small notes beside the piece"))
        print("LOGGED \(hand.logged.count) of \(hand.corrections)")
        XCTAssertEqual(hand.logged.count, hand.corrections, "every correction is in the log")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 15))
        sleep(3)
        for part in 1...4 {
            shot("the whole piece, part \(part)")
            app.swipeUp(velocity: 500)
            sleep(1)
        }
    }

    /// Bars are chosen in one way in the whole app (BarChoice.swift); here on the page of a piece.
    func testBarChoice() throws {
        stored()
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '77 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the piece is not there")
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(bar(1).waitForExistence(timeout: 20))
        sleep(2)
        let page = app.scrollViews.firstMatch, origin = app.coordinate(withNormalizedOffset: .zero)
        func chosen() -> [Int] { page.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bar ' AND selected == true")).allElementsBoundByIndex.compactMap { Int($0.label.dropFirst(4)) } }
        func middle(_ number: Int) -> XCUICoordinate { bar(number).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }
        func expect(_ what: String, _ range: ClosedRange<Int>?, line: UInt = #line) {
            sleep(1)
            let own = chosen()
            print("CHOICE \(what): \(own)")
            XCTAssertEqual(own, range.map(Array.init) ?? [], what, line: line)
        }
        middle(5).tap()
        expect("a tap", 5...5)
        middle(7).tap()
        expect("a tap on another bar: that one instead", 7...7)
        shot("one bar with its handles")
        middle(7).tap()
        expect("a tap on the chosen one: none", nil)
        // On a note as well: notes are not chosen here.
        bar(6).coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.2)).tap()
        expect("a tap at a note", 6...6)
        middle(6).press(forDuration: 0.6, thenDragTo: middle(11))
        expect("from bar 6 to 11, over the lines", 6...11)
        shot("bars 6 to 11")
        middle(3).tap()
        middle(3).press(forDuration: 0.6, thenDragTo: middle(2))
        expect("backwards", 2...3)
        // The handles: the last one down to bar 8, the first one back to bar 1.
        let last = bar(3).frame, first = bar(2).frame
        origin.withOffset(CGVector(dx: last.maxX, dy: last.maxY + 7)).press(forDuration: 0.1, thenDragTo: middle(8))
        expect("the handle at the end, to bar 8", 2...8)
        origin.withOffset(CGVector(dx: first.minX, dy: first.minY - 7)).press(forDuration: 0.1, thenDragTo: middle(1))
        expect("the handle at the beginning, to bar 1", 1...8)
        // A finger that moves at once scrolls.
        let before = bar(1).frame.minY
        middle(6).press(forDuration: 0.01, thenDragTo: middle(1))
        sleep(1)
        print("CHOICE scrolled \(before) to \(bar(1).exists ? bar(1).frame.minY : -999)")
        XCTAssertTrue(!bar(1).exists || bar(1).frame.minY < before - 60, "a plain drag scrolls")
        page.swipeDown(velocity: .fast)
        expect("and chooses nothing", 1...8)
        // At the edge the page goes on under the finger.
        // The page is higher while several bars are chosen: its edge is where it is then.
        let edge = origin.withOffset(CGVector(dx: page.frame.midX, dy: page.frame.maxY - 25))
        middle(5).tap()
        middle(5).press(forDuration: 0.6, thenDragTo: edge, withVelocity: .default, thenHoldForDuration: 5)
        sleep(1)
        let state = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Bars 5 to '")).firstMatch
        XCTAssertTrue(state.exists, "from bar 5")
        print("CHOICE at the edge: \(state.exists ? state.label : "none"), seen: \(chosen())")
        XCTAssertTrue(state.exists && (Int(state.label.dropFirst(10)) ?? 0) > 24, "the page scrolls on: \(state.label)")
        shot("scrolled on at the edge")
        app.buttons["All bars"].tap()
        expect("none", nil)
        // On its side: a finger that comes down close to the upper edge and goes sideways chooses in its line, and the page stays.
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        let high = page.frame.minY + 25
        func isThere(_ number: Int) -> Bool { bar(number).exists && bar(number).frame.minY < high - 8 && bar(number).frame.maxY > high + 8 }
        func pair() -> Int? { page.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bar '")).allElementsBoundByIndex.compactMap { Int($0.label.dropFirst(4)) }.sorted().first { isThere($0) && isThere($0 + 1) } }
        var own = pair()
        for _ in 0..<10 where own == nil {
            let from = origin.withOffset(CGVector(dx: page.frame.midX, dy: page.frame.midY))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -45)))
            sleep(1)
            own = pair()
        }
        let number = try XCTUnwrap(own, "two bars at the upper edge")
        func place(_ number: Int) -> XCUICoordinate { origin.withOffset(CGVector(dx: bar(number).frame.midX, dy: high)) }
        let height = bar(number).frame.minY
        place(number).press(forDuration: 0.6, thenDragTo: place(number + 1), withVelocity: .default, thenHoldForDuration: 2)
        expect("at the upper edge and sideways", number...number + 1)
        XCTAssertEqual(bar(number).frame.minY, height, accuracy: 2, "the page stays")
        shot("on its side, at the upper edge")
        // Along a line to its end, where the finger is further across than the page is high: the page stays.
        func line(near height: Double) -> [(key: Int, value: CGRect)] {
            var all: [Int: CGRect] = [:]
            func walk(_ one: XCUIElementSnapshot) {
                if one.label.hasPrefix("Bar "), let number = Int(one.label.dropFirst(4)) { all[number] = one.frame }
                one.children.forEach(walk)
            }
            if let now = try? page.snapshot() { walk(now) }
            guard let own = all.values.min(by: { abs($0.midY - height) < abs($1.midY - height) }) else { return [] }
            return all.filter { abs($0.value.midY - own.midY) < 3 }.sorted { $0.key < $1.key }
        }
        func along(_ what: String, _ line: some Collection<(key: Int, value: CGRect)>, to part: Double) throws {
            let line = Array(line), first = try XCTUnwrap(line.first), last = try XCTUnwrap(line.last)
            origin.withOffset(CGVector(dx: first.value.midX, dy: first.value.midY)).press(forDuration: 0.6, thenDragTo: origin.withOffset(CGVector(dx: last.value.midX, dy: last.value.minY + part * last.value.height)), withVelocity: .default, thenHoldForDuration: 2)
            expect(what, first.key...last.key)
            XCTAssertEqual(bar(first.key).frame.minY, first.value.minY, accuracy: 2, "the page stays: \(what)")
            shot("on its side, \(what)")
        }
        try along("along a line to its end", line(near: page.frame.midY), to: 0.5)
        // The handle at the end, back along the line.
        let row = line(near: page.frame.midY)
        if row.count > 2, let end = row.last?.value {
            origin.withOffset(CGVector(dx: end.maxX, dy: end.maxY + 7)).press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: row[1].value.midX, dy: row[1].value.midY)), withVelocity: .default, thenHoldForDuration: 1)
            expect("on its side, the handle at the end", row[0].key...row[1].key)
            XCTAssertEqual(bar(row[0].key).frame.minY, row[0].value.minY, accuracy: 2, "the page stays under the handle")
        }
        // The left hand's staff of the lower line, a little above the edge that scrolls.
        let staff = 0.78, edgeAbove = min(70, page.frame.height / 10)
        func low() -> [(key: Int, value: CGRect)] { line(near: page.frame.maxY - 100) }
        func room() -> Double { low().first.map { page.frame.maxY - $0.value.minY - staff * $0.value.height } ?? 0 }
        for _ in 0..<10 {
            let way = edgeAbove + 13 - room()
            guard abs(way) > 9 else { break }
            let from = origin.withOffset(CGVector(dx: page.frame.midX, dy: page.frame.midY))
            // The page follows after the first ten points.
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -way - (way > 0 ? 10 : -10))), withVelocity: .slow, thenHoldForDuration: 0.3)
            sleep(1)
        }
        print("CHOICE the left hand stands \(room()) above the edge, which scrolls from \(edgeAbove)")
        XCTAssertEqual(room(), edgeAbove + 13, accuracy: 9, "the lower line stands near the edge")
        try along("to the left hand of the lower line", low(), to: staff)
        // Turned the other way; there at the lower edge the page goes on, as upright.
        XCUIDevice.shared.orientation = .landscapeRight
        sleep(3)
        page.swipeDown(velocity: .fast)
        sleep(2)
        try along("the other way round, along a line", line(near: page.frame.midY).suffix(2), to: 0.5)
        let from = try XCTUnwrap(line(near: page.frame.midY).first), lowest = line(near: page.frame.maxY).last?.key ?? 77
        origin.withOffset(CGVector(dx: from.value.midX, dy: from.value.midY)).press(forDuration: 0.6, thenDragTo: origin.withOffset(CGVector(dx: page.frame.midX, dy: page.frame.maxY - 12)), withVelocity: .default, thenHoldForDuration: 4)
        sleep(1)
        let further = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Bars \(from.key) to '")).firstMatch, end = further.exists ? Int(further.label.split(separator: " ").last ?? "") ?? 0 : 0
        print("CHOICE on its side at the lower edge: \(from.key) to \(end), seen before to \(lowest)")
        XCTAssertTrue(end > lowest, "the page goes on at the lower edge on its side: \(end)")
        shot("on its side, gone on at the lower edge")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A page from the photo library that is corrected, confirmed, played and judged like any other piece.
    func testReadPicture() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(8)
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["Photo or screenshot"].tap()
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        sleep(2)
        photo.tap()
        whole()
        graded()
    }

    /// A picture without music: the app says what to do, and the picture, what the reader wrote and each step lie beside the log, for the time when somebody asks why.
    func testFailedPhoto() throws {
        step("add A")
        see("Connected")
        step("no music")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["Photo or screenshot"].tap()
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        sleep(2)
        photo.tap()
        whole()
        let said = app.alerts["The picture was not read"]
        XCTAssertTrue(said.waitForExistence(timeout: 400))
        shot("not read")
        print("SAID \(said.staticTexts.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(said.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Take each page by itself'")).firstMatch.exists, "what to do")
        said.buttons["Cancel"].tap()
        step("kept picture")
        // The same page from a file, as two pages. A tap while the page above still goes does not arrive.
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))
        sleep(2)
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'No music'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
        file.tap()
        XCTAssertTrue(app.staticTexts["No notes were found on these pages."].waitForExistence(timeout: 400))
        shot("file not read")
        step("kept file")
        sleep(5)
    }

    /// The same on the way in from Technique: what to do, and the picture with what the reader wrote beside the log.
    func testFailedPhotoTechnique() throws {
        step("add A")
        see("Connected")
        step("no music")
        sleep(8)
        app.buttons["Scales and exercises"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 10), "this copy of the app has no reader")
        photo()
        let said = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Take each page by itself'")).firstMatch
        XCTAssertTrue(said.waitForExistence(timeout: 400), "what to do")
        print("SAID \(said.label)")
        shot("not read")
        step("kept picture")
        sleep(5)
        // It goes on by hand, or back.
        app.buttons["Write them by hand"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20))
        app.buttons["Cancel"].tap()
        if app.buttons["Leave"].waitForExistence(timeout: 3) { app.buttons["Leave"].tap() }
        XCTAssertTrue(said.waitForExistence(timeout: 10), "back at the photo")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Make an exercise from your music"].waitForExistence(timeout: 10))
    }

    /// Why a photo was read as it was stands in the log and beside it: $PICTURE is a page on its side, or a blurred one, at which the app asks first.
    func testPhotoLog() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["Photo or screenshot"].tap()
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        sleep(2)
        photo.tap()
        whole()
        let blurred = app.staticTexts["Page 1 is blurred"], read = app.buttons["Done"]
        for _ in 0..<200 where !blurred.exists && !read.exists { sleep(2) }
        if blurred.exists {
            shot("blurred")
            print("SAID \(app.staticTexts.allElementsBoundByIndex.map(\.label))")
            app.buttons["Read it as it is"].tap()
        }
        XCTAssertTrue(read.waitForExistence(timeout: 600))
        sleep(3)
        shot("read")
        read.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 20))
        step("kept picture")
        sleep(5)
    }

    /// The same with a PDF of two pages in Files, called "Two pages".
    func testReadPDF() throws {
        step("add A")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Two pages'")).firstMatch
        let here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
        // A tap while the folder still opens is lost.
        for _ in 0..<5 where file.exists {
            file.tap()
            _ = file.waitForNonExistence(timeout: 5)
        }
        graded()
    }

    /// A file of 24 heavy pages: the app goes on while their small pictures are drawn, and also when the page closes meanwhile. The log says how long it stood still.
    func testManyPages() throws {
        step("add A")
        see("Connected")
        step("many pages")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        for turn in 1...2 {
            app.buttons["From Files"].tap()
            let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Many pages'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
            if here.waitForExistence(timeout: 20) { here.tap() }
            XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
            file.tap()
            XCTAssertTrue(app.buttons["Page 1"].waitForExistence(timeout: 60), "the small pages")
            if turn == 2 { sleep(20); shot("pages") }
            app.buttons["Cancel"].tap()
            XCTAssertTrue(app.buttons["Page 1"].waitForNonExistence(timeout: 60))
            sleep(3)
            step("standstills \(turn)")
            sleep(3)
        }
    }

    /// Reads, corrects one bar, plays it; then the bar as if it had been read wrong, played as the paper has it, and put right.
    func graded() {
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 400))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        sleep(2)
        shot("read")
        // The first bar of the right hand stands in the bass clef on the page; where it was read so, another sign is put in.
        choose(1)
        app.buttons["Right"].firstMatch.tap()
        app.buttons["Bass clef"].tap()
        XCTAssertTrue(app.staticTexts["Said"].waitForExistence(timeout: 60))
        if app.staticTexts["Said"].exists { print("CORRECTED \(app.staticTexts["Said"].label)") }
        if !app.buttons["Undo"].isEnabled {
            app.buttons["Touch"].tap()
            app.buttons["Tenuto"].tap()
            sleep(1)
            print("CORRECTED Tenuto \(app.buttons["Tenuto"].isSelected)")
        }
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        shot("corrected")
        app.buttons["Done"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        // Bars 1 and 2.
        choose(1, to: 2)
        shot("bars chosen")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right'")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 60))
        print("REPORT \(report.label)")
        shot("graded")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Compare with the page"].waitForExistence(timeout: 10))
        shot("how it went")
        app.buttons["Compare with the page"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any)["Picture"].firstMatch.exists)
        shot("compared")
    }

    /// A bar that was read wrong and not noticed: the left hand of the first bar stands a step too high, and the keys of the paper are played.
    func testReadWrong() throws {
        step("add A")
        see("Connected")
        step("still")
        step("picture")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["Photo or screenshot"].tap()
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        sleep(2)
        photo.tap()
        whole()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 400))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        choose(1)
        app.buttons["Left"].firstMatch.tap()
        app.buttons["Higher"].tap()
        sleep(1)
        shot("read wrong")
        app.buttons["Done"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        choose(1)
        app.buttons["Left"].firstMatch.tap()
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        sleep(4)
        // As on paper: the app waits for the keys that it read.
        step("keys 44 49")
        sleep(3)
        shot("played as on paper")
        print("AS ON PAPER \(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(12))")
        step("keys 46 51")
        sleep(4)
        shot("as it was read")
        print("AS READ \(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(12))")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Compare with the page"].waitForExistence(timeout: 10))
        sleep(1)
        shot("after it")
        app.buttons["Compare with the page"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        app.buttons["Left"].firstMatch.tap()
        app.buttons["Lower"].tap()
        sleep(1)
        shot("put right")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        sleep(2)
        shot("the bar begins anew")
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

    /// Whoever cannot play a new exercise in C gets no other key: nothing is played, and only C stands on the page.
    func testOneKeyFirst() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(#"{"technique":{"practice":"Off"}}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["silent", "add A"] { step(name) }
        see("Connected")
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        let keys = stepper("as it goes, Keys a day")
        for _ in 0..<16 where !keys.isHittable { app.swipeUp(velocity: 500) }
        XCTAssertTrue(keys.exists)
        shot("settings")
        app.buttons["Done"].tap()
        step("pedal")
        var seen: Set<String> = []
        for part in 0..<8 {
            seen.formUnion(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'quarter notes a minute'")).allElementsBoundByIndex.map { $0.label.components(separatedBy: "\n")[0] })
            if part % 3 == 0 { shot("part \(part)") }
            sleep(10)
        }
        XCTAssertEqual(seen, ["C major, five fingers in one place"])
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
        let first = stepper("60 quarter notes a minute")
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
        find(stepper("65 quarter notes a minute"))
        XCTAssertTrue(stepper("65 quarter notes a minute").exists)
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
        write("Bb7#9")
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
        XCTAssertTrue(below("At least 2, 4, 8, 16, 32 other questions between. The last one on another day."))
        pages("chords", 2)
        set("7 right in a row, Known after", 0, 5)
        XCTAssertTrue(stepper("2 right in a row, Known after").waitForExistence(timeout: 3))
        flip("The last one on another day")
        XCTAssertTrue(below("At least 2 other questions between."))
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
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        shot("sight reading")
        app.buttons["Settings"].tap()
        XCTAssertTrue(stepper("80%, Easier below").waitForExistence(timeout: 5))
        stepper("80%, Easier below").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("81%, Easier below").waitForExistence(timeout: 3))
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
        for _ in 0..<40 where !(app.colorWells.firstMatch.exists && app.colorWells.firstMatch.isHittable) { app.swipeUp(velocity: 500) }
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
        sleep(1)
        // The colours stand in the middle of a long page, the button at its end; each is there only near what the page shows.
        for _ in 0..<40 where !app.colorWells.firstMatch.exists { app.swipeUp(velocity: 500) }
        XCTAssertTrue(right().contains("blue"), right())
        for _ in 0..<30 where !(app.buttons["Default values"].exists && app.buttons["Default values"].isHittable) { app.swipeUp(velocity: 800) }
        reset("Default values")
        sleep(1)
        for _ in 0..<20 where !app.colorWells.firstMatch.exists { app.swipeDown(velocity: 400) }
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
            // Below the switches; a row is there once the page has been scrolled to it.
            let first = stepper("10 minutes a day, Sight reading")
            for _ in 0..<10 where !(first.exists && first.isHittable) { app.swipeUp(velocity: 300) }
            first.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(stepper("5 minutes a day, Sight reading").waitForExistence(timeout: 3))
            stepper("5 minutes a day, Sight reading").buttons.element(boundBy: 0).tap()
            XCTAssertTrue(stepper("no target, Sight reading").waitForExistence(timeout: 3))
            let target = stepper("10 minutes a day, Chord notation")
            for _ in 0..<8 where !(target.exists && target.isHittable) { app.swipeUp(velocity: 300) }
            target.buttons.element(boundBy: 0).tap()
            shot("targets")
            app.navigationBars["Home screen and daily targets"].buttons.firstMatch.tap()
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
        // The trainings stand below the chart and the numbers, by their cards.
        let own = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notes and chords by ear: '")).firstMatch
        for _ in 0..<10 where !(own.exists && own.isHittable) { app.swipeUp(velocity: 400) }
        own.tap()
        sleep(2)
        shot("one training")
        // The heading stands in capitals.
        let errors = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Most errors, all time'")).firstMatch
        for _ in 0..<8 where !errors.exists { app.swipeUp(velocity: 400) }
        XCTAssertTrue(errors.waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        app.swipeUp()
        sleep(1)
        shot("statistics, below")
        app.terminate()
        outside("all history")
        app.launch()
        see("Connected")
        XCTAssertEqual(label("7 days Scales and exercises"), "7 days Scales and exercises: 38 min")
        /// However much stands above them, each training can be tapped.
        func reach(_ way: String) {
            for name in ["Sight reading", "Leaving notes out", "Rhythm", "Fingering", "Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes", "Scales and exercises", "Chord notation", "Progressions", "Lead sheets", "Keys, intervals, analysis", "Learn a piece", "Improvisation"] {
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
        for others in [["solo", "others", "mistakes", "notes", "byEar", "shift", "chords", "harmony", "leads", "transposing", "keys", "spare", "rhythm", "fingers", "passages", "performing"], ["solo", "others", "mistakes", "notes", "byEar", "shift", "chords", "harmony", "leads", "transposing", "keys", "spare", "rhythm", "fingers", "passages", "performing", "theory"]] {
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

    /// "Confirm" with an empty last bar in which the cursor stands, or which is chosen: it goes, and the piece opens with all its others. In a photo a bar is written by hand; then "Change notes" adds one and leaves it empty. $PICTURE: a page in 2/4.
    func testConfirm() throws {
        step("add A")
        see("Connected")
        step("picture")
        sleep(8)
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        photo()
        whole()
        if app.buttons["Read it as it is"].waitForExistence(timeout: 15) { app.buttons["Read it as it is"].tap() }
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 400))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        /// The number of the last bar, at the end of the page.
        func last() -> Int {
            for _ in 0..<4 { app.scrollViews.firstMatch.swipeUp(velocity: .fast) }
            sleep(1)
            return app.scrollViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bar '")).allElementsBoundByIndex.compactMap { Int($0.label.dropFirst(4)) }.max() ?? 0
        }
        let read = last()
        XCTAssertGreaterThan(read, 1)
        app.buttons["Bars"].firstMatch.tap()
        app.buttons["Add a bar after it"].tap()
        XCTAssertEqual(last(), read + 1)
        choose(read + 1)
        app.buttons["Keyboard"].tap()
        app.buttons["Keys write on"].tap()
        step("keys 60 62")
        XCTAssertTrue(app.staticTexts["Bar \(read + 2), press the next notes"].waitForExistence(timeout: 10), app.staticTexts["State"].label)
        shot("a bar written by hand")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 15), "the app is still there")
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " \(read + 1) bars")).firstMatch
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        print("PIECE \(piece.label)")
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        XCTAssertEqual(last(), read + 1, "all its bars")
        shot("the piece")
        // One more, left empty and chosen.
        app.buttons["Change notes"].tap()
        XCTAssertTrue(app.buttons["Bars"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(last(), read + 1)
        app.buttons["Bars"].firstMatch.tap()
        app.buttons["Add a bar after it"].tap()
        XCTAssertEqual(last(), read + 2)
        choose(read + 2)
        shot("an empty bar chosen")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 15), "the app is still there")
        XCTAssertTrue(line(1).waitForExistence(timeout: 20) || line(2).exists)
        XCTAssertEqual(last(), read + 1, "all its bars, without the empty one")
        shot("the piece again")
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
        app.buttons["Done"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'C · ' AND label ENDSWITH ' bars'")).firstMatch
        for _ in 0..<6 where !piece.isHittable { app.swipeUp(velocity: 400) }
        print("PIECE \(piece.label)")
        piece.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        // The empty bar in which the next note would have come is not kept.
        XCTAssertTrue(bar(3).exists && !bar(4).exists, "three bars")
        choose(3)
        shot("last bar chosen")
        app.buttons["Change notes"].tap()
        XCTAssertTrue(app.buttons["Bars"].waitForExistence(timeout: 10))
        app.buttons["Bars"].tap()
        for number in [3, 2] {
            choose(number)
            app.buttons["Delete the bar"].tap()
            sleep(1)
        }
        shot("two deleted")
        app.buttons["Done"].tap()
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
        /// Further down on the page of the settings.
        func below(_ element: XCUIElement) -> XCUIElement { for _ in 0..<16 where !(element.exists && element.isHittable) { app.swipeUp(velocity: 400) }; return element }
        func begin(_ keyboard: String, _ more: [String] = [], chooses: String? = nil) {
            app.terminate()
            let settings = #"{"tempo":100,"ahead":2,"reading":{"kinds":["Accompaniment"]},"options":{"sings":true}}"#
            app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"] + more
            app.launch()
            for name in ["leave", keyboard, "exact"] { step(name) }
            if let chooses { home { below(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", chooses)).firstMatch).tap() } }
            see("Connected")
            app.buttons["Sight reading"].tap()
            step("pedal")
            sleep(12)
            step("pedal")
            sleep(2)
        }
        begin("add A")
        // From the music over the page before it to the first page.
        for _ in 0..<2 { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
        home {
            XCTAssertTrue(below(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Metronome from the piano'")).firstMatch).exists)
            shot("the switch")
        }
        begin("add A", ["-clicksOnKeyboard", "NO"])
        begin("add B", chooses: "Piano-B")
    }

    /// In the check-up of each training there is a way out of guessing: the next question comes, and soon the check-up is over.
    func testDontKnowQuestions() { dontKnow(["notes", "byEar", "shift", "chords", "theory", "mistakes"]) }
    func testDontKnowReading() { dontKnow(["keys", "spare", "transposing", "rhythm", "fingers", "technique"]) }
    func testDontKnowHarmony() { dontKnow(["harmony", "leads", "solo", "others"]) }

    private func dontKnow(_ trainings: Set<String>) {
        step("silent")
        step("add A")
        see("Connected")
        let all = ["solo": "Improvisation", "others": "Playing with others", "mistakes": "Finding mistakes", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "shift": "Transposing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "harmony": "Progressions", "leads": "Lead sheets", "transposing": "Transposing at sight", "keys": "Sight reading", "spare": "Leaving notes out",
                   "rhythm": "Rhythm", "fingers": "Fingering", "technique": "Scales and exercises"], questions: Set = ["notes", "byEar", "shift", "chords", "theory", "mistakes"]
        for (own, title) in all.sorted(by: { $0.key < $1.key }) where trainings.contains(own) {
            app.terminate()
            let others = (all.keys + ["passages", "performing"]).filter { $0 != own }.map { "\"\($0)\"" }.joined(separator: ",")
            app.launchArguments = ["-checkUp", "YES", "-settings", "<" + Data("{\"heard\":{},\"practiceWithout\":[\(others)]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            see("Connected")
            app.buttons["Automatic practice"].tap()
            XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 5), title)
            app.buttons["Begin now"].tap()
            let button = app.buttons[questions.contains(own) ? "I don’t know" : "I can’t play this"], check = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'check-up'")).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20), title)
            sleep(3)
            shot("\(title) asked")
            button.tap()
            usleep(600_000)
            shot("\(title) passed")
            var taps = 1
            // Two or three kinds that are not known end it; Technique and Sight reading take some more.
            for _ in 0..<60 {
                // A question can be skipped after the check-up, too.
                guard (questions.contains(own) ? check : button).waitForExistence(timeout: 4) else { break }
                if button.isHittable, button.isEnabled { button.tap(); taps += 1 }
                sleep(1)
            }
            print("TAPS \(title) \(taps)")
            XCTAssertFalse(questions.contains(own) ? check.exists : button.exists, "\(title): still a check-up after \(taps)")
            if questions.contains(own) { XCTAssertTrue(button.exists, "\(title): no question can be skipped") }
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
        for title in ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Finding mistakes", "Chord notation", "Keys, intervals, analysis", "Sight reading", "Leaving notes out", "Rhythm", "Fingering", "Scales and exercises", "Progressions", "Lead sheets", "Improvisation"] {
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

    /// Back to the home page, however many pages are open.
    func goHome(line: UInt = #line) {
        for _ in 0..<8 where !app.buttons["Automatic practice"].exists {
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }
        XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5), line: line)
    }

    /// What is said of a take, once it is over.
    func said(_ seconds: Double = 120, line: UInt = #line) -> String {
        let own = app.staticTexts["line"].firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: seconds), "nothing is said of the take", line: line)
        print("SAID \(own.label)")
        return own.label
    }

    /// Upright and on its side.
    func both(_ name: String) {
        shot(name)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("\(name), on its side")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
    }

    /// Takes a short piece out of Repertoire, as somebody does who begins with it.
    func takeUp(_ search: String, _ title: String) throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText(search)
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10))
        piece.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 15))
        app.buttons["Work on it"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        goHome()
    }

    /// Opens a step on the page Performing. `isReady`: whether Start can be tapped.
    func take(_ name: String, isReady: Bool = true, line: UInt = #line) {
        scroll(to: app.buttons[name], line: line)
        app.buttons[name].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5), name, line: line)
        XCTAssertEqual(app.buttons["Start"].isEnabled, isReady, name, line: line)
    }
    /// Chooses a piece on the page of a step.
    func pick(_ title: String, line: UInt = #line) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Piece'")).firstMatch.tap()
        let own = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5), title, line: line)
        own.tap()
        sleep(1)
    }
    /// From what came of a take to the page Performing.
    func back() {
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
    }

    var coldStart: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cold start: '")).firstMatch }

    /// The cold start: it stands on the home page until the first key of the day; one take with a stop in it, what is said of it, no second one that day, and one the next day.
    func testPerforming() throws {
        step("silent")
        step("add A")
        see("Connected")
        XCTAssertFalse(coldStart.exists, "there is no piece yet")
        try takeUp("chopin op 28 no 7", "Prelude in A major")
        XCTAssertTrue(coldStart.waitForExistence(timeout: 5))
        print("CARD \(coldStart.label)")
        both("home with the cold start")
        // Pieces that are not finished: by heart, and several in a row. The app takes none, by hand each can be chosen.
        app.buttons["Performing"].tap()
        take("5. By heart, cold", isReady: false)
        pick("Prelude in A major")
        shot("by heart, a piece that is not finished")
        XCTAssertTrue(app.buttons["Start"].isEnabled, "by heart, a piece that is not finished")
        app.navigationBars.buttons.firstMatch.tap()
        take("6. Several in a row", isReady: false)
        let other = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prelude in A major'")).firstMatch
        scroll(to: other)
        other.tap()
        sleep(1)
        both("several in a row, a piece that is not finished")
        XCTAssertTrue(app.buttons["Start"].isEnabled, "several in a row, a piece that is not finished")
        scroll(to: app.buttons["As suggested"])
        app.buttons["As suggested"].tap()
        XCTAssertFalse(app.buttons["Start"].isEnabled, "as suggested: none")
        goHome()
        // To open it is no take, nor does the pedal begin one.
        coldStart.tap()
        see("The first key begins. From there on to the end, whatever happens.")
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        step("pedal")
        sleep(2)
        for name in ["Pause", "Start", "Continue"] { XCTAssertFalse(app.buttons[name].exists, "\(name) has no place here") }
        XCTAssertFalse(any("%").exists, "nothing is counted")
        both("before the first key")
        let change = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', change'")).firstMatch
        change.tap()
        XCTAssertTrue(app.buttons["By heart: only the title"].waitForExistence(timeout: 5))
        shot("what can be changed")
        app.buttons["By heart: only the title"].tap()
        sleep(1)
        XCTAssertFalse(line(1).exists, "by heart the notes are gone")
        shot("by heart")
        change.tap()
        app.buttons["Show the notes"].tap()
        goHome()
        XCTAssertTrue(coldStart.waitForExistence(timeout: 5), "no key was struck yet")
        step("loud")
        coldStart.tap()
        sleep(6)
        shot("in the middle of it")
        let first = said()
        XCTAssertNotNil(first.range(of: #"^To the end\. One stop in bar \d+, [5-7] seconds, then on\.$"#, options: .regularExpression), first)
        both("what is said of it")
        XCTAssertTrue(app.buttons["Listen"].exists)
        app.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5))
        app.buttons["Stop"].tap()
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Practise bar'")).firstMatch
        XCTAssertTrue(work.exists)
        print("OFFERED \(work.label)")
        step("silent")
        work.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10) || app.buttons["Pause"].exists)
        sleep(2)
        shot("the bars of the slip")
        goHome()
        XCTAssertFalse(coldStart.exists, "one cold start a day")
        shot("home after it")
        // The page of the training: today's one is told, and what comes now is an ordinary take.
        app.buttons["Performing"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", first)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        both("the page")
        app.swipeUp()
        sleep(1)
        shot("the page, below")
        app.swipeDown()
        step("exact")
        step("loud")
        row.tap()
        let second = said()
        XCTAssertEqual(second, "To the end, without a stop.")
        XCTAssertTrue(app.staticTexts["Later that day"].waitForExistence(timeout: 5))
        shot("later that day")
        app.buttons["Done"].tap()
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' · cold'")).count, 1, "only the first one was cold")
        // The page of the cold start later that day: any bars, and Start opens an ordinary take.
        app.swipeDown()
        app.swipeDown()
        take("2. Cold")
        see("Something was played already today. Tomorrow again; now it is an ordinary take.")
        app.buttons["Choose the bars"].tap()
        choose(5, to: 8)
        both("the bars")
        app.buttons["Done"].tap()
        XCTAssertTrue(any("Bars 5 to 8").waitForExistence(timeout: 5))
        both("the cold start later that day")
        step("silent")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label ENDSWITH 'bars 5 to 8, change'")).firstMatch.waitForExistence(timeout: 10))
        sleep(2)
        shot("bars 5 to 8 before the first key")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        step("loud")
        app.buttons["Start"].tap()
        XCTAssertEqual(said(), "To the end of bar 8, without a stop.")
        shot("bars 5 to 8, played")
        back()
        // One take with a piece of one's own.
        take("1. One take")
        pick("Prelude in A major")
        shot("one take, a piece of one's own")
        app.buttons["Start"].tap()
        XCTAssertEqual(said(), "To the end of bar 8, without a stop.")
        XCTAssertFalse(app.buttons["Another one"].exists, "it was chosen")
        XCTAssertTrue(app.buttons["Once more"].exists)
        back()
        // Going on with nothing that happens, and the same step once more.
        take("3. Going on")
        for name in ["The page goes dark", "Somebody coughs"] {
            scroll(to: app.switches[name])
            app.switches[name].switches.firstMatch.tap()
        }
        sleep(1)
        for name in ["The page goes dark", "Somebody coughs"] { XCTAssertEqual(app.switches[name].value as? String, "0", name) }
        shot("nothing happens")
        app.buttons["Start"].tap()
        XCTAssertEqual(said(), "To the end of bar 8, without a stop.")
        XCTAssertFalse(any("anything happened").exists)
        app.buttons["Once more"].tap()
        see("Whatever happens, play on.")
        XCTAssertEqual(said(), "To the end of bar 8, without a stop.")
        shot("once more")
        back()
        // The steps in an order of one's own.
        app.buttons["Settings"].tap()
        scroll(to: app.buttons["Order"])
        app.buttons["Order"].tap()
        XCTAssertTrue(app.buttons["A recital next"].waitForExistence(timeout: 5))
        app.buttons["A recital next"].tap()
        sleep(1)
        shot("the order")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        let recital = app.buttons.matching(NSPredicate(format: "label ENDSWITH '. A recital'")).firstMatch
        XCTAssertTrue(recital.waitForExistence(timeout: 5))
        print("ORDER \(recital.label)")
        XCTAssertNotEqual(recital.label, "8. A recital", "it stands further up")
        both("the way in an order of one's own")
        // Back to what the app takes of the piece.
        take("2. Cold")
        app.buttons["Choose the bars"].tap()
        XCTAssertTrue(app.buttons["As suggested"].waitForExistence(timeout: 5))
        app.buttons["As suggested"].tap()
        XCTAssertTrue(any("The whole piece").waitForExistence(timeout: 5))
        goHome()
        // A day later it is there again, also after a start of the app.
        app.terminate()
        outside("tomorrow")
        app.launch()
        see("Connected")
        XCTAssertTrue(coldStart.waitForExistence(timeout: 5), "the next day")
        coldStart.tap()
        XCTAssertEqual(said(), "To the end, without a stop.")
        XCTAssertTrue(app.staticTexts["Cold"].exists)
        both("the second day")
    }

    /// The other steps by hand: a short piece, a page that goes dark, places to begin at, and the settings; then one in Automatic practice.
    func testPerformingSteps() throws {
        step("silent")
        step("add A")
        see("Connected")
        step("exact")
        try takeUp("chopin op 28 no 7", "Prelude in A major")
        app.buttons["Performing"].tap()
        func begin(_ name: String, line: UInt = #line) {
            step("silent")
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5), name, line: line)
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5), line: line)
            sleep(1)
            shot(name)
            step("loud")
            app.buttons["Start"].tap()
        }
        begin("1. One take")
        sleep(4)
        shot("a short piece")
        XCTAssertEqual(said(), "To the end, without a stop.")
        shot("after the short piece")
        back()
        begin("3. Going on")
        let dark = any("The page is dark")
        XCTAssertTrue(dark.waitForExistence(timeout: 40), "it goes dark")
        both("dark")
        XCTAssertEqual(said(), "To the end, without a stop.")
        XCTAssertTrue(any("you played on").exists)
        shot("after the dark")
        back()
        begin("4. Starting anywhere")
        XCTAssertTrue(any("Begin in ").waitForExistence(timeout: 10))
        shot("a place")
        let places = said(180)
        XCTAssertTrue(places.hasPrefix("4 of 4 places"), places)
        shot("after the places")
        app.buttons["Done"].tap()
        app.buttons["Change the places"].tap()
        sleep(1)
        shot("the places")
        app.navigationBars.buttons["Done"].tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        for name in ["2. Cold", "5. By heart, cold", "6. Several in a row", "7. Listeners", "8. A recital"] {
            if !app.buttons[name].isHittable { app.swipeUp() }
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            sleep(1)
            XCTAssertTrue(app.buttons["Start"].isEnabled, "\(name): the piece was played as a whole")
            shot(name)
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.buttons["Settings"].tap()
        sleep(1)
        shot("settings")
        app.swipeUp()
        sleep(1)
        shot("settings, below")
        app.buttons["Done"].tap()
        // By itself in Automatic practice.
        step("silent")
        app.terminate()
        let others = ["solo", "mistakes", "notes", "byEar", "shift", "chords", "theory", "harmony", "leads", "transposing", "keys", "spare", "rhythm", "technique", "passages"].map { "\"\($0)\"" }.joined(separator: ",")
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data("{\"practiceWithout\":[\(others)]}".utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        see("Connected")
        step("loud")
        app.buttons["Automatic practice"].tap()
        if app.buttons["Begin now"].waitForExistence(timeout: 5) { shot("announced"); app.buttons["Begin now"].tap() }
        sleep(4)
        shot("in Automatic practice")
        XCTAssertFalse(said().isEmpty)
        XCTAssertTrue(app.buttons["Go on"].exists)
        shot("in Automatic practice, after it")
    }

    /// Each training by itself in Automatic practice, from its first check-up on: it comes up and begins.
    func testEveryBlock() {
        step("silent")
        step("add A")
        see("Connected")
        let all = ["solo": "Improvisation", "others": "Playing with others", "mistakes": "Finding mistakes", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "shift": "Transposing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "harmony": "Progressions", "leads": "Lead sheets", "transposing": "Transposing at sight", "keys": "Sight reading", "spare": "Leaving notes out", "rhythm": "Rhythm", "fingers": "Fingering", "technique": "Scales and exercises"]
        for (own, title) in all.sorted(by: { $0.key > $1.key }) {
            app.terminate()
            let others = (all.keys + ["passages", "performing"]).filter { $0 != own }.map { "\"\($0)\"" }.joined(separator: ",")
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
            for _ in 0..<12 where !stepper("5 min, An area has its turn for at most").isHittable { app.swipeUp(velocity: 400) }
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
            let names = ["Notes and chords by ear", "Playing by ear", "Transposing by ear", "Keys, intervals, analysis", "Chord notation", "Progressions", "Lead sheets", "Sight reading", "Leaving notes out", "Rhythm", "Fingering", "Scales and exercises", "Learn a piece", "Improvisation"]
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
        for _ in 0..<12 where !(stepper("1 in a row").exists && stepper("1 in a row").isHittable) { app.swipeUp(velocity: 400) }
        stepper("1 in a row").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("2 in a row").waitForExistence(timeout: 3))
        for _ in 0..<5 { app.swipeDown(velocity: .fast) }
        XCTAssertEqual(standing("Learning ").map { String($0.suffix(6)) }, ["0 of 4", "0 of 4"])
        shot("after the session, top")
        step("pedal")
        XCTAssertTrue(begun)
        let pair = captions().map { $0.components(separatedBy: " · ")[0] }
        XCTAssertGreaterThanOrEqual(pair.count, 2)
        XCTAssertEqual(Set(pair.prefix(2)).count, 1)
    }
}

/// The hand that corrects a page: it finds a note by its bar, hand and number, and counts its taps. Scrolling is none.
final class Corrections {
    let test: UITests, app: XCUIApplication
    private(set) var taps = 0
    private var isLost = false
    private var bar = 1
    /// Where the last one found stands. A coordinate's `screenPoint` has x and y changed over with the iPad on its side.
    private var spot = CGPoint.zero
    var state: XCUIElement { app.staticTexts["State"] }
    var undo: XCUIElement { app.buttons["Undo"] }
    private var page: XCUIElement { app.scrollViews.firstMatch }

    init(_ test: UITests) { (self.test, app) = (test, test.app) }

    /// Below the notes no button lies on another one or beyond the edge, as far as its row shows it.
    func uncovered(_ what: String, line: UInt = #line) {
        let edge = app.frame, top = page.frame.maxY, kinds: Set<XCUIElement.ElementType> = [.button, .switch, .toggle, .segmentedControl, .popUpButton, .menuButton]
        var all: [(name: String, frame: CGRect, path: [Int])] = [], odd: [String] = []
        func walk(_ one: XCUIElementSnapshot, _ path: [Int], _ room: CGRect) {
            let room = one.elementType == .scrollView ? room.intersection(one.frame) : room, frame = one.frame.intersection(room)
            if kinds.contains(one.elementType), !frame.isNull, frame.width > 8, frame.height > 8, frame.midY > top { all.append((one.label, frame, path)) }
            for (number, child) in one.children.enumerated() { walk(child, path + [number], room) }
        }
        guard let now = try? app.snapshot() else { return XCTFail("no look at the page", line: line) }
        walk(now, [], .infinite)
        for (number, one) in all.enumerated() {
            if one.frame.minX < edge.minX - 1 || one.frame.maxX > edge.maxX + 1 { odd.append("\(one.name) hangs over the edge") }
            for other in all[(number + 1)...] where !other.path.starts(with: one.path) && !one.path.starts(with: other.path) {
                let both = one.frame.intersection(other.frame)
                if !both.isNull, both.width > 3, both.height > 3 { odd.append("“\(one.name)” and “\(other.name)” cover each other") }
            }
        }
        print("UNCOVERED \(what): \(all.count) buttons, \(odd)")
        test.shot("the buttons, \(what)")
        XCTAssertTrue(all.count > 20 && odd.isEmpty, "\(what): \(odd)", line: line)
    }

    /// What came before is no part of the next correction.
    func begin() { (taps, seen) = (0, lines.count) }

    /// The app's own log of today: on a simulator it lies beside the folder of the tests.
    private(set) var logged: [String] = [], corrections = 0
    private var seen = 0
    private var lines: [String] {
        let all = FileManager.default, root = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        let logs = ((try? all.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).flatMap { (try? all.contentsOfDirectory(at: $0.appending(path: "Library/Logs"), includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] }.filter { $0.pathExtension == "log" }
        func time(_ file: URL) -> Date { (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        return logs.max { time($0) < time($1) }.flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.components(separatedBy: "\n").filter { $0.contains(" editor ") } ?? []
    }
    /// Where a note or a number stands, looked up in one go: a query for each would ask the app for every note of the page. Scrolling is no tap.
    func find(_ text: String, _ number: Int, line: UInt) -> XCUICoordinate {
        func search(_ own: XCUIElementSnapshot) -> CGRect? {
            if own.label == text || text.hasPrefix(",") && own.label.hasSuffix(text) { return own.frame }
            for child in own.children { if let frame = search(child) { return frame } }
            return nil
        }
        let area = page.frame, origin = app.coordinate(withNormalizedOffset: .zero)
        for turn in 0..<90 {
            let frame = (try? page.snapshot()).flatMap(search)
            if let frame, frame.midY > area.minY + 50, frame.midY < area.maxY - 50 {
                (bar, spot) = (number, CGPoint(x: frame.midX, y: frame.midY))
                return origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            }
            let isDown = frame.map { $0.midY > area.midY } ?? (turn < 45 ? number >= bar : number < bar)
            // Not each time at the same place: a handle or the chosen note may stand there.
            let x = area.minX + [0.98, 0.55, 0.3][turn % 3] * area.width
            origin.withOffset(CGVector(dx: x, dy: area.minY + (isDown ? 0.7 : 0.3) * area.height)).press(forDuration: 0.01, thenDragTo: origin.withOffset(CGVector(dx: x, dy: area.minY + (isDown ? 0.4 : 0.6) * area.height)))
            usleep(500_000)
        }
        isLost = true
        XCTFail("not on the page: \(text)", line: line)
        return origin
    }
    func note(_ number: Int, _ hand: String, _ index: Int, line: UInt = #line) -> XCUICoordinate { find(", bar \(number), \(hand) hand, \(index)", number, line: line) }
    func tap(_ number: Int, _ hand: String, _ index: Int, line: UInt = #line) { note(number, hand, index, line: line).tap(); taps += 1; usleep(500_000) }
    func tap(bar number: Int, line: UInt = #line) { find("Bar \(number)", number, line: line).tap(); taps += 1; usleep(500_000) }
    func tap(_ name: String, line: UInt = #line) {
        // A switch in the form of a button is of another kind.
        let button = app.buttons[name].firstMatch, own = button.waitForExistence(timeout: 2) ? button : app.descendants(matching: .any)[name].firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5), "no button \(name)", line: line)
        own.tap()
        taps += 1
        usleep(500_000)
    }
    func open(_ group: String) { if !app.buttons[group].firstMatch.isSelected { tap(group) } }
    /// The finger rests on the first note and goes to the last.
    func draw(_ number: Int, _ hand: String, _ first: Int, _ last: Int, to other: Int? = nil) {
        let from = note(number, hand, first), to = note(other ?? number, hand, last)
        from.press(forDuration: 0.6, thenDragTo: to)
        taps += 1
        usleep(500_000)
    }
    /// The free place in a bar between its two staves, in the middle between the first notes of both hands.
    func tapBeside(_ number: Int) {
        _ = (note(number, "right", 1), note(number, "left", 1))
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.x, dy: (height(number, "right", 1, isSeen: false) + spot.y) / 2)).tap()
        taps += 1
        usleep(500_000)
    }
    /// Where a note stands on the screen; `isSeen`: after it was scrolled to.
    func height(_ number: Int, _ hand: String, _ index: Int, isSeen: Bool = true) -> Double {
        if isSeen { return (note(number, hand, index), spot.y).1 }
        let text = ", bar \(number), \(hand) hand, \(index)"
        func search(_ own: XCUIElementSnapshot) -> Double? { own.label.hasSuffix(text) ? own.frame.midY : own.children.lazy.compactMap { search($0) }.first }
        return (try? page.snapshot()).flatMap(search) ?? -.infinity
    }
    func scroll(from number: Int, _ hand: String, _ index: Int) {
        let way = min(260, 0.5 * page.frame.height)
        let from = note(number, hand, index)
        from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -way)))
        sleep(1)
    }
    /// The chosen note goes up under the finger.
    func lift(_ number: Int, _ hand: String, _ index: Int, _ height: Double) {
        let from = note(number, hand, index)
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -height)))
        taps += 1
    }
    /// All bars from the chosen one to another.
    func draw(bars first: Int, to last: Int, line: UInt = #line) {
        find("Bar \(first)", first, line: line).press(forDuration: 0.6, thenDragTo: find("Bar \(last)", last, line: line))
        taps += 1
        usleep(500_000)
    }
    func here(_ start: String) -> [String] { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Take away: \(start)")).allElementsBoundByIndex.map(\.label) }
    func fixed(_ what: String, _ isRight: Bool, line: UInt = #line) {
        // A tap that found no place says nothing of what is there.
        let isRight = isRight && !isLost
        isLost = false
        print("TAPS \(taps) \(isRight ? "" : "WRONG ")\(what) | \(state.label) | \(here(""))")
        test.shot(what)
        corrections += 1
        let all = lines, new = all.dropFirst(seen).filter { $0.contains("→") || $0.contains(": + ") || $0.contains(": - ") || $0.contains("+ slur") || $0.contains("- slur") || $0.contains(" did nothing, ") }
        seen = all.count
        if let last = new.last { logged.append(last); print("LOG \(last)") } else { print("LOG missing for \(what)") }
        XCTAssertTrue(isRight, "\(what): \(state.label) \(here(""))", line: line)
        XCTAssertLessThanOrEqual(taps, 3, what, line: line)
        taps = 0
    }
    func on(_ name: String) -> Bool { app.buttons[name].firstMatch.isSelected }
}
