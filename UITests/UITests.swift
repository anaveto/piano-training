import XCTest

/// Run with tools/test.sh, which plays the part of the keyboard. The steps print "STEP name" for it.
final class UITests: XCTestCase {
    let app = XCUIApplication()
    var training: XCUIElement { app.buttons["Notes and chords by ear"] }

    override func setUp() {
        XCUIDevice.shared.orientation = .portrait
        continueAfterFailure = false
        // The common ways begin with settings of their own (Ways.swift).
        if name.contains("testWay") { return }
        // Every training would begin with one (testSkills).
        if !name.contains("testSkills") { app.launchArguments = ["-checkUp", "NO"] }
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
    }

    /// It has begun. The count itself is over while a search through a full page still runs, and that search holds up the app.
    var begun: Bool { app.buttons["Pause"].waitForExistence(timeout: 60) }
    /// Which pedal starts and pauses: before the start and in every pause.
    var sign: String { "Press the middle pedal to start. Press it again to pause." }

    func step(_ name: String) {
        if name == "picture" || name == "no music" { pictured = Date.now }
        print("STEP \(name)"); fflush(stdout)
    }
    /// When this test put its picture into the photo library, where those of the tests before stand, too.
    var pictured = Date.now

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

    /// The same of a text that goes on.
    func see(beginning text: String, _ seconds: Double = 15, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch.waitForExistence(timeout: seconds), "not seen: \(text)", line: line)
    }

    /// Whether a text stands further down on a long page, whose rows are there only near what it shows; the page goes back as far
    /// as it came, and no further: at its top a swipe down would close it.
    func below(_ text: String) -> Bool {
        sleep(1)
        var swipes = 0
        while swipes < 10, !app.staticTexts[text].exists { app.swipeUp(velocity: 400); swipes += 1 }
        defer { for _ in 0..<swipes { app.swipeDown(velocity: 400) }; settled(1) }
        return app.staticTexts[text].exists
    }

    /// Waits until the page stands still after a tap, a swipe or a turn, so many seconds at the longest. What waits for the piano, for music or for a sound takes `sleep`.
    func settled(_ most: Double) {
        let end = Date.now + most
        func picture() -> Data { RunLoop.current.run(until: .now + 0.15); return XCUIScreen.main.screenshot().pngRepresentation }
        // What a tap opens begins to move a moment later: two equal pictures are not enough.
        var last = picture(), since = Date.now
        while Date.now < end {
            let now = picture()
            if now != last { (last, since) = (now, .now) } else if Date.now.timeIntervalSince(since) > 0.6 { return }
        }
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
        for _ in 0..<8 { if element.waitForExistence(timeout: 1) && element.isHittable { break }; app.swipeUp(velocity: 500) }
        XCTAssertTrue(element.exists, "not reached: \(element)", line: line)
    }

    /// The page drawn down with a finger that begins in the list: a swipe over the whole app begins at its upper edge, where iPadOS 27 takes the window along.
    func pullDown() { func at(_ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y)) }; at(0.45).press(forDuration: 0.01, thenDragTo: at(0.9), withVelocity: 800, thenHoldForDuration: 0) }

    /// Back to where the page of the repertoire begins.
    func backUp(line: UInt = #line) {
        let first = title("Next pieces")
        for _ in 0..<8 { if first.exists && first.isHittable { break }; pullDown() }
        XCTAssertTrue(first.waitForExistence(timeout: 5), line: line)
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

    func stepper(_ start: String) -> XCUIElement { app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    /// The value of a setting with a stepper: it is read with the name of the setting.
    func stands(_ value: String, line: UInt = #line) { XCTAssertTrue(stepper(value).waitForExistence(timeout: 15), "not seen: \(value)", line: line) }

    func home(_ change: () -> Void) {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        settled(1)
        change()
        app.buttons["Done"].tap()
        settled(1)
    }

    /// A page of the menu, opened from the one above it, and back.
    func page(_ name: String, _ change: () -> Void) {
        lead(to: name)
        change()
        app.navigationBars[name].buttons.firstMatch.tap()
        sleep(1)
    }

    /// To a page of the menu; the links to the shared ones stand at the end of the page of a training.
    func lead(to name: String, line: UInt = #line) {
        let row = app.buttons[name].firstMatch
        for _ in 0..<40 { if row.exists && row.isHittable { break }; app.swipeUp(velocity: 600) }
        row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5), name, line: line)
        // A tap while the page is still coming is lost.
        settled(1)
    }

    /// Where the sound comes from and how loud, in the menu of the home page.
    func sound(_ change: () -> Void) { home { page("Sound and keyboard", change) } }

    func play(_ output: String) { sound { app.buttons[output].tap() } }

    var sheet: XCUIElement { app.descendants(matching: .any)["Sheet music"].firstMatch }
    var empty: XCUIElement { app.descendants(matching: .any)["Empty staff"].firstMatch }

    /// Right answers, all answers, per cent.
    func score() -> [Int] {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Score '")).firstMatch
        let label = text.exists ? text.label : ""
        print("SCORE \(label)")
        return label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
    }

    /// Writes into the search field, once it has the keyboard: on iPadOS 27 the first tap may only open it.
    func write(_ text: String) {
        let field = app.searchFields.firstMatch
        for _ in 0..<4 { if field.value(forKey: "hasKeyboardFocus") as? Bool == true { break }; field.tap(); sleep(1) }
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
            settled(1)
        }
        XCTAssertTrue(bar(first).isSelected, "bar \(first) is chosen", line: line)
        guard let last else { return }
        bar(first).coordinate(withNormalizedOffset: free).press(forDuration: 0.6, thenDragTo: bar(last).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        sleep(1)
        XCTAssertTrue(bar(last).isSelected, "bars \(first) to \(last) are chosen", line: line)
    }

    /// green, yellow, red, wrong keys
    func colours(_ number: Int) -> [Int] {
        let line = line(number), value = line.exists ? line.value as? String ?? "" : ""
        print("COLOURS \(number): \(value)")
        // What the signs say has numbers of its own.
        return Array(value.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init).prefix(4))
    }

    /// Looks so many times at most, as long as it is so.
    func hold(_ most: Int, while goes: () -> Bool) {
        var turns = 0
        while turns < most, goes() { turns += 1; usleep(300_000) }
    }

    /// The texts with this in them, all from one moment: read one after the other, one can go while the next is asked for.
    func texts(_ part: String) -> [String] {
        func all(_ element: XCUIElementSnapshot) -> [String] { (element.elementType == .staticText && element.label.contains(part) ? [element.label] : []) + element.children.flatMap(all) }
        return (try? app.snapshot()).map(all) ?? []
    }

    func accuracy(within most: Double = 5) -> Int {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Accuracy '")).firstMatch
        let label = text.waitForExistence(timeout: most) ? text.label : ""
        print("ACCURACY \(label)")
        return Int(label.filter(\.isNumber)) ?? -1
    }

    /// The bars of the errors: "E♭m: 1 of 2 wrong".
    func wrong() -> [String] {
        let bars = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ' wrong'")).allElementsBoundByIndex.map(\.label)
        print("WRONG \(bars)")
        return bars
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
        for _ in 0..<26 { if isSeen() { break }; app.swipeUp(velocity: 400) }
        XCTAssertTrue(isSeen(), part, line: line)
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

    /// Opens a card of the home screen; one that was opened stays so.
    func open(_ card: String) {
        let head = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", card + ": ")).firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: 10), card)
        if head.value as? String == "open" { return }
        for _ in 0..<4 { if head.isHittable { break }; app.swipeUp(velocity: 500) }
        head.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND value == 'open'", card + ": ")).firstMatch.waitForExistence(timeout: 5), "\(card) does not open")
    }

    /// The six cards of the home screen with what stands on them.
    private let cards = [("Reading", ["Sight reading", "Lead sheets"]), ("Listening", ["Notes and chords by ear", "Playing by ear"]), ("Theory", ["Chord notation", "Progressions", "Keys, intervals, analysis"]),
                         ("Technique", ["Scales and exercises", "Rhythm"]), ("Making music", ["Improvisation"]), ("Pieces", ["Learn a piece", "Repertoire"])]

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
        // Every note, so that it goes to its end.
        step("perfect")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Free tempo · '")).firstMatch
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
        menu.tap()
        XCTAssertTrue(app.buttons["Baroque"].waitForExistence(timeout: 5))
        shot("periods")
        for name in ["Baroque", "Romantic"] { XCTAssertTrue(app.buttons[name].firstMatch.isEnabled, "\(name) can be chosen"); app.buttons[name].firstMatch.tap() }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.14)).tap()
        XCTAssertTrue(any("Baroque, Romantic").waitForExistence(timeout: 5))
        shot("two periods")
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
        settled(2)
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
        app.buttons["Print the app's version"].tap()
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
        XCTAssertTrue(any("Its page there").waitForExistence(timeout: 5))
        shot("learning")
        // One that only scans hold: the page says so and offers what there is.
        app.navigationBars.buttons.firstMatch.tap()
        searchAnew("rachmaninoff op 3 no 2")
        let bare = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'in C-sharp minor' AND label CONTAINS 'Moscow'")).firstMatch
        XCTAssertTrue(bare.waitForExistence(timeout: 10))
        bare.tap()
        XCTAssertTrue(any("The app's pick is IMSLP").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Work on it"].exists)
        shot("only a scan")
        // A sonata leads to its movements.
        app.navigationBars.buttons.firstMatch.tap()
        searchAnew("beethoven op 53")
        let sonata = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Waldstein'")).firstMatch
        XCTAssertTrue(sonata.waitForExistence(timeout: 10))
        sonata.tap()
        XCTAssertTrue(any("Allegro con brio").waitForExistence(timeout: 10))
        scroll(to: any("the scores that are with its parts above"))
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
        let choose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Choose pictures of the pages'")).firstMatch
        scroll(to: choose)
        shot("no notes")
        XCTAssertFalse(app.buttons["Work on it"].exists)
        choose.tap()
        ownPhoto().tap()
        settled(1)
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Read the notes"].waitForExistence(timeout: 30))
        sleep(2)
        shot("the page")
        app.buttons["Read the notes"].tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 180))
        XCTAssertTrue(any("Squirrels at Play").exists, "the piece's own name")
        shot("read")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        shot("the piece")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 10))
        shot("tied to it")
    }

    /// Pieces that the list knows by their titles alone have their page at IMSLP: found by search, put on the list, and there after a new start.
    func testPageAtIMSLP() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        write("hahn reverie pour piano")
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[cd] 'reverie pour piano'")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10))
        shot("search")
        app.buttons["Add"].firstMatch.tap()
        settled(1)
        app.terminate()
        app.launch()
        app.buttons["Repertoire"].tap()
        scroll(to: piece)
        shot("on the list")
        piece.tap()
        let page = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'IMSLP' AND label CONTAINS 'Its page there'")).firstMatch
        scroll(to: page)
        shot("the piece")
        page.tap()
        XCTAssertTrue(app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS[cd] 'reverie'")).firstMatch.waitForExistence(timeout: 60))
        sleep(3)
        shot("its page")
    }

    /// What opens over the page of a piece fills its sheet, held across, too: after a search with the keyboard of the screen, from the list, with the keyboard in the sheet itself, and for a score of the user. So does the page to practise a piece.
    func testSheetsAcross() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        XCUIDevice.shared.orientation = .landscapeLeft
        let piece = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Au matin'")).firstMatch
        func way(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        var ends: [String: CGFloat] = [:]
        func fills(_ name: String, _ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 90), name)
            sleep(3)
            print("FILLS \(name): \(element.frame) of \(app.frame), keyboards \(app.keyboards.count)")
            shot(name)
            ends[name] = element.frame.maxY / app.frame.height
            app.terminate()
            app.launch()
        }
        func search(_ text: String) {
            app.buttons["Repertoire"].tap()
            XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
            write(text)
            XCTAssertTrue(piece.waitForExistence(timeout: 10))
        }
        search("godard au matin")
        app.buttons["Add"].firstMatch.tap()
        piece.tap()
        scroll(to: way("IMSLP"))
        way("IMSLP").tap()
        fills("after a search", app.webViews.firstMatch)
        app.buttons["Repertoire"].tap()
        scroll(to: piece)
        piece.tap()
        scroll(to: way("IMSLP"))
        way("IMSLP").tap()
        fills("from the list", app.webViews.firstMatch)
        search("godard au matin")
        piece.tap()
        scroll(to: way("Internet Archive"))
        way("Internet Archive").tap()
        let scan = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Godard'")).firstMatch
        XCTAssertTrue(scan.waitForExistence(timeout: 40))
        app.textFields["Words"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        scan.tap()
        fills("with the keyboard in the sheet", app.descendants(matching: .any).matching(identifier: "Pages as they came").firstMatch)
        // The page to practise a piece: after a search, and opened again when the iPad was turned meanwhile.
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        write("chopin op 28 no 4")
        let prelude = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in E minor'")).firstMatch
        XCTAssertTrue(prelude.waitForExistence(timeout: 10))
        prelude.tap()
        XCTAssertTrue(way("Work on it").waitForExistence(timeout: 10))
        way("Work on it").tap()
        fills("the page to practise", app.buttons["Listen"])
        XCUIDevice.shared.orientation = .portrait
        app.buttons["Learn a piece"].tap()
        if app.buttons["My scores"].waitForExistence(timeout: 5) {
            app.buttons["My scores"].tap()
            write("clair de lune")
            let easy = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Clair de Lune'"))
            for _ in 0..<2 where !app.buttons["Listen"].waitForExistence(timeout: 3) { easy.allElementsBoundByIndex.first(where: \.isHittable)?.tap() }
            XCTAssertTrue(app.buttons["Listen"].waitForExistence(timeout: 20))
            app.navigationBars.buttons.firstMatch.tap()
            settled(1)
            XCUIDevice.shared.orientation = .landscapeLeft
            settled(2)
            easy.allElementsBoundByIndex.first(where: \.isHittable)?.tap()
            fills("the page to practise, turned", app.buttons["Listen"])
            app.buttons["Learn a piece"].tap()
            app.buttons["My scores"].tap()
            write("nocturne op 9")
            let name = app.staticTexts["Chopin - Nocturne Op 9 No 2 (E Flat Major)"].firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 10))
            name.tap()
            settled(2)
            name.tap()
            XCTAssertTrue(line(1).waitForExistence(timeout: 30))
            app.navigationBars.buttons["Print"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
            fills("a score of the user", app.scrollViews.containing(NSPredicate(format: "label == 'Page 1'")).firstMatch)
        }
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(ends.filter { $0.value < 0.8 }.keys.sorted(), [], "\(ends)")
    }

    /// A piece that no list knows, added by hand: the app says so and leads to it, and it has every way to a score.
    func testPieceByHand() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        write("Zwiefacher vom Quittenhof")
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add “' AND label ENDSWITH 'by hand'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        shot("search")
        add.tap()
        // It is said what the tap did, with the way to the piece.
        XCTAssertTrue(any("is in your repertoire: Want to play").waitForExistence(timeout: 10))
        shot("added")
        app.buttons["Open"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Status'")).firstMatch.waitForExistence(timeout: 10))
        func way(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        scroll(to: way("Choose pictures of the pages"))
        for name in ["IMSLP", "MuseScore", "Internet Archive", "Other places", "Open a file"] { XCTAssertTrue(way(name).exists, name) }
        shot("the piece")
        way("Internet Archive").tap()
        sleep(20)
        shot("Internet Archive")
        app.buttons["Done"].firstMatch.tap()
        // A field low on the page stands above the keyboard while one is there.
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        let remarks = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Remarks'")).firstMatch
        for _ in 0..<8 where !(remarks.exists && remarks.isHittable) { pullDown() }
        remarks.tap()
        remarks.typeText("slow")
        sleep(1)
        shot("remarks")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        let written = app.descendants(matching: .any).matching(NSPredicate(format: "value == 'slow'")).firstMatch
        XCTAssertLessThanOrEqual(written.frame.maxY, app.keyboards.firstMatch.frame.minY)
        XCUIDevice.shared.orientation = .portrait
    }

    /// A file that a page of the web holds: tapped there, and by its address, with notes and with pages.
    func testScoreFromWeb() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        write("chopin nocturne op 9 no 2")
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Nocturne'")).firstMatch.tap()
        func way(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        func open(_ place: String) {
            scroll(to: way("Choose pictures of the pages"))
            way("Other places").tap()
            app.buttons[place].tap()
            XCTAssertTrue(app.textFields["Words"].waitForExistence(timeout: 10))
        }
        func address(_ text: String) {
            let words = app.textFields["Words"]
            words.tap()
            app.buttons["Empty the field"].tap()
            words.typeText(text + "\n")
        }
        open("Mutopia")
        let link = app.webViews.links.matching(NSPredicate(format: "label BEGINSWITH 'A4 .pdf'")).firstMatch
        let isThere = link.waitForExistence(timeout: 90)
        shot("page of the web")
        XCTAssertTrue(isThere, "the page of the web")
        link.tap()
        let isTaken = app.buttons["Read the notes"].waitForExistence(timeout: 90)
        shot("pages from a link")
        XCTAssertTrue(isTaken, "the file behind the link")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(way("Print the original pages").waitForExistence(timeout: 20))
        open("The web")
        address("https://raw.githubusercontent.com/musetrainer/library/master/scores/Chopin_-_Nocturne_Op_9_No_2_E_Flat_Major.mxl")
        let hasNotes = line(1).waitForExistence(timeout: 120)
        shot("notes from an address")
        XCTAssertTrue(hasNotes, "the file behind the address")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(way("Work on it").waitForExistence(timeout: 10))
        // An address that nobody answers: it is said.
        open("The web")
        address("https://no-such-place.invalid/score.pdf")
        let isTold = app.alerts.firstMatch.waitForExistence(timeout: 60)
        shot("no such page")
        XCTAssertTrue(isTold, "a page that is not reached is told")
    }

    func testScores() throws { try scores(.portrait) }
    func testScoresAcross() throws { try scores(.landscapeLeft) }

    /// A piece that the list knows by name alone has every way to a score. What comes from two of them stays side by side, its pages are printed without being read, and no way goes when a score is there.
    func scores(_ held: UIDeviceOrientation) throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        XCUIDevice.shared.orientation = held
        settled(3)
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        write("godard au matin")
        let piece = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Au matin'")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10))
        shot("search")
        piece.tap()
        XCTAssertTrue(any("Not on your list").waitForExistence(timeout: 10))
        func way(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        func every(_ when: String) {
            scroll(to: way("Choose pictures of the pages"))
            for name in ["IMSLP", "MuseScore", "Internet Archive", "Other places", "Open a file"] { XCTAssertTrue(way(name).exists, "\(name) \(when)") }
            shot(when)
        }
        every("without a score")
        // The Internet Archive: the app loads the file by itself.
        XCTAssertTrue(any("from libraries, free").waitForExistence(timeout: 30))
        scroll(to: way("Internet Archive"))
        way("Internet Archive").tap()
        let scan = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Godard'")).firstMatch
        XCTAssertTrue(scan.waitForExistence(timeout: 40))
        shot("Internet Archive")
        scan.tap()
        XCTAssertTrue(app.buttons["Read the notes"].waitForExistence(timeout: 90))
        // An old scan stands there and is printed as it came, until the switch says otherwise.
        let stain = app.switches["White paper, no dark edge"]
        XCTAssertTrue(stain.waitForExistence(timeout: 60))
        XCTAssertEqual(stain.value as? String, "0")
        func pages(_ which: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: which).firstMatch }
        XCTAssertTrue(pages("Pages as they came").exists)
        shot("pages of a scan")
        XCTAssertGreaterThan(pages("Pages as they came").frame.maxY, app.frame.height * 0.75, "the pages fill the sheet")
        stain.switches.firstMatch.tap()
        XCTAssertTrue(pages("Clean pages").waitForExistence(timeout: 90))
        sleep(2)
        shot("pages of a scan, clean")
        stain.switches.firstMatch.tap()
        XCTAssertTrue(pages("Pages as they came").waitForExistence(timeout: 20))
        app.buttons["Choose"].tap()
        XCTAssertTrue(app.buttons["Page 2"].waitForExistence(timeout: 20))
        app.buttons["Page 2"].tap()
        app.buttons["Page 3"].tap()
        XCTAssertEqual(app.textFields["Pages"].value as? String, "2-3")
        shot("pages chosen")
        app.buttons["Look at them"].tap()
        dialogue(app.buttons["Print"].firstMatch)
        app.buttons["Done"].firstMatch.tap()
        // It stays there, and every other way as well.
        let original = way("Print the original pages")
        XCTAssertTrue(original.waitForExistence(timeout: 10))
        XCTAssertFalse(way("Work on it").exists)
        every("with a scan")
        // A file with notes from any page of the web.
        way("Other places").tap()
        app.buttons["The web"].tap()
        let words = app.textFields["Words"]
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.tap()
        app.buttons["Empty the field"].tap()
        words.typeText("https://raw.githubusercontent.com/musetrainer/library/master/scores/Chopin_-_Nocturne_Op_9_No_2_E_Flat_Major.mxl\n")
        XCTAssertTrue(line(1).waitForExistence(timeout: 90))
        sleep(1)
        shot("notes from a file")
        // On this way, after a keyboard in a sheet, music went on under the rows below it.
        app.swipeUp(velocity: 6000)
        app.swipeUp(velocity: 6000)
        settled(3)
        shot("the last line")
        app.buttons["Change notes"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 60))
        sleep(3)
        shot("the note editor")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForNonExistence(timeout: 10))
        sleep(2)
        app.navigationBars.buttons["Print"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
        app.switches["Write fingerings"].switches.firstMatch.tap()
        settled(2)
        shot("the app's version")
        app.navigationBars["Print"].buttons["Done"].tap()
        settled(2)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(original.waitForExistence(timeout: 10) || way("IMSLP").exists)
        for _ in 0..<6 { if way("Work on it").exists && way("Work on it").isHittable { break }; pullDown() }
        XCTAssertTrue(way("Work on it").waitForExistence(timeout: 10))
        XCTAssertTrue(original.exists)
        XCTAssertTrue(way("Print the app's version").exists)
        XCTAssertTrue(any("Notes from a file").exists)
        shot("both side by side")
        every("with notes")
        // The way to IMSLP: the pages by name first, then its own search.
        way("IMSLP").tap()
        XCTAssertTrue(app.textFields["Words"].waitForExistence(timeout: 10))
        sleep(6)
        shot("IMSLP")
        app.buttons["Done"].firstMatch.tap()
        // Put on the list, taken off and put on again: the scores are still there.
        for state in ["Want to play", "Not on your list", "Want to play"] {
            let status = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Status'")).firstMatch
            for _ in 0..<8 { if status.exists && status.isHittable { break }; pullDown() }
            status.tap()
            app.buttons[state].firstMatch.tap()
            settled(1)
            XCTAssertTrue(original.exists, state)
            XCTAssertTrue(way("Work on it").exists, state)
        }
        shot("added again")
        way("Work on it").tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        app.navigationBars.buttons["Scores"].tap()
        XCTAssertTrue(any("Original pages").waitForExistence(timeout: 10))
        shot("scores of the notes")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Books of the user's own as PDF files, named in $PICTURES: "21 Christmas Hymns" is chosen in Files, "Sight-Reading & Harmony" is put into the app's folder from the Mac. Their pieces stand there by title; one is
    /// looked at, its notes are taken as they are printed, and it opens as a piece; then a title of one's own, a piece by hand, and a book that goes with its file.
    func testOwnBook() throws {
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        step("own PDF")
        sleep(4)
        app.buttons["Repertoire"].tap()
        app.buttons["My books"].tap()
        func row(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        XCTAssertTrue(app.buttons["Add a book as a PDF"].waitForExistence(timeout: 10))
        let given = shelf()
        app.buttons["Add a book as a PDF"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Hymns' AND label CONTAINS 'pdf'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        try XCTSkipUnless(file.waitForExistence(timeout: 20), "$PICTURES names no book")
        file.tap()
        // A Mac with much to do lets the page of files miss a tap.
        for _ in 0..<4 where app.buttons["Open"].waitForExistence(timeout: 3) {
            app.buttons["Open"].tap()
            _ = app.buttons["Open"].waitForNonExistence(timeout: 5)
        }
        XCTAssertTrue(row("21 pieces · 108 pages").waitForExistence(timeout: 60))
        XCTAssertEqual(shelf(), given + 1)
        shot("my books")
        row("21 pieces · 108 pages").tap()
        XCTAssertTrue(row("1. O Come, O Come, Emmanuel").waitForExistence(timeout: 10))
        shot("the book")
        let search = app.searchFields.firstMatch
        search.tap(); search.typeText("silent")
        XCTAssertTrue(title("1 piece").waitForExistence(timeout: 5))
        row("Silent Night").tap()
        XCTAssertTrue(row("Play and practise").waitForExistence(timeout: 20))
        settled(3)
        shot("its pages")
        dialogue(app.buttons["Print"].firstMatch)
        row("Play and practise").tap()
        XCTAssertTrue(row("Page 83:").waitForExistence(timeout: 5))
        shot("the versions")
        row("Page 83:").tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Silent Night'")).firstMatch.waitForExistence(timeout: 20))
        settled(4)
        shot("as a piece")
        app.navigationBars.buttons.firstMatch.tap()
        // A piece by hand, and another title.
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertEqual(search.value as? String, "silent")   // the search stands as it was left
        search.buttons.firstMatch.tap()
        XCTAssertTrue(row("Open the book").waitForExistence(timeout: 10))
        let name = app.textFields["Title"]
        for _ in 0..<8 where !name.isHittable { app.swipeUp() }
        name.tap(); name.typeText("Words before the music")
        app.textFields["Page"].tap(); app.textFields["Page"].typeText("3")
        settled(1)   // the row moves with the keyboard
        app.buttons["Add"].tap()
        for _ in 0..<8 where !row("Words before the music").isHittable { app.swipeDown() }
        shot("a piece by hand")
        XCTAssertTrue(title("22 pieces").exists)
        app.navigationBars.buttons.firstMatch.tap()
        // The other book lies in the app's folder when the page is opened again.
        XCTAssertTrue(app.buttons["Add a book as a PDF"].waitForExistence(timeout: 10))
        step("own folder")
        sleep(4)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["My books"].tap()
        XCTAssertTrue(row("217 pieces · 234 pages").waitForExistence(timeout: 90))
        shot("both books")
        row("217 pieces · 234 pages").tap()
        search.tap(); search.typeText("151.")
        row("151. Ach Gott").tap()
        XCTAssertTrue(app.buttons["Play and practise"].waitForExistence(timeout: 20))
        settled(3)
        shot("a chorale")
        app.buttons["Done"].tap()
        XCTAssertTrue(row("151. Ach Gott").waitForExistence(timeout: 10))
        search.buttons.firstMatch.tap()
        XCTAssertTrue(row("Open the book").waitForExistence(timeout: 10))
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        let last = row("217 pieces · 234 pages")
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        last.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Delete"].firstMatch.waitForExistence(timeout: 5))
        shot("the question")
        app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(last.waitForNonExistence(timeout: 10))
        XCTAssertEqual(shelf(), given + 1)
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
        settled(2)
        shot("books landscape")
        XCUIDevice.shared.orientation = .portrait
        settled(1)
        app.navigationBars.buttons.firstMatch.tap()
        // Next pieces out of the books only.
        let only = app.switches["Only from my books"]
        scroll(to: only)
        only.switches.firstMatch.tap()
        settled(1)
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

    /// The numbers of the bars on the page of a piece: at each line, at every bar and none, also in print; with the fingers of both hands and pedals that change.
    func testBarNumbers() throws {
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["My scores"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["My scores"].tap()
        write("nocturne op 9")
        let name = app.staticTexts["Chopin - Nocturne Op 9 No 2 (E Flat Major)"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        settled(2)
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        XCTAssertTrue(line(2).waitForExistence(timeout: 30))
        let numbers = app.descendants(matching: .any).matching(identifier: "bar numbers")
        func shown(_ kind: String) -> [String] {
            app.navigationBars.buttons["Options"].tap()
            XCTAssertTrue(app.navigationBars["Options"].waitForExistence(timeout: 5))
            scroll(to: app.buttons[kind].firstMatch)
            app.buttons[kind].firstMatch.tap()
            shot("options " + kind)
            app.buttons["Done"].firstMatch.tap()
            XCTAssertTrue(line(2).waitForExistence(timeout: 30))
            sleep(1)
            shot(kind)
            return numbers.allElementsBoundByIndex.map(\.label)
        }
        shot("each line")
        // The first line needs none; each other one has the number of its first bar.
        let lines = numbers.allElementsBoundByIndex.map(\.label)
        XCTAssertFalse(lines.isEmpty)
        XCTAssertTrue(lines.allSatisfy { Int($0).map { $0 > 1 } == true }, "\(lines)")
        let bars = shown("Every bar")
        XCTAssertTrue(bars.first?.hasPrefix("1") == true && bars.contains { $0.split { !$0.isNumber }.count > 1 }, "\(bars)")
        XCTAssertEqual(shown("None"), [])
        XCTAssertEqual(shown("Each line").first, lines.first)
        app.navigationBars.buttons["Print"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
        sleep(2)
        shot("print")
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
        settled(2)
        shot("list landscape")
        app.staticTexts["Autumn Leaves Jazz Piano"].firstMatch.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        sleep(1)
        shot("piece landscape")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        settled(1)
        app.buttons["Start"].tap()
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'right hand alone'")).firstMatch.waitForExistence(timeout: 10))
        sleep(60)
        shot("hands")
        XCTAssertGreaterThan(accuracy(), 80)
        XCUIDevice.shared.orientation = .portrait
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
            settled(1)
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
                settled(2)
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
        // Books that the table gives are there from the start.
        let given = shelf()
        for number in ["9790201800325", "9780634060380", "9781554407125"] { type(number + "\n") }
        XCTAssertTrue(title("\(given + 3) books").waitForExistence(timeout: 5))
        away("Remove", " piece", 2)
    }

    /// After a photo in Pieces: all of it.
    func whole(line: UInt = #line) {
        let all = app.buttons["The whole piece"]
        XCTAssertTrue(all.waitForExistence(timeout: 60), "the choice after the photo", line: line)
        settled(2)
        shot("all or some")
        // A tap while the page is still coming is lost.
        for _ in 0..<3 { guard all.exists else { break }; all.tap(); _ = all.waitForNonExistence(timeout: 3) }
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

    /// The newest picture once it is that of this test, by its minute: before it has arrived, that of a test before stands first.
    func ownPhoto(line: UInt = #line) -> XCUIElement {
        let photo = newest
        XCTAssertTrue(photo.waitForExistence(timeout: 120), "the photo library", line: line)
        func isOwn() -> Bool {
            stride(from: pictured, through: Date.now + 60, by: 60).contains {
                let at = Calendar.current.dateComponents([.hour, .minute], from: $0), hour = at.hour!, minute = String(format: "%02d", at.minute!)
                return photo.label.contains("\(hour):\(minute)") || photo.label.contains("\((hour + 11) % 12 + 1):\(minute)")
            }
        }
        for _ in 0..<60 { if isOwn() { break }; sleep(1) }
        print("PICTURE \(photo.label)")
        XCTAssertTrue(isOwn(), "\(photo.label) is not the picture of this test", line: line)
        sleep(2)
        return photo
    }

    /// The newest picture of the photo library, from the button that stands on the page; so many taps.
    @discardableResult func photo(_ button: String = "Photo or screenshot", line: UInt = #line) -> Int {
        app.buttons[button].tap()
        ownPhoto(line: line).tap()
        return 2
    }

    /// Bars in the picture, from the first to the last one by a finger that rests and draws, or one by a tap; the editor shows them and no other. So many touches.
    @discardableResult func bars(_ first: Int, _ last: Int, at place: CGVector = CGVector(dx: 0.5, dy: 0.5), _ name: String, line: UInt = #line) -> Int {
        func bar(_ number: Int) -> XCUIElement { app.descendants(matching: .any)["Bar \(number) in the picture"].firstMatch }
        XCTAssertTrue(bar(1).waitForExistence(timeout: 60), "the bars of the picture", line: line)
        sleep(1)
        shot("\(name), the picture")
        for _ in 0..<12 { if app.windows.firstMatch.frame.insetBy(dx: 0, dy: 130).contains(CGPoint(x: bar(last).frame.midX, y: bar(last).frame.midY)) { break }; app.swipeUp(velocity: 300) }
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
        settled(1)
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
        settled(3)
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
        settled(3)
        shot("back in Technique")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Learn a piece"].waitForExistence(timeout: 10))
        let today = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Scales and exercises'")).firstMatch
        if !today.exists { open("Past 7 days"); sleep(1) }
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
        settled(2)
        shot("all or some")
        some.tap()
        // A tap chooses, a tap on another bar chooses that one instead, a tap on the only one takes it away.
        let two = [2, 7].map { app.descendants(matching: .any)["Bar \($0) in the picture"].firstMatch }
        XCTAssertTrue(two[0].waitForExistence(timeout: 60))
        for own in two { own.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1) }
        XCTAssertEqual(two.map(\.isSelected), [false, true])
        two[1].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        settled(1)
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
        settled(2)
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
        settled(1)
        XCTAssertEqual(more.count, before - 1)
        shot("one left")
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
        settled(3)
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
        settled(3)
        page.swipeDown(velocity: .fast)
        settled(2)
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

    /// Reads, corrects one bar, plays it; then the bar as if it had been read wrong, played as the paper has it, and put right.
    func graded() {
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 400))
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
            settled(1)
            print("CORRECTED Tenuto \(app.buttons["Tenuto"].isSelected)")
        }
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        shot("corrected")
        app.buttons["Confirm"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        for _ in 0..<6 { if piece.isHittable { break }; app.swipeUp(velocity: 400) }
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
        // Bars 1 and 2.
        choose(1, to: 2)
        shot("bars chosen")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Free tempo · '")).firstMatch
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
            settled(1)
        }
        shot("two deleted")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        shot("what is left")
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Free tempo · '")).firstMatch.waitForExistence(timeout: 30))
        shot("played")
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
        settled(3)
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        XCTAssertTrue(app.navigationBars.buttons["Print"].waitForExistence(timeout: 20))
        app.navigationBars.buttons["Print"].tap()
        let page = app.descendants(matching: .any)["Page 1"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 60))
        shot("A4")
        // The page below has a button of the same name, and it stays in sight on iPadOS 27.
        let own = app.navigationBars["Print"].buttons["Print"].firstMatch
        dialogue(own)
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
        settled(3)
        shot("across")
        app.switches["Write fingerings"].switches.firstMatch.tap()
        see("Tap a note.", 5)
        app.swipeUp(velocity: 200)
        settled(1)
        shot("across, fingerings")
        XCUIDevice.shared.orientation = .portrait
        settled(3)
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
        dialogue(own)
    }

    /// iPadOS's print dialogue opens, and a tap beside it closes it. "Print" in it is never tapped: the simulator reaches the printers of the house.
    func dialogue(_ button: XCUIElement) {
        button.tap()
        let isOpen = app.staticTexts["Copies"].firstMatch.waitForExistence(timeout: 30)
        sleep(4)
        shot("print dialogue")
        print("DIALOGUE \(isOpen)")
        XCTAssertTrue(isOpen, "iPadOS's print dialogue")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.97)).tap()
        settled(2)
    }

}

/// In place of XCTest's own, which look for the first time after a second and then write a description of the page before each further look.
extension XCUIElement {
    @nonobjc func waitForExistence(timeout: TimeInterval) -> Bool { stands(true, timeout) }
    @nonobjc func waitForNonExistence(timeout: TimeInterval) -> Bool { stands(false, timeout) }

    private func stands(_ there: Bool, _ timeout: TimeInterval) -> Bool {
        let end = Date.now + timeout
        while exists != there {
            if .now >= end { return false }
            RunLoop.current.run(until: .now + 0.2)
        }
        return true
    }
}

/// A tap while the screen turns is lost: a turn goes on once it has ended.
extension XCUIDevice {
    @nonobjc var orientation: UIDeviceOrientation {
        get { UIDeviceOrientation(rawValue: value(forKey: "orientation") as? Int ?? 0) ?? .unknown }
        set {
            guard newValue != orientation else { return }
            setValue(newValue.rawValue, forKey: "orientation")
            RunLoop.current.run(until: .now + 1)
        }
    }
}
