import XCTest

/// The common ways through the app, by taps and at the piano's pace, each once and in at most 45 seconds. What a rule does in every case and how each page
/// lies is shown without them (docs/tests.md).
extension UITests {
    /// The first start with these settings: nothing is tapped to set them.
    private func start(_ settings: String = "{}", _ steps: [String] = ["exact"]) {
        app.launchArguments = ["-checkUp", "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["add A"] + steps { step(name) }
        pair()
    }

    /// Without a keyboard no training that needs one opens; with it all do. A card opens and closes.
    func testWayFirstStart() {
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
        // Without a keyboard the trainings open, too: some of their questions are answered by a tap.
        XCTAssertTrue(training.isEnabled)
        step("add A")
        pair()
        open("Past 7 days")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '7 days Chord notation'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        shot("the card is open")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Past 7 days: '")).firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    /// The pedal starts, a line is played with one wrong key and judged, the pedal pauses, and after it the same line goes on.
    func testWaySightReading() {
        start(#"{"autoKeys":false,"once":true,"tempo":120,"reading":{"chosen":["Exercises/BachScholar/Sight-Reading & Harmony"]}}"#, [])
        app.buttons["Sight reading"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        step("pedal")
        XCTAssertTrue(begun)
        hold(60) { colours(1).first ?? 0 < 10 }
        // The second line, of which the keyboard plays nothing, has begun.
        hold(40) { colours(2).dropFirst(2).first ?? 0 == 0 }
        step("pedal")
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 3))
        let second = colours(2), share = accuracy()
        XCTAssertGreaterThan(second.dropFirst(2).first ?? 0, 0)
        shot("paused")
        sleep(1)
        XCTAssertEqual(colours(2), second)
        // In a break the present line stands at the top, and a finger brings back the one before it.
        scroll(to: line(1), above: true)
        XCTAssertEqual(colours(1).dropFirst(), [0, 0, 1])
        step("pedal")
        XCTAssertTrue(begun)
        // The piano plays the rest of the line late or not at all, as the pause fell: the coloured notes become more either way.
        func judged(_ colours: [Int]) -> Int { colours.prefix(3).reduce(0, +) }
        hold(40) { judged(colours(2)) <= judged(second) }
        XCTAssertGreaterThan(judged(colours(2)), judged(second))
        hold(40) { accuracy() >= share }
        XCTAssertLessThan(accuracy(), share)
    }

    /// A question sounds, a wrong key is told, the right one after it shows the note, and the next question follows.
    func testWayNotesByEar() {
        start(#"{"autoNotes":false}"#, ["silent"])
        enter(training)
        see("Play the note")
        XCTAssertTrue(empty.exists)
        step("wrong")
        see("Incorrect")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        shot("the note")
        step("right")
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        XCTAssertEqual(score().first, 0)
        XCTAssertGreaterThan(score().dropFirst().first ?? 0, 0)
    }

    /// Three trainings follow each other, each begun by the pedal; then its end says what was done.
    func testWayAutomaticPractice() {
        start("{}", ["perfect", "exact"])
        app.buttons["Automatic practice"].tap()
        for number in 1...3 {
            XCTAssertTrue(app.buttons["Next training"].waitForExistence(timeout: 20), "training \(number)")
            see(sign, 5)
            step("pedal")
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "training \(number) begins")
            sleep(3)
            shot("training \(number)")
            if number < 3 { app.buttons["Next training"].tap(); see("Next", 5) }
        }
        app.buttons["End"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'This session'")).firstMatch.waitForExistence(timeout: 5))
        shot("the end")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Automatic practice"].waitForExistence(timeout: 5))
    }

    /// What was chosen behind the gear holds after a new start.
    func testWaySettingKept() {
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        step("add A")
        pair()
        let own = app.buttons["Everything on the iPad"]
        sound { XCTAssertFalse(own.isSelected); own.tap() }
        app.terminate()
        app.launch()
        connected()
        sound {
            XCTAssertTrue(own.isSelected); shot("kept")
            // The sheet stays open while the iPad is turned, whole on the screen each time.
            for way in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = way
                let list = app.collectionViews.firstMatch.frame, bar = app.navigationBars["Sound and keyboard"].frame
                print("SHEET \(way.rawValue): \(bar.union(list)) of \(app.frame)")
                XCTAssertTrue((app.frame.width > app.frame.height) == way.isLandscape && app.frame.contains(bar.union(list)) && app.buttons["Done"].isHittable, "the sheet is whole: \(bar) and \(list) of \(app.frame)")
            }
        }
    }

    /// A piece is found, added, opened, and two of its bars are played; the iPad lies on its side.
    func testWayRepertoire() throws {
        start()
        XCUIDevice.shared.orientation = .landscapeLeft
        settled(2)
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(title("Next pieces").waitForExistence(timeout: 20))
        write("chopin op 28 no 4")
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Prelude in E minor'")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10))
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(title("Want to play").waitForExistence(timeout: 5))
        piece.tap()
        XCTAssertTrue(app.buttons["Work on it"].waitForExistence(timeout: 10))
        app.buttons["Work on it"].tap()
        XCTAssertTrue(line(1).waitForExistence(timeout: 30))
        // Held across, iPadOS goes on leaving room for the keyboard of the search.
        XCTAssertGreaterThan(app.buttons["Listen"].frame.maxY, 0.8 * app.frame.height, "the page ends above its lower edge")
        // Along a line to its end, where the finger is further across than the page is high: the page stays.
        let height = bar(1).frame.midY, last = (2...12).last { bar($0).exists && abs(bar($0).frame.midY - height) < 3 } ?? 2, middle = CGVector(dx: 0.5, dy: 0.5)
        bar(1).coordinate(withNormalizedOffset: middle).press(forDuration: 0.6, thenDragTo: bar(last).coordinate(withNormalizedOffset: middle), withVelocity: .default, thenHoldForDuration: 1)
        see(beginning: "Bars 1 to \(last)")
        XCTAssertFalse(bar(last + 1).isSelected, "the page went on under the finger")
        played(1, 2)
        XCUIDevice.shared.orientation = .portrait
    }

    /// Two bars of the piece that stands there, in free tempo, to the report.
    private func played(_ first: Int, _ last: Int, line: UInt = #line) {
        choose(first, to: last)
        app.buttons["Free tempo"].tap()
        app.buttons["Play"].tap()
        let report = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Free tempo · '")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30), "the report", line: line)
        print("REPORT \(report.label)")
        shot("played")
    }

    /// A photo of a page is read, one bar corrected on the page made larger by two fingers with the iPad on its side, the piece confirmed and played.
    func testWayPhoto() throws {
        start()
        step("picture")
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 5), "this copy of the app has no reader")
        photo()
        whole()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 120))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(line(1).waitForExistence(timeout: 10))
        settled(2)
        // The bar in the middle stays between the fingers.
        let middle = line(1).frame.midX, own = (1...12).first { bar($0).exists && bar($0).frame.maxX > middle } ?? 1, width = bar(own).frame.width
        line(1).pinch(withScale: 2, velocity: 4)
        settled(2)
        XCTAssertGreaterThan(bar(own).frame.width, 1.5 * width)
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
        choose(own)
        app.buttons["Touch"].firstMatch.tap()
        app.buttons["Tenuto"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        shot("corrected")
        XCUIDevice.shared.orientation = .portrait
        app.buttons["Done"].tap()
        let piece = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' bars'")).firstMatch
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        scroll(to: piece)
        piece.tap()
        XCTAssertTrue(app.buttons["Change notes"].waitForExistence(timeout: 10))
        played(1, 2)
    }

    /// A PDF out of Files that holds its notes becomes a piece.
    func testWayPDF() throws {
        start()
        step("own PDF")
        app.buttons["Learn a piece"].tap()
        XCTAssertTrue(app.buttons["From Files"].waitForExistence(timeout: 10))
        app.buttons["From Files"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Own PDF'")).firstMatch, here = app.cells["DOC.sidebar.item.On My iPad"]
        if here.waitForExistence(timeout: 20) { here.tap() }
        XCTAssertTrue(file.waitForExistence(timeout: 20), "the file in Files")
        file.tap()
        XCTAssertTrue(app.buttons["Play and practise"].waitForExistence(timeout: 30))
        app.buttons["Play and practise"].tap()
        // The page of the file has a Done, too, until it is gone.
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30))
        let done = app.buttons.matching(identifier: "Done")
        for _ in 0..<20 { if done.count == 1 { break }; usleep(500_000) }
        done.firstMatch.tap()
        XCTAssertTrue(app.buttons["Practise in every key"].waitForExistence(timeout: 30))
        shot("a piece")
    }

    /// A picture that the photo app shares opens this one with the choice of what to read.
    func testWayShare() {
        app.launch()
        app.terminate()
        step("picture")
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow"), system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        photos.launch()
        let all = photos.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '"))
        // The questions of the first start come at any moment, over the pictures. Of the last picture only the upper part is free of the bar at the bottom.
        for _ in 0..<12 {
            if photos.buttons["Share"].firstMatch.waitForExistence(timeout: 2) { break }
            for button in [system.buttons["Don’t Allow"], photos.buttons["Continue"], photos.buttons["Not Now"]] where button.exists { button.tap() }
            if all.count > 0 { all.element(boundBy: all.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap() }
        }
        let own = photos.cells.matching(NSPredicate(format: "label CONTAINS 'Piano Training'")).firstMatch
        // For half a minute after the app was installed, on a busy Mac longer, the simulator takes this way into it and nothing comes: then it is shared once more.
        for turn in 1...8 {
            if !own.exists { photos.buttons["Share"].firstMatch.tap() }
            XCTAssertTrue(own.waitForExistence(timeout: 10))
            // A tap while the sheet is still coming is lost.
            var place = CGRect.null
            for _ in 0..<20 { if own.frame == place { break }; place = own.frame; usleep(500_000) }
            own.tap()
            print("SHARED \(turn)")
            if app.wait(for: .runningForeground, timeout: 15) { break }
        }
        XCTAssertEqual(app.state, .runningForeground, "the app comes by itself")
        XCTAssertTrue(app.buttons["The whole piece"].waitForExistence(timeout: 20))
        shot("the picture came")
    }

    /// Two bars of a photo become an exercise of Scales and exercises, and it begins.
    func testWayFewBars() throws {
        start()
        step("picture")
        app.buttons["Scales and exercises"].tap()
        try XCTSkipUnless(app.buttons["Photo or screenshot"].waitForExistence(timeout: 10), "this copy of the app has no reader")
        photo()
        bars(1, 2, "two bars")
        app.buttons["Practise"].tap()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 20))
        app.buttons["Begin"].tap()
        XCTAssertTrue(begun)
        shot("the exercise")
    }

    /// The number under a barcode brings the book, which opens with its pieces.
    func testWayMyBooks() throws {
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 20), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.buttons["My books"].waitForExistence(timeout: 20))
        app.buttons["My books"].tap()
        XCTAssertTrue(app.navigationBars["My books"].waitForExistence(timeout: 5))
        write("9790201801858\n")
        let book = app.buttons.matching(NSPredicate(format: "label CONTAINS 'HN 185'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10))
        book.tap()
        XCTAssertTrue(title("Pieces").waitForExistence(timeout: 10))
        XCTAssertTrue(any("Nocturne").exists)
        shot("the book")
    }

    /// A book that no catalogue has: a picture of its contents page out of the photo library gives its pieces, a tap takes a wrong one away, and the others stay.
    func testWayContents() throws {
        start()
        step("picture")
        try XCTSkipUnless(app.buttons["Repertoire"].waitForExistence(timeout: 5), "this copy of the app has no list of pieces")
        app.buttons["Repertoire"].tap()
        XCTAssertTrue(app.buttons["My books"].waitForExistence(timeout: 20))
        app.buttons["My books"].tap()
        write("Nobody Evenings 7391")
        let own = app.buttons["Add “Nobody Evenings 7391”"]
        XCTAssertTrue(own.waitForExistence(timeout: 30))
        own.tap()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Nobody Evenings'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10))
        book.tap()
        XCTAssertTrue(app.buttons["Choose pictures of them"].waitForExistence(timeout: 20))
        photo("Choose pictures of them")
        shot("chosen")
        app.buttons["Add"].firstMatch.tap()
        see(beginning: "These pieces were read from the page.", 60)
        shot("read")
        let wrong = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take out' AND label CONTAINS 'Elise'")).firstMatch
        XCTAssertTrue(wrong.exists && any("Nocturne").exists)
        wrong.tap()
        XCTAssertTrue(wrong.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(any("Take out").waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        book.tap()
        XCTAssertTrue(any("Nocturne").waitForExistence(timeout: 10))
        XCTAssertFalse(any("Elise").exists)
    }

    /// A score as the app prints it, up to the dialogue of iPadOS.
    func testWayPrint() throws {
        app.launchArguments = ["-checkUp", "NO"]
        app.launch()
        XCTAssertTrue(training.waitForExistence(timeout: 20))
        app.buttons["Learn a piece"].tap()
        try XCTSkipUnless(app.buttons["My scores"].waitForExistence(timeout: 5), "this copy of the app has none")
        app.buttons["My scores"].tap()
        let name = app.staticTexts["Clair de Lune – Debussy"].firstMatch
        write("Clair de")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        for _ in 0..<3 { if app.navigationBars.buttons["Print"].waitForExistence(timeout: 5) { break }; name.tap() }
        app.navigationBars.buttons["Print"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1"].firstMatch.waitForExistence(timeout: 60))
        shot("the pages")
        dialogue(app.navigationBars["Print"].buttons["Print"].firstMatch)
    }

    /// The minutes of the last days stand on the first page and in the statistics; a day has its target.
    func testWayStatistics() {
        start()
        app.terminate()
        outside("all history")
        app.launchArguments += ["-targets", "<dict><key>technique</key><integer>10</integer></dict>"]
        app.launch()
        connected()
        open("Past 7 days")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == '7 days Scales and exercises: 38 min'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today Scales and exercises: ' AND label CONTAINS ' of 10 min'")).firstMatch.exists)
        app.buttons["Statistics"].tap()
        XCTAssertTrue(app.buttons["30 days"].waitForExistence(timeout: 5))
        app.buttons["30 days"].tap()
        XCTAssertTrue(app.buttons["30 days"].isSelected)
        shot("30 days")
    }
}
