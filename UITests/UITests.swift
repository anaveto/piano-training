import os
import XCTest

/// Run with tools/test.sh, which plays the part of the keyboard. The steps print "STEP name" for it.
final class UITests: XCTestCase {
    /// The same exercises come in each run, and Swift goes through its sets in the same order.
    let app = {
        let app = XCUIApplication()
        app.launchEnvironment = ["DRAW": "1", "SWIFT_DETERMINISTIC_HASHING": "1"]
        return app
    }()
    var training: XCUIElement { app.buttons["Notes and chords by ear"] }

    override func setUp() {
        XCUIDevice.shared.orientation = .portrait
        continueAfterFailure = false
    }

    /// The next test finds the iPad upright, also after one that failed while it was turned: page cases do not turn it.
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// It has begun. The count itself is over while a search through a full page still runs, and that search holds up the app.
    var begun: Bool { app.buttons["Pause"].waitForExistence(timeout: 60) }
    /// Which pedal starts and pauses: before the start and in every pause.
    var sign: String { "Press the play button in the top right (or the middle pedal) to start. Press it again to pause." }

    /// The test piano reads it in the app's log, among what the app says; tools/test.sh does what is not for the piano when it is printed.
    func step(_ name: String) {
        if name == "picture" { pictured = Date.now }
        steps.notice("STEP \(name, privacy: .public)")
        print("STEP \(name)"); fflush(stdout)
    }
    private let steps = Logger(subsystem: "PianoTraining", category: "app")
    /// When this test put its picture into the photo library, where those of the tests before stand, too.
    var pictured = Date.now

    /// A step that writes what the app has saved while it is closed: goes on when tools/test.sh has done it.
    func outside(_ name: String, line: UInt = #line) {
        guard let file = ProcessInfo.processInfo.environment["STEPS"] else { return XCTFail("tools/test.sh does this step", line: line) }
        func done() -> Int { ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.hasPrefix("STEP \(name)") }.count }
        let before = done()
        step(name)
        XCTAssertTrue(Turns.wait(60) { done() > before }, "\(name) was not done", line: line)
    }

    /// How many lines of the test piano's log have been read.
    private(set) var read = 0
    /// Waits until the app says this in its log, as the test piano has it, after what was waited for before. A look at the page holds up the app, on a full Mac for seconds, and keys that come meanwhile are
    /// judged late (5 of 10 runs, 1 January 2027): while time is judged, nothing looks.
    func said(_ text: String, _ most: Double = 60, line: UInt = #line) {
        guard let file = ProcessInfo.processInfo.environment["PIANO"] else { return XCTFail("tools/test.sh keeps this log", line: line) }
        let isSaid = Turns.wait(most) {
            let all = ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").components(separatedBy: "\n")
            guard let found = all.indices.dropFirst(read).first(where: { all[$0].contains("  " + text) }) else { return false }
            read = found + 1
            return true
        }
        if !isSaid { XCTFail("not said within \(most) s: \(text)", line: line) }
    }

    /// The keyboard is new after a fresh install: the first page offers it.
    func pair(line: UInt = #line) {
        let button = app.buttons["Pair"]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "no new keyboard is offered", line: line)
        // The first page still comes to its place on a full Mac, and a tap on the way there is lost (36.3, 31 December 2026: "hit point {-1, -1}").
        XCTAssertTrue(button.waitForPlace(timeout: 15), "the new keyboard cannot be tapped", line: line)
        button.tap()
        connected(line: line)
    }
    func connected(line: UInt = #line) { XCTAssertTrue(app.buttons["Piano-A, Connected"].waitForExistence(timeout: 15), "no keyboard is connected", line: line) }

    func see(_ text: String, _ seconds: Double = 15, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: seconds), "not seen: \(text)", line: line)
    }

    /// The same of a text that goes on.
    func see(beginning text: String, _ seconds: Double = 15, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch.waitForExistence(timeout: seconds), "not seen: \(text)", line: line)
    }

    /// Waits until the page stands still after a tap, a swipe or a turn, so many seconds at the longest. What waits for the piano, for music or for a sound takes `sleep`.
    func settled(_ most: Double) {
        func picture() -> Data { Turns.pass(0.15); return XCUIScreen.main.screenshot().pngRepresentation }
        // What a tap opens begins to move a moment later: two equal pictures are not enough.
        let end = Turns.now + most
        var last = picture(), since = Turns.now
        while Turns.now < end {
            let now = picture()
            if now != last { (last, since) = (now, Turns.now) } else if Turns.now - since > 0.6 { return }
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
    func scroll(to element: XCUIElement, above: Bool = false, line: UInt = #line) {
        for _ in 0..<8 { if element.waitForExistence(timeout: 1) && element.isHittable { break }; if above { app.swipeDown(velocity: 500) } else { app.swipeUp(velocity: 500) } }
        XCTAssertTrue(element.exists, "not reached: \(element)", line: line)
    }

    /// Into a training; one that asks begins there and then, the others have a page with settings first.
    func enter(_ button: XCUIElement) {
        button.tap()
        _ = Turns.wait(5) { app.buttons["Begin"].exists || app.buttons["Start"].exists }
        if app.buttons["Begin"].exists { app.buttons["Begin"].tap() }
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
        Turns.pass(1)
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
        for _ in 0..<4 { if field.value(forKey: "hasKeyboardFocus") as? Bool == true { break }; field.tap(); Turns.pass(1) }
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
            Turns.pass(0.6)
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
        Turns.pass(1)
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
        while turns < most, goes() { turns += 1; Turns.pass(0.3) }
    }

    func accuracy(within most: Double = 5) -> Int {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Accuracy '")).firstMatch
        let label = text.waitForExistence(timeout: most) ? text.label : ""
        print("ACCURACY \(label)")
        return Int(label.filter(\.isNumber)) ?? -1
    }

    /// Opens a card of the home screen; one that was opened stays so.
    func open(_ card: String) {
        let head = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", card + ": ")).firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: 10), card)
        if head.value as? String == "expanded" { return }
        for _ in 0..<4 { if head.isHittable { break }; app.swipeUp(velocity: 500) }
        head.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND value == 'expanded'", card + ": ")).firstMatch.waitForExistence(timeout: 5), "\(card) does not open")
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
        for _ in 0..<60 { if isOwn() { break }; Turns.pass(1) }
        print("PICTURE \(photo.label)")
        XCTAssertTrue(isOwn(), "\(photo.label) is not the picture of this test", line: line)
        Turns.pass(2)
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
        Turns.pass(1)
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
        Turns.pass(2)
        shot("\(name), to correct")
        XCTAssertTrue(self.bar(count).exists, "\(count) bars", line: line)
        XCTAssertFalse(self.bar(count + 1).exists, "only \(count) bars", line: line)
        return 2
    }

    /// iPadOS's print dialogue opens, and a tap beside it closes it. "Print" in it is never tapped: the simulator reaches the printers of the house.
    func dialogue(_ button: XCUIElement) {
        button.tap()
        let isOpen = app.staticTexts["Copies"].firstMatch.waitForExistence(timeout: 30)
        Turns.pass(4)
        shot("print dialogue")
        print("DIALOGUE \(isOpen)")
        XCTAssertTrue(isOpen, "iPadOS's print dialogue")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.97)).tap()
        settled(2)
    }

}

