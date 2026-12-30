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
        // The rows below it come and go: a tap while they move is lost.
        settled(1)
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
        settled(1)
    }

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

    /// The bar of the menu: held across, the page below it is seen beside it and has a bar of the same name.
    var menuBar: XCUIElement { app.navigationBars.containing(NSPredicate(format: "label == 'Done'")).firstMatch }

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
        see(beginning: "3 notes")
        XCTAssertTrue(line(1).waitForExistence(timeout: 20))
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

    /// A window as narrow as the system makes it: the passage that a question is about can be read.
    func testTheoryInSmallWindow() throws {
        for (kind, item, title) in [("home", "home:minor", "Which key is this in\\? Play its tonic"), ("foreign", "foreign:suspension", "The coloured note is not in its chord. What does it do\\?")] {
            app.terminate()
            let settings = "{\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"\(kind)\"],\"chosen\":[\"\(item)\"],\"spacing\":4}}"
            app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            for name in ["leave", "add A", "perfect", "silent"] { step(name) }
            see("Connected")
            enter(app.buttons["Keys, intervals, analysis"])
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", title)).firstMatch.waitForExistence(timeout: 40), title)
            // By the corner at its lower right.
            let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.995))
            if app.frame.width > 600 { corner.press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))) }
            settled(2)
            shot("\(kind) in a small window")
            try XCTSkipUnless(app.frame.width < 600, "the window keeps its size, \(app.frame.width)")
            let line = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Line 1, bars 1 to'")).firstMatch
            XCTAssertGreaterThan(line.frame.width, 0.75 * app.frame.width, "\(kind): \(line.frame) in \(app.frame)")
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

    /// Each training stands under the name of its category and no other, nothing lies over anything or beyond the edge.
    private func columns(_ way: String) {
        let window = app.windows.firstMatch.frame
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
                XCTAssertTrue(frame.minX >= window.minX && frame.maxX <= window.maxX, "\(name) is cut off, \(way)")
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
        for name in ["perfect", "exact"] { step(name) }
        /// The name in the switch, and whether it is the page at hand.
        func chosen(_ name: String, line: UInt = #line) {
            let one = app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", name)).firstMatch
            XCTAssertTrue(one.waitForExistence(timeout: 5), "\(name) is not chosen", line: line)
        }
        for way in ["upright", "on its side"] {
            XCUIDevice.shared.orientation = way == "upright" ? .portrait : .landscapeLeft
            settled(2)
            enter(app.buttons["Notes and chords by ear"])
            sleep(8)
            XCTAssertGreaterThan(score().first ?? 0, 0, "the first one is answered, \(way)")
            chosen("Notes and chords by ear")
            shot("ear, \(way)")
            app.buttons["Playing by ear"].tap()
            chosen("Playing by ear")
            settled(1)
            step("pedal")
            // Heard, counted off, played in the same beat.
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right'")).firstMatch.waitForExistence(timeout: 90), "the next one hears the keys, \(way)")
            shot("playing by ear, \(way)")
            XCTAssertGreaterThan(accuracy(), 50, "the next one hears the keys, \(way)")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
            settled(1)
            // One step back from its page is the home screen, however many were opened.
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
            for (first, others) in [("Sight reading", ["Lead sheets"]), ("Chord notation", ["Progressions", "Keys, intervals, analysis"]), ("Scales and exercises", ["Rhythm"]), ("Learn a piece", ["Repertoire"])] {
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
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func own(_ name: String) -> XCUIElement { board.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS 'Piano Training'", name)).firstMatch }
        // The system keeps the size of a window even for a new installation, and one of its own for each way the iPad is held: the whole screen again for the test that comes next.
        addTeardownBlock {
            for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = way
                sleep(2)
                let isWhole = self.app.frame.width > (way == .portrait ? 800 : 1100)
                print("SPLIT over, \(way == .portrait ? "upright" : "on its side"): \(self.app.frame)")
                self.shot("over, \(way == .portrait ? "upright" : "on its side")")
                guard !isWhole, own("window-controls:").exists else { continue }
                own("window-controls:").tap()
                board.buttons["Zoom-button"].tap()
                sleep(2)
                print("SPLIT whole again: \(self.app.frame)")
                self.shot("whole again")
            }
        }
        // The window as large as it is beside another app; the iPad stays upright, since on its side a small window's elements are reported turned and at half their size (27.2).
        for (way, width, height) in [("on its side", 585.0, 820.0), ("upright", 400, 1180)] {
            // As with a finger: by the window's lower right corner, and the window stays in the middle, so half the way.
            let corner = own("resize-grabber").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            corner.press(forDuration: 0.4, thenDragTo: corner.withOffset(CGVector(dx: (width - app.frame.width) / 2, dy: (height - app.frame.height) / 2)), withVelocity: 400, thenHoldForDuration: 0.3)
            sleep(2)
            print("SPLIT \(way): \(app.frame), on the screen \(app.windows.firstMatch.frame)")
            shot("beside another app, \(way)")
            XCTAssertLessThan(app.frame.width, 700, "it has only a part of the screen")
            columns("beside another app, \(way)")
            for (first, next) in [("Notes and chords by ear", "Playing by ear"), ("Chord notation", "Keys, intervals, analysis"), ("Learn a piece", "Repertoire")] where next != "Repertoire" || app.buttons[next].exists {
                app.buttons[first].tap()
                let menu = app.navigationBars.buttons[first]
                XCTAssertTrue(menu.waitForExistence(timeout: 5), first)
                XCTAssertTrue(menu.frame.minX >= app.windows.firstMatch.frame.minX && menu.frame.maxX <= app.windows.firstMatch.frame.maxX, "\(first) is cut off, \(way)")
                shot("\(first) beside another app, \(way)")
                // A tap while the page is still coming is lost: the home page has a button of the same name, and it has to be gone.
                XCTAssertTrue(app.buttons[next].waitForNonExistence(timeout: 5), next)
                sleep(1)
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
            for _ in 0..<4 where !week.isHittable { app.windows.firstMatch.swipeUp(velocity: 500) }
            XCTAssertTrue(week.isHittable)
            app.windows.firstMatch.swipeDown()
        }
    }

    /// The home screen: a card for each category; the numbers closed at first, opened by a tap, and as they were left at the next start.
    func testHomePage() {
        step("add A")
        see("Connected")
        app.terminate()
        outside("all history")
        app.launch()
        see("Connected")
        for name in ["Weakest area", "Past 7 days"] {
            let head = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ": ")).firstMatch
            XCTAssertTrue(head.waitForExistence(timeout: 10), name)
            XCTAssertEqual(head.value as? String, "closed", name)
            print("HOME \(head.label)")
        }
        shot("closed")
        columns("upright")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Past 7 days: '")).firstMatch.isHittable, "all of it stands on one screen")
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        shot("closed, on its side")
        columns("on its side")
        for name in ["Weakest area", "Past 7 days"] {
            open(name)
            sleep(1)
            shot("\(name) open, on its side")
        }
        XCUIDevice.shared.orientation = .portrait
        settled(2)
        shot("all open")
        columns("upright, all open")
        app.terminate()
        app.launch()
        see("Connected")
        let week = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Past 7 days: '")).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        XCTAssertEqual(week.value as? String, "open", "it stays as it was left")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today: '")).firstMatch.exists, "today stands in the week")
        for _ in 0..<4 where !week.isHittable { app.swipeUp(velocity: 500) }
        week.tap()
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
            settled(2)
            shot("text \(size), on its side")
            columns("text \(size), on its side")
            XCUIDevice.shared.orientation = .portrait
            settled(1)
        }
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
        // The row, not the line at the top that says what was done.
        let first = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Für Elise'")).firstMatch
        XCTAssertTrue(first.exists)
        app.buttons["Play"].firstMatch.tap()
        sleep(1)
        shot("heard")
        // The tap says what it did, and leads to the piece.
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(any("is in your repertoire: Want to play").waitForExistence(timeout: 5))
        shot("added")
        app.buttons["Undo"].tap()
        XCTAssertFalse(any("is in your repertoire").waitForExistence(timeout: 2))
        app.buttons["Add"].firstMatch.tap()
        app.buttons["Open"].firstMatch.tap()
        see("Level to play")
        shot("the piece")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Record more"].waitForExistence(timeout: 5))
        first.tap()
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
        settled(2)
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

    /// A picture handed over by another app: Photos, its share sheet, this app.
    func testShare() throws {
        app.terminate()
        step("picture")
        sleep(6)
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.launch()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for (place, name) in [(photos, "Continue"), (photos, "Not Now")] where place.buttons[name].waitForExistence(timeout: 3) { place.buttons[name].tap() }
        let all = photos.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '"))
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 20))
        shot("photos")
        // The newest one is the last. The question about notifications comes at any moment of the first start, over the pictures.
        for _ in 0..<5 where !photos.buttons["Share"].firstMatch.waitForExistence(timeout: 3) {
            if system.buttons["Don’t Allow"].exists { system.buttons["Don’t Allow"].tap() }
            // The welcome comes late on a busy Mac.
            if photos.buttons["Continue"].exists { photos.buttons["Continue"].tap() }
            all.element(boundBy: all.count - 1).tap()
        }
        settled(2)
        shot("photo")
        print("PHOTO \(photos.buttons.allElementsBoundByIndex.map(\.label))")
        photos.buttons["Share"].firstMatch.tap()
        settled(3)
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
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 120))
        shot("read")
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
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 120))
        sleep(2)
        shot("read")
        line(1).coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3)).tap()
        settled(1)
        shot("chosen")
        app.buttons["Listen"].tap()
        sleep(2)
        shot("listening")
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        shot("landscape")
        app.buttons["Confirm"].tap()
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
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 400))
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
        app.buttons["Confirm"].tap()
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
        ownPhoto().tap()
        whole()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 240))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        sleep(2)
        shot("read, upright")
        XCTAssertGreaterThan(app.buttons["Confirm"].frame.width, 60, "the bar has room for the whole word")
        let state = app.staticTexts["State"], undo = app.buttons["Undo"]
        XCTAssertTrue(app.descendants(matching: .any)["Picture"].firstMatch.exists, "the scan stands beside the reading")
        for way in ["upright", "across"] {
            if way == "across" { XCUIDevice.shared.orientation = .landscapeLeft; settled(3); shot("read, across") }
            // A finger that comes down on a note and moves on scrolls: nothing is chosen, nothing changes.
            let first = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', bar 1, right hand, 1'")).firstMatch, before = first.frame.minY
            first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.01, thenDragTo: first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -9)))
            sleep(1)
            print("SCROLLED \(before) to \(first.exists ? "\(first.frame.minY)" : "out of sight")")
            XCTAssertTrue(!first.exists || first.frame.minY < before - 20, "a plain drag scrolls")
            XCTAssertFalse(undo.isEnabled, "and changes nothing")
            app.scrollViews.firstMatch.swipeDown(velocity: .fast)
            settled(1)
            // An ornament on chosen notes: a finger that rests on the first and goes to the last, one tap.
            let last = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', bar 2, right hand, 1'")).firstMatch
            first.press(forDuration: 0.7, thenDragTo: last)
            sleep(1)
            print("CHOSEN \(state.label)")
            XCTAssertTrue(state.label.contains("notes in bar"), state.label)
            shot("notes chosen, \(way)")
            app.buttons["Trill"].firstMatch.tap()
            settled(1)
            print("TRILL \(state.label) \(app.buttons["Trill"].isSelected)")
            XCTAssertTrue(app.buttons["Trill"].isSelected)
            shot("trill, \(way)")
            XCTAssertTrue(undo.isEnabled)
            undo.tap()
            settled(1)
            XCTAssertFalse(app.buttons["Trill"].isSelected)
            // An octave line over bars of one hand: the first bar, the last bar, the hand, the line.
            choose(1, to: 3)
            print("BARS \(state.label)")
            XCTAssertTrue(state.label.hasPrefix("Bars 1 to 3"), state.label)
            app.buttons["Right"].firstMatch.tap()
            app.buttons["8va"].tap()
            settled(1)
            XCTAssertTrue(app.buttons["8va"].isSelected)
            shot("8va, \(way)")
            undo.tap()
            app.buttons["Both"].firstMatch.tap()
            for group in ["Ornaments", "Octaves", "Fingers", "Loudness", "Touch", "Repeats", "Words", "Bars", "Notes"] {
                app.buttons[group].firstMatch.tap()
                settled(1)
                shot("\(group), \(way)")
            }
            // A tap on the scan chooses the note there; the fingers follow each other, by the buttons and by the numbers of a keyboard.
            app.descendants(matching: .any)["Picture"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
            settled(1)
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
        settled(1)
        shot("above, across")
        app.buttons["Picture beside the notes"].tap()
        app.buttons["What the signs mean"].tap()
        XCTAssertTrue(app.staticTexts["Signs"].waitForExistence(timeout: 5))
        XCTAssertTrue(any("Rest your finger, then draw").exists, "the gestures are explained")
        shot("signs")
        app.buttons["Done"].tap()
        XCUIDevice.shared.orientation = .portrait
        settled(2)
        // What is not part of the piece goes in one step.
        choose(2)
        app.buttons["Bars"].firstMatch.tap()
        app.buttons["The piece begins here"].tap()
        settled(1)
        shot("begins here")
        app.buttons["Confirm"].tap()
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
            settled(3)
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
            settled(1)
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
        settled(2)
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '28 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the two pieces are not there")
        for _ in 0..<6 { if piece.isHittable { break }; app.swipeUp(velocity: 400) }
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
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        sleep(2)
        shot("the piece")
        app.swipeUp(velocity: 600)
        settled(1)
        shot("the piece, further down")
        // From bar 6 to a later one: all of them stay chosen when the notes are opened, and are seen.
        for _ in 0..<3 { app.scrollViews.firstMatch.swipeDown(velocity: .fast) }
        settled(1)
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
        settled(2)
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Learn a piece"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '77 bars'")).firstMatch
        try XCTSkipUnless(app.buttons["Start"].waitForExistence(timeout: 10) && piece.waitForExistence(timeout: 5), "the two pieces are not there")
        for _ in 0..<6 { if piece.isHittable { break }; app.swipeUp(velocity: 400) }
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
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 15))
        sleep(3)
        for part in 1...4 {
            shot("the whole piece, part \(part)")
            app.swipeUp(velocity: 500)
            settled(1)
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
        ownPhoto().tap()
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
        ownPhoto().tap()
        whole()
        let said = app.alerts["The picture was not read"]
        XCTAssertTrue(said.waitForExistence(timeout: 400))
        shot("not read")
        print("SAID \(said.staticTexts.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(said.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Take each page by itself'")).firstMatch.exists, "what to do")
        said.buttons["Cancel"].tap()
        step("kept picture")
        // The same page from a file, as two pages. A tap while the page above still goes does not arrive.
        XCTAssertTrue(app.buttons["Confirm"].waitForNonExistence(timeout: 10))
        sleep(2)
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'No music'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
        file.tap()
        XCTAssertTrue(app.buttons["Read the notes"].waitForExistence(timeout: 30))
        app.buttons["Read the notes"].tap()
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
        ownPhoto().tap()
        whole()
        let blurred = app.staticTexts["Page 1 is blurred"], read = app.buttons["Confirm"]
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

    /// The same with a PDF of two pages in Files, called "Two pages" ($PICTURES names it).
    func testReadPDF() throws {
        step("add A")
        step("own PDF")
        see("Connected")
        step("exact")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Two pages, pdf'")).firstMatch
        let here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
        file.tap()
        XCTAssertTrue(app.buttons["Read the notes"].waitForExistence(timeout: 30))
        sleep(2)
        shot("its pages")
        app.buttons["Read the notes"].tap()
        graded()
    }

    /// A PDF that holds its notes, with a bar that does not come out even ($PICTURES names it): compared with the page first, that bar marked and chosen, then a piece.
    func testPDFWithDoubts() throws {
        step("own PDF")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["From Files"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', pdf'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        try XCTSkipUnless(file.waitForExistence(timeout: 20), "$PICTURES names no file")
        file.tap()
        let use = app.buttons["Play and practise"]
        XCTAssertTrue(use.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'compared with the page first'")).firstMatch.exists)
        settled(2)
        shot("pages with notes")
        use.tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'not certain' OR label CONTAINS 'too short' OR label CONTAINS 'too long'")).firstMatch.waitForExistence(timeout: 20))
        settled(2)
        shot("compared")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Practise in every key"].waitForExistence(timeout: 30))
        shot("a piece")
    }

    /// A volume of 200 heavy pages: the app goes on while their small pictures are drawn, and also when the page closes meanwhile. The log says how long it stood still. A piece at its end is chosen by its numbers and printed by itself.
    func testManyPages() throws {
        step("add A")
        see("Connected")
        step("many pages")
        sleep(8)
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        for turn in 1...2 {
            app.buttons["From Files"].tap()
            let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Many pages, pdf'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
            if here.waitForExistence(timeout: 20) { here.tap() }
            XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
            file.tap()
            XCTAssertTrue(app.buttons["Page 1"].waitForExistence(timeout: 60), "the small pages")
            if turn == 2 {
                sleep(20)
                shot("pages")
                app.textFields["Pages"].tap()
                app.textFields["Pages"].typeText("197-199\n")
                app.buttons["Look at them"].tap()
                XCTAssertTrue(any("The pages as they were published: 3 pages").waitForExistence(timeout: 20))
                sleep(3)
                shot("the last piece")
                dialogue(app.buttons["Print"].firstMatch)
            }
            app.buttons["Done"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Page 1"].waitForNonExistence(timeout: 60))
            sleep(3)
            step("standstills \(turn)")
            sleep(3)
        }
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
        ownPhoto().tap()
        whole()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 400))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        choose(1)
        app.buttons["Left"].firstMatch.tap()
        app.buttons["Higher"].tap()
        settled(1)
        shot("read wrong")
        app.buttons["Confirm"].tap()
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
        settled(1)
        shot("put right")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        sleep(2)
        shot("the bar begins anew")
    }

    /// A passage to read that was not over 90% right stays: in free tempo until the pedal says that it is done, then with the metronome. Perfect once, the next one comes.
    func testUntilPerfect() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(#"{"waitForPedal":false}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["add A", "perfect", "exact"] { step(name) }
        see("Connected")
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        XCTAssertTrue(begun)
        func said(_ text: String, line: UInt = #line) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 90), text, line: line)
        }
        let done = app.buttons["Done"]
        // The keyboard stops on the way.
        see("Count 1", 20)
        sleep(5)
        step("leave")
        said("in free tempo, then once more in time")
        shot("not right")
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        shot("in free tempo")
        // It plays all of it, and then presses the pedal.
        see(beginning: "Free tempo: now in time", 60)
        said("perfect, on to the next one")
        shot("perfect")
        XCTAssertFalse(done.exists)
        // The first time, free tempo, the metronome again, and the next one.
        XCTAssertTrue(line(4).waitForExistence(timeout: 10))
        shot("the next one")
    }

    /// A round in free tempo stays until Done is tapped, whatever is played or not; Skip leaves the exercise, and another one comes.
    func testDoneAndSkip() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(#"{"waitForPedal":false}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["silent", "add A"] { step(name) }
        see("Connected")
        app.buttons["Scales and exercises"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        app.buttons["Start"].tap()
        let done = app.buttons["Done"], caption = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Free tempo, round 1'")).firstMatch
        func name() -> String { caption.label.components(separatedBy: "\n")[0] }
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        shot("free tempo")
        let first = name()
        sleep(4)
        XCTAssertTrue(done.exists)
        done.tap()
        see(beginning: "Free tempo: ", 5)
        XCTAssertFalse(done.exists)
        shot("with the beat")
        app.buttons["Skip"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        shot("skipped")
        XCTAssertNotEqual(name(), first)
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
            settled(1)
        }
        step("add A")
        see("Connected")
        sound {
            XCTAssertTrue(stepper("soft (49 of 127)").waitForExistence(timeout: 5))
            settled(1)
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
        sound { XCTAssertTrue(stepper("soft (54 of 127)").waitForExistence(timeout: 5)) }
        home {
            let first = "Default values of home screen, automatic practice and sound"
            for _ in 0..<8 where !app.buttons[first].isHittable { app.swipeUp() }
            reset(first)
        }
        sound { XCTAssertTrue(stepper("soft (49 of 127)").waitForExistence(timeout: 5)) }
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
        settled(1)
        app.buttons["Done"].tap()
        settled(1)
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 2") }, "kept at Cancel")
        app.buttons["Settings"].tap()
        for _ in 0..<16 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        reset("Default values")
        app.buttons["Done"].tap()
        settled(1)
        XCTAssertTrue(standing("Learning ").allSatisfy { $0.hasSuffix(" of 7") })
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(stepper("80% right, Target").waitForExistence(timeout: 5))
        stepper("80% right, Target").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(stepper("81% right, Target").waitForExistence(timeout: 3))
        shot("sight reading")
        app.buttons["Settings"].tap()
        settled(1)
        scroll(to: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The tempo stays from 76 to 86%'")).firstMatch)
        app.buttons["Done"].tap()
        settled(1)
        app.buttons["Settings"].tap()
        settled(1)
        pages("reading", 4)
        lead(to: "Count-off and metronome")
        set("4 beats at 60, Count before the start", 0, 2)
        XCTAssertTrue(stepper("2 beats at 60, Count before the start").waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        app.buttons["Settings"].tap()
        settled(1)
        shot("reading landscape")
        app.buttons["Done"].tap()
        settled(1)
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 2"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
    }

    /// The one menu: from the home page at its top, from each training at its own page, back, into another training, and what is changed there holds on its page.
    func testSettingsMenu() {
        step("add A")
        see("Connected")
        let trainings = ["Notes and chords by ear", "Playing by ear", "Chord notation", "Keys, intervals, analysis", "Rhythm", "Scales and exercises", "Progressions", "Lead sheets", "Improvisation"]
        home {
            XCTAssertTrue(app.navigationBars["Settings"].exists)
            XCTAssertTrue(app.searchFields.firstMatch.isHittable)
            for name in ["Automatic practice", "Home screen and daily targets", "Sound and keyboard"] { XCTAssertTrue(app.buttons[name].exists, name) }
            shot("top of the menu")
        }
        for name in trainings {
            enter(app.buttons[name])
            XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 10), name)
            settled(1)
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[name].buttons["Done"].waitForExistence(timeout: 5), "\(name): not its own page")
            shot("menu at \(name)")
            app.navigationBars[name].buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "\(name): no way up")
            settled(1)
            app.buttons["Done"].firstMatch.tap()
            sleep(1)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["Automatic practice"].firstMatch.waitForExistence(timeout: 10), name)
        }
        // From Rhythm into Sight reading.
        enter(app.buttons["Rhythm"])
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Rhythm"].buttons["Done"].waitForExistence(timeout: 5))
        settled(1)
        app.navigationBars["Rhythm"].buttons.firstMatch.tap()
        sleep(1)
        lead(to: "Sight reading")
        scroll(to: stepper("80% right, Target"))
        stepper("80% right, Target").buttons.element(boundBy: 1).tap()
        app.buttons["Done"].firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(stepper("81% right, Target").waitForExistence(timeout: 5))
        shot("changed from another training")
    }

    /// The gear where no exercise stands: before a keyboard is there, at the pieces, at one piece, in Repertoire; and in a check-up.
    func testSettingsFromElsewhere() {
        func gear(_ name: String, top: Bool = true, line: UInt = #line) {
            XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 10), "\(name): no gear", line: line)
            settled(1)
            app.buttons["Settings"].firstMatch.tap()
            let bar = app.navigationBars[name].buttons
            XCTAssertTrue(bar["Done"].waitForExistence(timeout: 5), "\(name): the menu does not open at it", line: line)
            shot("menu at \(name)")
            if top {
                bar.firstMatch.tap()
                XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "\(name): no way up", line: line)
            }
            app.buttons["Done"].firstMatch.tap()
            sleep(1)
        }
        // The exercises can be looked at without a keyboard.
        enter(app.buttons["Scales and exercises"])
        gear("Scales and exercises")
        app.navigationBars.buttons.firstMatch.tap()
        step("add A")
        see("Connected")
        app.buttons["Learn a piece"].tap()
        gear("Learn a piece")
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        step("keys 60 62 64 65")
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Title, key, metre"].tap()
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("Little tune")
        app.buttons["Done"].tap()
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["Little tune"].firstMatch.waitForExistence(timeout: 5))
        let row = app.staticTexts["C · 1 bar"]
        for _ in 0..<6 where !row.isHittable { app.swipeUp(velocity: 400) }
        row.tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        shot("page of a piece")
        gear("Learn a piece")
        XCTAssertTrue(line(1).waitForExistence(timeout: 5), "the piece is gone after the menu")
        settled(1)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        if app.buttons["Repertoire"].waitForExistence(timeout: 5) {
            settled(1)
            app.buttons["Repertoire"].tap()
            XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 10))
            gear("Repertoire")
        }
        // The first time in a training: its check-up is held while the menu is open.
        app.terminate()
        app.launchArguments = []
        app.launch()
        // It asks and nobody answers, so that the same question stands there after the menu.
        step("silent")
        see("Connected")
        enter(training)
        let question = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Check-up, question'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        let asked = question.label
        gear("Notes and chords by ear", top: false)
        XCTAssertTrue(question.waitForExistence(timeout: 5), "the check-up is gone after the menu")
        XCTAssertEqual(question.label, asked)
        shot("check-up after the menu")
    }

    /// The search: a name, a part of one, another word, a mistyped one, nothing; what it finds is changed where it leads to.
    func testSettingsSearch() {
        step("add A")
        see("Connected")
        func find(_ text: String, _ name: String, tap: Bool = true) {
            let field = app.searchFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            settled(1)
            field.tap()
            field.typeText(text)
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(text): \(name) is not found")
            shot("found \(text)")
            if tap { row.tap() } else { field.buttons.firstMatch.tap() }
            sleep(2)
        }
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        find("Beat volume", "Beat volume")
        XCTAssertTrue(app.navigationBars["Count-off and metronome"].exists || app.navigationBars["Sound and keyboard"].exists)
        XCTAssertTrue(stepper("100%, Beat volume").isHittable)
        stepper("100%, Beat volume").buttons.element(boundBy: 0).tap()
        XCTAssertTrue(stepper("95%, Beat volume").waitForExistence(timeout: 3))
        XCTAssertTrue(stepper("100%, Subdivision volume").exists, "the subdivision volume is separate from the beat volume")
        // From a page below, over all settings.
        find("staccato", "Staccato: held for at most")
        XCTAssertTrue(app.navigationBars["Strictness"].exists)
        XCTAssertTrue(app.staticTexts["Staccato: held for at most"].firstMatch.isHittable)
        shot("led to staccato")
        find("beep", "iPad beat sound", tap: false)
        find("time signature", "Listen time signature", tap: false)
        find("metronme", "Metronome", tap: false)
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("xylophone")
        XCTAssertTrue(app.staticTexts["Nothing found for “xylophone”."].waitForExistence(timeout: 5))
        settled(1)
        field.buttons.firstMatch.tap()
        // Behind a switch that is off: to the switch.
        find("Show them after", "Show them after", tap: false)
        app.navigationBars["Strictness"].buttons.firstMatch.tap()
        sleep(1)
        lead(to: "Count-off and metronome")
        let ticks = app.switches["Ticks between slow beats"]
        scroll(to: ticks)
        if app.staticTexts["Ticks between beats below"].exists { ticks.switches.firstMatch.tap() }
        find("Ticks between beats below", "Ticks between beats below")
        XCTAssertTrue(ticks.isHittable)
        ticks.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Ticks between beats below"].firstMatch.waitForExistence(timeout: 5))
        // One entry of a list.
        find("Cm7♭5", "Cm7♭5")
        shot("one chord")
        app.buttons["Done"].firstMatch.tap()
    }

    /// The gear while something is played: the work is held, and goes on once the menu closes.
    func testSettingsWhileWorking() {
        func gear(_ name: String, line: UInt = #line) {
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[name].buttons["Done"].waitForExistence(timeout: 5), "\(name): the menu does not open at it", line: line)
            sleep(3)
            shot("menu over \(name)")
            app.navigationBars[name].buttons["Done"].tap()
            sleep(1)
        }
        // Nobody plays: the round in free tempo stays.
        for name in ["silent", "add A"] { step(name) }
        see("Connected")
        enter(app.buttons["Rhythm"])
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        settled(1)
        app.buttons["Start"].tap()
        // Standing ready, in the count-off, in the middle, and in a pause.
        gear("Rhythm")
        step("pedal")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10))
        gear("Rhythm")
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10), "no count-off after the menu")
        sleep(6)
        gear("Rhythm")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10) && !app.buttons["Continue"].exists, "it does not go on by itself")
        app.buttons["Pause"].tap()
        gear("Rhythm")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5), "a pause stays one")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        // In Automatic practice, on the card and in the check-up that the first training begins with.
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 10))
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        sleep(12)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Begin now"].waitForExistence(timeout: 5), "the card went on under the menu")
        app.buttons["Begin now"].tap()
        XCTAssertTrue(app.buttons["Next training"].waitForExistence(timeout: 10))
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("menu in Automatic practice")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Next training"].waitForExistence(timeout: 5))
    }

    /// Changes in the middle of an exercise: one without a part in it, one of the count-off, one that asks for another exercise; upright and across.
    func testSettingsChangeWhileWorking() {
        func change(_ change: () -> Void) {
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Rhythm"].buttons["Done"].waitForExistence(timeout: 5))
            change()
            app.buttons["Done"].firstMatch.tap()
        }
        func plays() { XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 15), "no count-off"); sleep(5) }
        let gone = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'the new settings'")).firstMatch
        app.terminate()
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        for name in ["leave", "add A", "silent"] { step(name) }
        see("Connected")
        enter(app.buttons["Rhythm"])
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        settled(1)
        app.buttons["Start"].tap()
        step("pedal")
        // The first round is one in free tempo; the one after it has the beat, so that each start has its count-off.
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 15))
        app.buttons["Done"].tap()
        plays()
        shot("before a change")
        // The volume: the exercise goes on.
        change {
            menuBar.buttons.firstMatch.tap()
            sleep(1)
            lead(to: "Count-off and metronome")
            scroll(to: stepper("100%, Beat volume"))
            stepper("100%, Beat volume").buttons.element(boundBy: 0).tap()
        }
        plays()
        XCTAssertFalse(gone.exists, "the volume took the exercise away")
        shot("after the volume")
        XCUIDevice.shared.orientation = .landscapeLeft
        // Another count-off: it comes again whole, with six beats before it.
        change {
            menuBar.buttons.firstMatch.tap()
            sleep(1)
            lead(to: "Count-off and metronome")
            shot("menu across")
            let count = app.steppers.matching(NSPredicate(format: "label ENDSWITH 'Count before the start'")).firstMatch
            scroll(to: count)
            for _ in 0..<4 { count.buttons.element(boundBy: 1).tap() }
        }
        plays()
        XCTAssertFalse(gone.exists, "the count-off took the exercise away")
        shot("after the count-off")
        XCUIDevice.shared.orientation = .portrait
        // By hand in place of the automatic mode: another exercise, and the page says so.
        change {
            let automatic = app.switches["Automatic"]
            scroll(to: automatic)
            automatic.switches.firstMatch.tap()
        }
        XCTAssertTrue(gone.waitForExistence(timeout: 5), "nothing is said of the exercise that went")
        shot("another exercise")
        // By hand the first round is always one in free tempo.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Free tempo, round 1'")).firstMatch.waitForExistence(timeout: 5))
        // On the page before it stands as in the menu.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.switches["Automatic"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Automatic"].value as? String, "0")
    }

    /// Another colour for the right notes, picked as the user does; the pictures show it on the staff.
    func testColor() {
        // In a simulator without the services that no test needs it is a button, else a colour well.
        let well = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Color of right notes' AND elementType != %d", XCUIElement.ElementType.staticText.rawValue)).firstMatch
        step("add A")
        see("Connected")
        app.buttons["Sight reading"].tap()
        book()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        lead(to: "Sheet music and colors")
        let grid = app.otherElements["Color Spectrum"].firstMatch
        for _ in 0..<3 where !grid.exists { well.tap(); _ = grid.waitForExistence(timeout: 5) }
        XCTAssertTrue(grid.exists)
        // A blue in the middle of the grid's second column.
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.125, dy: 0.45)).tap()
        shot("picker")
        // Beside the picker, it closes.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.45)).tap()
        settled(1)
        shot("beside")
        print("PICKER still there: \(grid.exists)")
        func right() -> String { well.value as? String ?? "" }
        // iPadOS 27 calls it azure.
        func isBlue() -> Bool { right().contains("blue") || right().contains("azure") }
        XCTAssertTrue(isBlue(), right())
        app.buttons["Done"].tap()
        settled(1)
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
        lead(to: "Sheet music and colors")
        XCTAssertTrue(isBlue(), right())
        app.navigationBars.buttons.firstMatch.tap()
        // Up to the top page, where the first values of what all trainings share are.
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        let shared = "Default values of what all trainings share"
        for _ in 0..<12 where !(app.buttons[shared].exists && app.buttons[shared].isHittable) { app.swipeUp(velocity: 600) }
        reset(shared)
        for _ in 0..<8 where !(app.buttons["Sheet music and colors"].exists && app.buttons["Sheet music and colors"].isHittable) { app.swipeDown(velocity: 400) }
        lead(to: "Sheet music and colors")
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
            settled(1)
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
        // While a question is open the page does not tell what comes next.
        app.buttons["Pause"].tap()
        let note = standing("Next: ")
        XCTAssertEqual(note.count, 1)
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
        sound {
            for _ in 0..<8 where !stepper("20 ms").exists { app.swipeUp(velocity: 400) }
            XCTAssertTrue(stepper("20 ms").exists)
        }
        enter(training)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        sleep(2)
        shot("ear, first size")
        app.buttons["Settings"].tap()
        set("5, Rows", 1, 5)
        XCTAssertTrue(stepper("10, Rows").waitForExistence(timeout: 3))
        page("Questions") {
            set("100%, Size of the staff", 0, 5)
            XCTAssertTrue(stepper("50%, Size of the staff").waitForExistence(timeout: 3))
        }
        shot("ear settings")
        app.buttons["Done"].tap()
        settled(2)
        shot("ear, half the size, 10 rows")
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        shot("ear landscape, 10 rows")
        XCUIDevice.shared.orientation = .portrait
        settled(2)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        page("Sheet music and colors") {
            for _ in 0..<20 where !app.switches["Cursor that moves with the music"].isHittable { app.swipeUp(velocity: 400) }
            app.switches["Cursor that moves with the music"].switches.firstMatch.tap()
            set("100% of the width, Size of the music", 0, 6)
            XCTAssertTrue(stepper("70% of the width, Size of the music").waitForExistence(timeout: 3))
            shot("reading settings, sheet music")
        }
        lead(to: "Pedal")
        for _ in 0..<20 where !app.buttons["Left"].isHittable { app.swipeUp(velocity: 400) }
        app.buttons["Left"].tap()
        shot("reading settings, pedal")
        app.buttons["Done"].tap()
        settled(1)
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
        // Without a target and without any time today it has no number of today.
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Sight reading'")).firstMatch.exists)
        enter(training)
        see("Automatic")
        sleep(45)
        app.navigationBars.buttons.firstMatch.tap()
        settled(1)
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
        settled(2)
        shot("a week, landscape")
        XCUIDevice.shared.orientation = .portrait
        settled(2)
        app.buttons["Statistics"].tap()
        XCTAssertTrue(app.buttons["30 days"].waitForExistence(timeout: 5))
        for span in ["30 days", "7 days", "12 months", "All time"] {
            app.buttons[span].tap()
            settled(1)
            shot("statistics, \(span)")
        }
        // The trainings stand below the chart and the numbers, by their cards.
        let own = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notes and chords by ear: '")).firstMatch
        for _ in 0..<10 where !(own.exists && own.isHittable) { app.swipeUp(velocity: 400) }
        own.tap()
        settled(2)
        shot("one training")
        // The heading stands in capitals.
        let errors = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Most errors, all time'")).firstMatch
        for _ in 0..<8 where !errors.exists { app.swipeUp(velocity: 400) }
        XCTAssertTrue(errors.waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        app.swipeUp()
        settled(1)
        shot("statistics, below")
        app.terminate()
        outside("all history")
        app.launch()
        see("Connected")
        XCTAssertEqual(label("7 days Scales and exercises"), "7 days Scales and exercises: 48 min")
        // The line of each group is as large as the first one.
        let groups = ["Reading", "Listening", "Theory", "Technique", "Pieces", "Making music"].map { name in app.staticTexts.matching(identifier: name).allElementsBoundByIndex.map(\.frame).max { $0.minY < $1.minY } ?? .zero }
        print("PRACTICE groups \(groups)")
        for group in groups { XCTAssertEqual(group.height, groups[0].height, accuracy: 0.6) }
        /// However much stands above them, each training can be tapped.
        func reach(_ way: String) {
            for name in ["Sight reading", "Rhythm", "Notes and chords by ear", "Playing by ear", "Scales and exercises", "Chord notation", "Progressions", "Lead sheets", "Keys, intervals, analysis", "Learn a piece", "Improvisation"] {
                let button = app.buttons[name]
                for _ in 0..<3 where !button.isHittable { app.swipeUp() }
                XCTAssertTrue(button.isHittable, "\(name) cannot be reached, \(way)")
            }
        }
        shot("a week of all trainings")
        reach("upright")
        shot("scrolled")
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        app.swipeDown()
        settled(1)
        shot("a week of all trainings, landscape")
        reach("on its side")
        XCUIDevice.shared.orientation = .portrait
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
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 400))
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        /// The number of the last bar, at the end of the page.
        func last() -> Int {
            for _ in 0..<4 { app.scrollViews.firstMatch.swipeUp(velocity: .fast) }
            settled(1)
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
        app.buttons["Confirm"].tap()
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
        app.buttons["Confirm"].tap()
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

    /// Everything on the keyboard: the metronome and the singer sound from a piano that answers, else from the iPad (what the piano gets stands in the log of
    /// the test's keyboard), and the switch puts the metronome back on the iPad.
    func testPianoSounds() {
        func begin(_ keyboard: String, _ more: [String] = [], chooses: String? = nil) {
            app.terminate()
            let settings = #"{"tempo":100,"ahead":2,"reading":{"kinds":["Accompaniment"]},"options":{"sings":true}}"#
            app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"] + more
            app.launch()
            for name in ["leave", keyboard, "exact"] { step(name) }
            if let chooses {
                sound {
                    let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", chooses)).firstMatch
                    scroll(to: other)
                    other.tap()
                }
            }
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
        sound {
            let pianoSwitch = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Metronome from the piano'")).firstMatch
            scroll(to: pianoSwitch)
            shot("the switch")
            XCTAssertTrue(pianoSwitch.exists)
        }
        begin("add A", ["-clicksOnKeyboard", "NO"])
        begin("add B", chooses: "Piano-B")
    }

    /// The two clicks of the metronome, on the beat and between slow beats, their volume and sound: on the home page, on the page of a training, and while it is
    /// played, from the next click on. A chosen sound plays from the piano as its own drum pair while the piano's clicks are on; off, the iPad plays it. What the
    /// piano gets stands in the log of the test's keyboard.
    func testMetronome() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard", "-settings", "<" + Data(#"{"tempo":50,"autoKeys":false,"ahead":2}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A", "exact"] { step(name) }
        see("Connected")
        // Its value stands before its name: "100%, Beat volume".
        let beatVolume = app.steppers.matching(NSPredicate(format: "label ENDSWITH %@", "Beat volume")).firstMatch
        let subVolume = app.steppers.matching(NSPredicate(format: "label ENDSWITH %@", "Subdivision volume")).firstMatch
        func stands(at text: String, _ volume: XCUIElement, _ name: String, line: UInt = #line) {
            XCTAssertTrue(app.steppers["\(text), \(name)"].firstMatch.waitForExistence(timeout: 3), "\(name) \(text): \(volume.label)", line: line)
        }
        func change(_ volume: XCUIElement, _ name: String, _ count: Int, _ button: Int, to text: String, line: UInt = #line) {
            for _ in 0..<count { volume.buttons.element(boundBy: button).tap() }
            stands(at: text, volume, name, line: line)
            print("VOLUME \(name) \(text)")
        }
        func menuButton(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        func seek(_ element: XCUIElement, line: UInt = #line) {
            func low(_ own: XCUIElement) -> Bool { own.exists && own.isHittable && own.frame.midY > 1000 }
            for _ in 0..<10 where !(element.exists && element.isHittable) || low(element) { app.swipeUp(velocity: 500) }
            for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeDown(velocity: 500) }
            XCTAssertTrue(element.exists, "not reached: \(element)", line: line)
        }
        func choose(_ row: String, _ name: String, line: UInt = #line) {
            let button = menuButton(row)
            seek(button, line: line)
            button.tap()
            let choice = app.buttons[name].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "\(name) is not in the \(row) menu", line: line)
            choice.tap()
            XCTAssertTrue(any(name).waitForExistence(timeout: 5), "\(name) is not shown after choosing it in \(row)", line: line)
        }
        sound {
            seek(beatVolume)
            change(beatVolume, "Beat volume", 8, 0, to: "60%")
            seek(subVolume)
            stands(at: "100%", subVolume, "Subdivision volume")
            change(subVolume, "Subdivision volume", 4, 0, to: "80%")
            stands(at: "60%", beatVolume, "Beat volume")
            seek(menuButton("Keyboard beat sound"))
            XCTAssertTrue(any("Low Wood Block").waitForExistence(timeout: 5), "the default keyboard beat is the Woodblock mapping")
            seek(menuButton("Keyboard subdivision sound"))
            XCTAssertTrue(any("Hi Wood Block").waitForExistence(timeout: 5), "the default keyboard subdivision is the Woodblock mapping")
            seek(menuButton("iPad beat sound"))
            XCTAssertTrue(any("Korg KDM-3").waitForExistence(timeout: 5), "the default iPad sound is Korg KDM-3")
            choose("iPad beat sound", "Piano Marvel")
            choose("iPad subdivision sound", "Beep")
            let listenTempo = app.buttons["90, Listen tempo"].firstMatch
            seek(listenTempo)
            listenTempo.tap()
            XCTAssertTrue(app.staticTexts["90 quarter notes a minute"].waitForExistence(timeout: 3), "the listen tempo changes")
            choose("Listen time signature", "3/4")
            let source = app.switches["Metronome from the piano"].firstMatch
            seek(source)
            XCTAssertEqual(source.value as? String, "1", "a chosen sound plays through the piano while its clicks are on")
            shot("home page")
        }
        // The listen button plays the beat and subdivision sounds at the chosen tempo and time signature; next/previous move through the list while it plays.
        sound {
            let listen = app.buttons["Listen to the metronome"].firstMatch
            seek(listen)
            listen.tap()
            XCTAssertTrue(app.buttons["Stop listening"].waitForExistence(timeout: 5), "the listen button starts the metronome")
            sleep(3)
            let nextBeat = app.buttons["Next keyboard beat sound"].firstMatch
            seek(nextBeat)
            nextBeat.tap()
            XCTAssertTrue(any("Mute Cuica").waitForExistence(timeout: 5), "the next keyboard beat sound is shown")
            sleep(3)
            let nextSubdivision = app.buttons["Next keyboard subdivision sound"].firstMatch
            seek(nextSubdivision)
            nextSubdivision.tap()
            XCTAssertTrue(any("Low Wood Block").waitForExistence(timeout: 3), "the next keyboard subdivision sound is shown")
            sleep(3)
            let nextBeatAgain = app.buttons["Next keyboard beat sound"].firstMatch
            seek(nextBeatAgain)
            nextBeatAgain.tap()
            XCTAssertTrue(any("Open Cuica").waitForExistence(timeout: 3), "the next keyboard beat sound is shown")
            sleep(3)
            let previousBeat = app.buttons["Previous keyboard beat sound"].firstMatch
            seek(previousBeat)
            previousBeat.tap()
            XCTAssertTrue(any("Mute Cuica").waitForExistence(timeout: 3), "the previous keyboard beat sound is shown")
            sleep(3)
            let stop = app.buttons["Stop listening"].firstMatch
            seek(stop)
            XCTAssertTrue(stop.exists, "stepping keeps the listen metronome playing")
            stop.tap()
            XCTAssertTrue(app.buttons["Listen to the metronome"].waitForExistence(timeout: 5), "a second tap stops the listen metronome")
            shot("metronome sounds")
        }
        app.buttons["Rhythm"].tap()
        scroll(to: beatVolume)
        stands(at: "60%", beatVolume, "Beat volume")
        stands(at: "80%", subVolume, "Subdivision volume")
        seek(menuButton("iPad beat sound"))
        XCTAssertTrue(any("Piano Marvel").waitForExistence(timeout: 5))
        seek(menuButton("iPad subdivision sound"))
        XCTAssertTrue(any("Beep").waitForExistence(timeout: 5))
        shot("training")
        step("pedal")
        XCTAssertTrue(begun)
        sleep(12)
        app.buttons["Metronome sound"].tap()
        XCTAssertTrue(beatVolume.waitForExistence(timeout: 5))
        shot("while it ticks")
        change(beatVolume, "Beat volume", 11, 0, to: "5%")
        stands(at: "80%", subVolume, "Subdivision volume")
        beatVolume.buttons.element(boundBy: 0).tap()
        stands(at: "5%", beatVolume, "Beat volume")
        // While it ticks the next beat uses the sound chosen by the arrows.
        let popoverNext = app.buttons["Next keyboard beat sound"].firstMatch
        seek(popoverNext)
        popoverNext.tap()
        XCTAssertTrue(any("Open Cuica").waitForExistence(timeout: 3), "the next keyboard beat sound in the popover")
        sleep(6)
        change(beatVolume, "Beat volume", 11, 1, to: "60%")
        sleep(6)
        let source = app.switches["Metronome from the piano"].firstMatch
        seek(source)
        XCTAssertEqual(source.value as? String, "1", "a chosen sound keeps the piano's clicks on")
        source.switches.firstMatch.tap()
        print("SOURCE the iPad")
        XCTAssertEqual(source.value as? String, "0")
        sleep(6)
        source.switches.firstMatch.tap()
        print("SOURCE the piano")
        XCTAssertEqual(source.value as? String, "1")
        sleep(6)
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(3)
        shot("while it ticks, across")
        app.terminate()
        app.launch()
        see("Connected")
        sound {
            scroll(to: beatVolume)
            stands(at: "60%", beatVolume, "Beat volume")
            stands(at: "80%", subVolume, "Subdivision volume")
            // From the top of the page to its end: held across, a swipe down moves the sheet of the settings, not its page.
            seek(menuButton("Keyboard beat sound"))
            XCTAssertTrue(any("Open Cuica").waitForExistence(timeout: 5), "the keyboard beat chosen while ticking stays")
            seek(menuButton("Keyboard subdivision sound"))
            XCTAssertTrue(any("Low Wood Block").waitForExistence(timeout: 5), "the keyboard subdivision chosen earlier stays")
            seek(menuButton("iPad beat sound"))
            XCTAssertTrue(any("Piano Marvel").waitForExistence(timeout: 5))
            seek(menuButton("iPad subdivision sound"))
            XCTAssertTrue(any("Beep").waitForExistence(timeout: 5))
            seek(app.buttons["90, Listen tempo"].firstMatch)
            XCTAssertTrue(app.staticTexts["90 quarter notes a minute"].waitForExistence(timeout: 3), "the listen tempo stays")
            seek(menuButton("Listen time signature"))
            XCTAssertTrue(any("3/4").waitForExistence(timeout: 3), "the listen time signature stays")
            let saved = app.switches["Metronome from the piano"].firstMatch
            seek(saved)
            XCTAssertEqual(saved.value as? String, "1", "the piano's clicks stay on after relaunch")
        }
        // The listen preview subdivides at every tempo up to 600 clicks a minute: 4/4 in two, 6/8 in threes.
        func quickListen(_ tempo: Int, _ metre: String, for seconds: UInt32) {
            app.terminate()
            let settings = "<" + Data(#"{"tempo":50,"autoKeys":false,"ahead":2}"#.utf8).map { String(format: "%02x", $0) }.joined() + ">"
            app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard", "-settings", settings, "-listenTempo", "\(tempo)", "-listenMetre", metre]
            app.launch()
            see("Connected")
            sound {
                let start = app.buttons["Listen to the metronome"].firstMatch
                seek(start)
                start.tap()
                XCTAssertTrue(app.buttons["Stop listening"].waitForExistence(timeout: 5), "the listen metronome starts in \(metre) at \(tempo)")
                print("LISTEN \(metre) \(tempo)")
                sleep(seconds)
                let stop = app.buttons["Stop listening"].firstMatch
                seek(stop)
                stop.tap()
                XCTAssertTrue(app.buttons["Listen to the metronome"].waitForExistence(timeout: 5), "the listen metronome stops")
            }
        }
        quickListen(120, "4/4", for: 3)
        quickListen(60, "6/8", for: 4)
        quickListen(59, "4/4", for: 5)
    }

    /// Going through the sounds of the metronome: one for both, at 120, each at its own volume; one is hidden, heard among the hidden ones and brought back. The tempo by each way.
    func testMetronomeSounds() {
        app.terminate()
        app.launchArguments = ["-checkUp", "NO", "-output", "Everything on the keyboard"]
        app.launch()
        for name in ["leave", "add A"] { step(name) }
        see("Connected")
        func seek(_ element: XCUIElement, line: UInt = #line) {
            func isThere() -> Bool { element.exists && element.isHittable && element.frame.midY < app.frame.height * 0.9 }
            for turn in 0..<24 {
                if isThere() { return }
                turn < 12 ? app.swipeUp(velocity: 400) : app.swipeDown(velocity: 400)
            }
            XCTFail("not reached: \(element)", line: line)
        }
        func press(_ name: String, _ times: Int = 1, line: UInt = #line) {
            let button = app.buttons[name].firstMatch
            seek(button, line: line)
            for _ in 0..<times { button.tap() }
        }
        func shows(_ sound: String, line: UInt = #line) { XCTAssertTrue(any(sound).waitForExistence(timeout: 3), "not shown: \(sound)", line: line) }
        func tempo(_ value: Int, line: UInt = #line) { XCTAssertTrue(app.staticTexts["\(value) quarter notes a minute"].waitForExistence(timeout: 5), "not at \(value)", line: line) }
        let toggle = app.switches["Same sound for beat and subdivision"].firstMatch
        sound {
            seek(stepper("100%, Beat volume"))
            for _ in 0..<10 { app.steppers.matching(NSPredicate(format: "label ENDSWITH 'Beat volume'")).firstMatch.buttons.element(boundBy: 0).tap() }
            for _ in 0..<16 { app.steppers.matching(NSPredicate(format: "label ENDSWITH 'Subdivision volume'")).firstMatch.buttons.element(boundBy: 0).tap() }
            XCTAssertTrue(stepper("50%, Beat volume").exists && stepper("20%, Subdivision volume").exists)
            shot("two sounds")
            seek(toggle)
            toggle.switches.firstMatch.tap()
            press("120, Listen tempo")
            tempo(120)
            press("Listen to the metronome")
            for name in ["Mute Cuica", "Open Cuica", "Mute Triangle"] {
                press("Next keyboard beat sound")
                shows(name)
                print("SOUND \(name)")
                sleep(2)
            }
            shot("one sound for both")
            press("Hide Mute Triangle, keyboard beat sound")
            shows("Open Triangle")
            press("Previous keyboard beat sound")
            shows("Open Cuica")
            press("Show 1 hidden sounds")
            press("Next keyboard beat sound")
            shows("Mute Triangle")
            print("SOUND hidden Mute Triangle")
            sleep(2)
            shot("among the hidden")
            press("Bring back Mute Triangle, keyboard beat sound")
            press("Done with hidden sounds")
            shows("Mute Triangle")
            press("Hide Mute Triangle, keyboard beat sound")
            press("Hide Korg KDM-3, iPad beat sound")
            shows("Piano Marvel")
            press("Stop listening")
            seek(toggle)
            toggle.switches.firstMatch.tap()
            shows("Low Wood Block")
            shows("Hi Wood Block")
            // The wheel: a tap beside its middle, a slow turn, a fast one, and each of the usual tempos.
            seek(app.buttons["30, Listen tempo"].firstMatch)
            for value in [30, 60, 90, 160, 200, 120] { press("\(value), Listen tempo"); tempo(value) }
            let wheel = app.pickerWheels.firstMatch
            print("WHEEL \(wheel.debugDescription)")
            func at(_ x: CGFloat) -> XCUICoordinate { wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: x, dy: 0)) }
            at(46).tap()
            tempo(121)
            at(100).press(forDuration: 0.05, thenDragTo: at(-38), withVelocity: 120, thenHoldForDuration: 0.3)
            tempo(124)
            shot("wheel")
            func now() -> Int { Int(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' quarter notes a minute'")).firstMatch.label.prefix { $0 != " " }) ?? 0 }
            for speed: Double in [1500, 4000, 8000] {
                let before = now()
                at(150).press(forDuration: 0.02, thenDragTo: at(-150), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0)
                sleep(4)
                print("WHEEL at \(speed) points a second: \(before) to \(now())")
                // 300 points are six or seven numbers: the rest it runs by itself.
                XCTAssertGreaterThan(now(), before + 10, "a fast turn runs on")
            }
        }
        app.terminate()
        app.launch()
        see("Connected")
        sound {
            press("Show 2 hidden sounds")
            press("Next keyboard beat sound")
            shows("Mute Triangle")
            press("Done with hidden sounds")
            shows("Low Wood Block")
            XCUIDevice.shared.orientation = .landscapeLeft
            settled(2)
            seek(app.buttons["30, Listen tempo"].firstMatch)
            shot("across")
        }
        // With large text the usual tempos stand in two lines.
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        see("Connected")
        sound {
            press("Next keyboard beat sound")
            shot("large text")
            press("200, Listen tempo")
            tempo(200)
            shot("large text, tempo")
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
            XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5), title)
            shot("\(title) paused")
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(title) does not go on")
            // The settings hold it, and it goes on by itself.
            if app.buttons["Settings"].exists {
                app.buttons["Settings"].tap()
                XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
                settled(1)
                app.buttons["Done"].tap()
                XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(title) after the settings")
            }
        }
        for title in ["Notes and chords by ear", "Playing by ear", "Chord notation", "Keys, intervals, analysis", "Sight reading", "Rhythm", "Scales and exercises", "Progressions", "Lead sheets", "Improvisation"] {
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
        let all = ["solo": "Improvisation", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "harmony": "Progressions", "leads": "Lead sheets", "keys": "Sight reading", "rhythm": "Rhythm", "technique": "Scales and exercises"]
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
                return all.filter { !$0.isEmpty && Int($0) == nil && !$0.hasPrefix("Count ") && !$0.contains(" left") && !$0.contains(" minute") }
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
    func fixed(_ what: String, _ isThere: @autoclosure () -> Bool, line: UInt = #line) {
        // The page shows it a moment after the tap or the return key.
        let end = Date.now + 5
        while !isLost, !isThere(), .now < end { usleep(200_000) }
        // A tap that found no place says nothing of what is there.
        let isRight = !isLost && isThere()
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
