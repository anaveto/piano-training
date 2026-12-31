import SwiftUI
import Testing
@testable import PianoTraining

/// The pages of the user's pieces: a piece is written, played, changed and deleted, its passages go into the training. All music is made up.
@MainActor @Suite(.serialized) struct PieceTests {
    /// Can be tapped and is not switched off.
    private func isOn(_ app: Visit, _ name: String) -> Bool { app.one(name, .button)?.traits.contains(.notEnabled) == false }

    private func open(_ app: Visit, _ bars: Int) async throws {
        try await app.tap("Learn a piece")
        let row = "Little tune, C · \(bars) bar\(bars == 1 ? "" : "s")"
        try await app.scroll(to: row)
        try await app.tap(row, [])
        try await app.wait(15, "its notes") { app.one("Line 1, ", begins: true) != nil && app.one("Bar 1") != nil }
        try await app.drawn.settle()
    }
    private func bar(_ app: Visit, _ number: Int) throws -> CGPoint { let own = try #require(app.one("Bar \(number)", .button)?.frame, "bar \(number)"); return CGPoint(x: own.midX, y: own.midY) }

    /// Written with the keys, a step back and on again, one note changed, with a title: then it is practised, and the pedal starts it.
    @Test func writtenByHand() async throws {
        Made.begin()
        Drawn.step("exact")
        let app = try await Visit()
        try await app.tap("Learn a piece")
        try await app.see("Write by hand")
        #expect(!isOn(app, "Start"), "nothing is there to practise")
        try await app.tap("Write by hand")
        try await app.see("Bar 1, press the next notes")
        #expect(!isOn(app, "Confirm"), "no note is written")
        Drawn.step("keys 60 62 64 65+69")
        try await app.see("Bar 2, press the next notes", within: 10)
        try await app.tap("Eighth")
        Drawn.step("keys 67 65 64 62 60 62 64 65")
        try await app.see("Bar 3, press the next notes", within: 15)
        try await app.tap("Undo"); try await app.see("Bar 2, press the next notes")
        try await app.tap("Redo"); try await app.see("Bar 3, press the next notes")
        // One note a step higher.
        try await app.tap("Keyboard")
        try await app.tap("Keys change the note")
        try await app.tap("Notes")
        let line = try #require(app.one("Line 1, ", begins: true)?.frame)
        try await app.touch(CGPoint(x: line.minX + 0.52 * line.width, y: line.minY + 0.25 * line.height))
        try await app.tap("Higher")
        try await app.tap("Title, key, metre")
        try await app.write("Little tune", in: "Title")
        try await app.tap("Done")
        try await app.tap("Confirm")
        try await app.see("Little tune", begins: true)
        try await app.see("Little tune, 0 of 16 known · not clean yet")
        let own = try #require(Pieces.shared.all.first), keys = own.sheet.bars.map { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }, written = [[60, 62, 64, 65, 69], [67, 65, 64, 62, 60, 62, 64, 65]]
        #expect(own.title == "Little tune" && keys.map(\.count) == [5, 8], "the empty bar at the end is not kept: \(keys)")
        #expect(zip(keys.joined(), written.joined()).filter { $0 != $1 }.map { $0 - $1 }.allSatisfy { (1...2).contains($0) } && keys != written, "\(keys)")
        Drawn.step("pedal")
        try await app.wait(20, "the pedal starts") { app.one("Pause", .button) != nil }
        try await app.close()
    }

    /// In free tempo to its report, listened to, and pushed: faster after a clean one, which the page remembers.
    @Test func playedByItself() async throws {
        Made.begin()
        Made.piece(2, hasLeft: false)
        Drawn.step("perfect")
        let app = try await Visit()
        try await open(app, 2)
        try await app.tap("Listen"); try await app.see("Stop"); try await app.tap("Stop"); try await app.see("Listen")
        try await app.tap("Free tempo")
        try await app.tap("Play")
        try await app.see("Free tempo · ", begins: true, within: 30)
        try await app.see("Again")
        try await app.back()
        try await app.tap("Once")
        try await app.tap("Get faster when perfect")
        #expect(app.one("Metronome")?.traits.contains(.selected) == true, "only with a beat there is a speed")
        try await app.tap("Play")
        try await app.wait(60, "faster after a clean one") { app.all.contains { $0.label!.contains("now 86") } }
        try await app.back()
        try await app.see("Fastest clean: 80", begins: true)
        try await app.close()
    }

    /// "Pause" keeps the music where it stands: from the first picture of the screen on no other line is at the top, whether it was at the first line, in the middle or near the end.
    @Test(arguments: [(1, 40), (4, 40), (3, 12)]) func aBreakKeepsThePlace(_ line: Int, _ bars: Int) async throws {
        Made.begin()
        Made.piece(bars)
        Drawn.step("silent"); defer { Drawn.step("loud") }
        let part = SightReader.Part(id: Pieces.shared.all[0].id, bars: 0..<bars, tempo: 300)
        let app = try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, Courses.shared[.passages], Settings(), waiting: false, part: part) })
        /// The line at the top of the page.
        func top() -> Int { app.all.filter { $0.label!.hasPrefix("Line ") && $0.frame.maxY > 120 }.min { $0.frame.minY < $1.frame.minY }.flatMap { Int($0.label!.dropFirst(5).prefix { $0.isNumber }) } ?? 0 }
        try await app.wait(60, "line \(line) at the top") { app.one("Pause") != nil && top() >= line }
        /// In each picture of the screen, once the lines can be scrolled: where they stand, how long they are and what is drawn.
        final class Watch: NSObject {
            let look: () -> (CGFloat, CGFloat)?, draw: () -> UIImage
            var seen: [(place: CGFloat, length: CGFloat)] = [], drawn: [UIImage] = []
            init(_ look: @escaping () -> (CGFloat, CGFloat)?, _ draw: @escaping () -> UIImage) { (self.look, self.draw) = (look, draw) }
            @objc func tick() { if let own = look() { seen.append(own); if drawn.count < 6 { drawn.append(draw()) } } }
        }
        let window = app.drawn.window
        let watch = Watch { app.drawn.views(UIScrollView.self).max { $0.bounds.height < $1.bounds.height }.map { ($0.contentOffset.y + $0.adjustedContentInset.top, $0.contentSize.height) } }
            _: { UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) } }
        let ticks = CADisplayLink(target: watch, selector: #selector(Watch.tick))
        ticks.add(to: .main, forMode: .common)
        try await app.tap("Pause")
        try await app.wait(5, "no break") { watch.seen.count > 30 }
        ticks.invalidate()
        let end = try #require(watch.seen.last).place, now = top()
        for (number, picture) in watch.drawn.enumerated() { Attachment.record([UInt8](picture.pngData()!), named: "break \(line) of \(bars) \(number).png") }
        print("BREAK line \(line), \(bars) bars: at last line \(now) at \(end); \(watch.seen.prefix(10).map { "\(Int($0.place))/\(Int($0.length))" })")
        #expect(now == line || now == line + 1, "line \(line) was at the top, now \(now)")
        let away = watch.seen.count { abs($0.place - end) > 1 }
        #expect(away == 0, "\(away) of \(watch.seen.count) pictures show another place: \(watch.seen.prefix(12)), at last \(end)")
        // What is drawn of the music, from the first picture on: the dark points of the upper half.
        let area = CGRect(x: 0, y: 120, width: window.bounds.width, height: 400), dark = watch.drawn.map { $0.count(in: area) { $0 + $1 + $2 < 300 } }, last = app.drawn.picture.count(in: area) { $0 + $1 + $2 < 300 }
        #expect(dark.allSatisfy { abs($0 - last) * 10 < last }, "other music is drawn at first: \(dark), at last \(last)")
        try await app.close()
    }

    /// Bars, and the theme in both hands, are practised in every key from now on; a passage that is switched off is not asked.
    @Test func inEveryKey() async throws {
        Made.begin()
        Made.piece(9)
        Drawn.step("exact")
        let app = try await Visit()
        try await open(app, 9)
        try await app.draw([bar(app, 2), bar(app, 5)], rests: 0.6)
        try await app.see("Bars 2 to 5")
        try await app.tap("Practise in every key")
        try await app.see("Practised in every key")
        try await app.tap("Theme in both hands")
        try await app.tap("One octave apart")
        try await app.wait(5, "what comes of it") { app.all.contains { $0.label!.contains("its theme in both hands") } }
        try await app.back()
        let plain = "Little tune, bars 2 to 5", both = plain + ", both hands one octave apart"
        let row = plain + ", 0 of 17 known · not clean yet"
        try await app.scroll(to: row)
        #expect(app.one(both, begins: true) != nil)
        try await app.turn(row)
        try await app.wait(5, "it is switched off") { Pieces.shared.all[0].excerpts.map(\.isOn) == [false, true] }
        try await app.tap("Start")
        try await app.tap("Begin")
        try await app.see(both, begins: true, within: 15)
        #expect(app.one(plain + " ·", begins: true) == nil)
        try await app.close()
    }

    /// Bars that were chosen and are gone after "Change notes": the page goes on with what is there.
    @Test func chosenBarsAreGone() async throws {
        Made.begin()
        Made.piece(3, hasLeft: false)
        Drawn.step("exact")
        let app = try await Visit()
        try await open(app, 3)
        try await app.touch(bar(app, 3))
        try await app.see("Bar 3")
        try await app.tap("Change notes")
        try await app.tap("Bars")
        for number in [3, 2] {
            try await app.touch(bar(app, number))
            if app.one("Bar \(number)", .button)?.traits.contains(.selected) != true { try await app.touch(bar(app, number)) }
            try await app.tap("Delete the bar")
        }
        try await app.tap("Confirm")
        try await app.see("Play")
        try await app.wait(10, "one bar is left") { app.one("Bar 1", .button) != nil && app.one("Bar 2", .button) == nil }
        #expect(Pieces.shared.all[0].sheet.bars.count == 1)
        try await app.tap("Free tempo")
        try await app.tap("Play")
        try await app.see("Free tempo · ", begins: true, within: 30)
        try await app.close()
    }

    /// The numbers of the bars: at each line but the first, at every bar, none.
    @Test func barNumbers() async throws {
        Made.begin()
        Made.piece(24)
        let app = try await Visit()
        try await open(app, 24)
        func numbers() -> [[Int]] { app.all.filter { $0.identifier == "bar numbers" }.sorted { $0.frame.minY < $1.frame.minY }.map { $0.label!.split { !$0.isNumber }.compactMap { Int($0) } } }
        func choose(_ kind: String) async throws {
            try await app.tap("Options")
            try await app.scroll(to: kind)
            try await app.tap(kind)
            try await app.tap("Done")
        }
        let lines = numbers()
        #expect(!lines.isEmpty && lines.allSatisfy { $0.count == 1 && $0[0] > 1 }, "\(lines)")
        try await choose("Every bar")
        let every = numbers()
        #expect(every.first?.first == 1 && every.joined().sorted() == Array(1...every.joined().count) && every.contains { $0.count > 1 }, "\(every)")
        try await choose("None")
        #expect(numbers().isEmpty)
        try await choose("Each line")
        #expect(numbers() == lines)
        try await app.close()
    }

    /// A row that is swiped away stays, and the one below it where it is, until the question beside it is answered; the question comes once.
    @Test func deletedOnceItIsAnswered() async throws {
        // A row that leaves and comes back does so in a movement.
        UIView.setAnimationsEnabled(true); defer { UIView.setAnimationsEnabled(false) }
        Made.begin()
        Made.piece(3, title: "The one that stays")
        Made.piece(2, title: "The one that goes")
        let app = try await Visit()
        try await app.tap("Learn a piece")
        let question = "Delete “The one that goes”?", goes = "The one that goes, C · 2 bars", stays = "The one that stays, C · 3 bars"
        try await app.see(goes)
        for isMeant in [false, true] {
            let row = try #require(app.one(goes)?.frame), below = try #require(app.one(stays)?.frame)
            try await app.draw([CGPoint(x: 600, y: row.midY), CGPoint(x: 420, y: row.midY)])
            let high = try #require(app.drawn.views(UICollectionView.self).first).contentSize.height
            let least = try await app.lowest {
                try await app.tap("Delete")
                try await app.see(question)
            }
            #expect(least == high && app.one(goes) != nil && app.one(stays)?.frame == below, "nothing moves before the answer: the list was \(high) high, and \(least)")
            let asked = try #require(app.one(question)?.frame)
            #expect(abs(asked.midY - row.midY) < 160, "\(asked) beside \(row)")
            if isMeant { try await app.tap("Delete") } else { try await app.touch(CGPoint(x: 410, y: 1140)) }
            try await app.gone(question)
            // Long enough for it to come again.
            try await Task.sleep(for: .seconds(1))
            #expect(app.one(question) == nil && (app.one(goes) == nil) == isMeant && app.one(stays) != nil)
        }
        #expect(Pieces.shared.all.map(\.title) == ["The one that stays"])
        try await app.close()
    }

    /// A ready score is found on its shelf and opens as a piece.
    @Test(.enabled(if: Bundle.main.url(forResource: "Studies", withExtension: "pieces") != nil)) func readyScore() async throws {
        Made.begin()
        let app = try await Visit()
        try await app.tap("Learn a piece")
        try await app.tap("Studies")
        let entry = try #require(Pieces.shared.shelves.first { $0.id == "Studies" }?.entries.last { $0.title.allSatisfy(\.isASCII) })
        try await app.search(entry.title)
        try await app.tap(entry.title)
        try await app.gone("Title or composer")
        try await app.wait(5, "it is a piece") { Pieces.shared.all.map(\.title) == [entry.title] }
        try await app.wait(5, "its row") { app.all.contains { $0.label!.contains(entry.title) } }
        try await app.close()
    }
}
