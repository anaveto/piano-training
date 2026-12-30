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

    /// The user's books, without a keyboard: by number and by title, one that nobody knows, pieces by hand, and what follows for the other pages. The camera is not in the simulator.
    /// How many books stand in "My books".
    func shelf() -> Int {
        let header = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES[c] '[0-9]+ books?'")).firstMatch
        return header.exists ? Int(header.label.components(separatedBy: " ")[0]) ?? 0 : 0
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