/// Waits by the time that the app, the test and the iPad's own programs between them had (`Patience`): on a full Mac a limit by the clock fails what the app does right.
enum Turns {
    nonisolated(unsafe) private static var clock = { var own = Patience(); own.names.formUnion(["PianoTraining", "testmanagerd", "SpringBoard"]); return own }()
    static var now: Double { clock.look() }

    /// So much of this time goes by.
    static func pass(_ seconds: Double) {
        var left = seconds
        while left > 0 { let before = now; RunLoop.current.run(until: .now + left); left -= max(0.01, min(now - before, left + Patience.turn)) }
    }
    /// Until it is so, at most for so many seconds of this time; a look does not count. Back: whether it is so.
    static func wait(_ most: Double, until isSo: () -> Bool) -> Bool {
        var left = most
        while !isSo() {
            if left <= 0 { return false }
            pass(min(0.2, left)); left -= 0.2
        }
        return true
    }
}

/// In place of XCTest's own, which look for the first time after a second and then write a description of the page before each further look.
/// Only the time between two looks counts, as in `Visit.wait`: a look lasts as long as the app stands still, and on a full Mac that was 4.8 of 10 s (31 December 2026).
extension XCUIElement {
    @nonobjc func waitForExistence(timeout: TimeInterval) -> Bool { comes(timeout) { exists } }
    @nonobjc func waitForNonExistence(timeout: TimeInterval) -> Bool { comes(timeout) { !exists } }
    /// It can be tapped.
    func waitForPlace(timeout: TimeInterval) -> Bool { comes(timeout) { isHittable } }

    private func comes(_ timeout: TimeInterval, _ isSo: () -> Bool) -> Bool {
        Turns.wait(timeout, until: isSo)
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
