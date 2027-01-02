import SwiftUI
import Testing
@testable import PianoTraining

/// The pages of the user's pieces: a piece is written, played, changed and deleted, its passages go into the training. All music is made up.
@MainActor @Suite(.serialized, .shown) struct PieceTests {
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
        #expect(!isOn(app, "Done"), "no note is written")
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
        try await app.tap("Done")
        try await app.see("Little tune", begins: true)
        try await app.see("Little tune, 0 of 16 known · not clean yet")
        let own = try #require(Pieces.shared.all.first), keys = own.sheet.bars.map { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }, written = [[60, 62, 64, 65, 69], [67, 65, 64, 62, 60, 62, 64, 65]]
        #expect(own.title == "Little tune" && keys.map(\.count) == [5, 8], "the empty bar at the end is not kept: \(keys)")
        #expect(zip(keys.joined(), written.joined()).filter { $0 != $1 }.map { $0 - $1 }.allSatisfy { (1...2).contains($0) } && keys != written, "\(keys)")
        // The pedal opens the music, which stands there paused, and starts it.
        Drawn.step("pedal")
        try await app.see("Begin", within: 20)
        Drawn.step("pedal")
        try await app.wait(20, "the pedal starts") { app.one("Pause", .button) != nil }
        try await app.close()
    }

    /// What two hands play against each other in the chosen bars opens as an exercise of its own.
    @Test func threeAgainstTwo() async throws {
        Made.begin()
        var sheet = Made.sheet(2)
        func row(_ count: Int, _ length: Sheet.Length, _ step: Int) -> [Sheet.Event] { (0..<count).map { number in var own = Sheet.Event(length: length); own.pitches = [.init(step: step + number % 3, alter: 0)]; return own } }
        sheet.bars[0].voices = [.init(staff: 0, events: row(8, .init(type: 8), 28)), .init(staff: 1, events: row(12, .init(type: 8, actual: 3, normal: 2), 16))]
        Pieces.shared.save(Work(id: Pieces.newID(), sheet: sheet, source: .hand))
        let app = try await Visit()
        try await open(app, 2)
        try await app.touch(bar(app, 1))
        try await app.tap("3 against 2")
        try await app.wait(20, "the rhythm does not open: \(app.bar ?? "no title")") { app.bar == "Rhythm" && app.one("Line 1, ", begins: true) != nil }
        #expect(app.says("2 against 3") || app.says("3 against 2"))
        try await app.close()
    }

    /// In free tempo to its report, listened to, and pushed: faster after a clean one, which the page remembers.
    @Test func playedByItself() async throws {
        Made.begin()
        Made.piece(2, hasLeft: false)
        for step in ["perfect", "exact"] { Drawn.step(step) }
        let app = try await Visit()
        try await open(app, 2)
        try await app.tap("Listen"); try await app.see("Stop"); try await app.tap("Stop"); try await app.see("Listen")
        try await app.tap("Free tempo")
        try await app.tap("Play")
        try await app.tap("Begin")
        try await app.see("Free tempo · ", begins: true, within: 30)
        try await app.see("Again")
        try await app.back()
        try await app.tap("Once")
        try await app.tap("Get faster when perfect")
        #expect(app.one("Metronome")?.traits.contains(.selected) == true, "only with a beat there is a speed")
        try await app.tap("Play")
        try await app.tap("Begin")
        try await app.wait(60, "faster after a clean one") { app.all.contains { $0.label!.contains("now 100") } }
        try await app.back()
        try await app.see("Fastest clean: 80", begins: true)
        try await app.close()
    }

    /// Step by step: the whole in free tempo is played to its end, and the next step is the first section, with both hands. Another step can be taken before it.
    @Test func learnedInCycles() async throws {
        Made.begin()
        let own = Made.piece(6)
        Drawn.step("perfect")
        let app = try await Visit()
        try await open(app, 6)
        try await app.tap("Step by step")
        try await app.see("Cycle 1")
        func isNext(_ name: String) -> Bool { app.one(name, begins: true)?.traits.contains(.selected) == true }
        #expect(isNext("The whole piece in free tempo") && !isNext("Bars 1 to 4") && app.one("Bars 5 to 6", begins: true) != nil, "\(app.all.compactMap(\.label))")
        try await app.tap("The whole piece in free tempo", begins: true)
        try await app.tap("Begin")
        try await app.see("Free tempo · ", begins: true, within: 60)
        try await app.back()
        try await app.wait(5, "the first section is next") { isNext("Bars 1 to 4") }
        #expect(!isNext("The whole piece in free tempo") && app.all.contains { $0.label!.contains("100% of the notes right") }, "\(app.all.compactMap(\.label))")
        let turn = try #require(PieceTurns.shared.turns[own.id])
        #expect(turn.left == [.section(0..<4), .section(4..<6)] && turn.isOwn && turn.isBegun, "\(turn)")
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "cycle.png")
        try await app.tap("Bars 5 to 6", begins: true)
        try await app.tap("Begin")
        try await app.wait(20, "it plays") { app.one("Pause", .button) != nil }
    }

    /// "Pause" keeps the music where it stands, at the first line, in the middle, past the first page and at the last line: from the first picture of the screen on, with lines of one height and of several.
    /// And with small music, where the second line stands so high that the bar of the page would cover it.
    @Test(arguments: [(1, 40, false, 100), (4, 40, true, 100), (3, 12, false, 100), (10, 80, false, 100), (10, 40, true, 100), (2, 24, false, 40)]) func aBreakKeepsThePlace(_ line: Int, _ bars: Int, _ isHigh: Bool, _ size: Int) async throws {
        Made.begin()
        var settings = Settings()
        settings.lineSize = size
        var sheet = Made.sheet(bars)
        // Every third line has its notes far above the staff.
        if isHigh { for bar in sheet.bars.indices where bar / 4 % 3 == 1 { for event in 0..<4 { sheet.bars[bar].voices[0].events[event].pitches[0].step += 12 } } }
        Pieces.shared.save(Work(id: Pieces.newID(), sheet: sheet, source: .hand))
        Drawn.step("silent"); defer { Drawn.step("loud") }
        let part = SightReader.Part(id: Pieces.shared.all[0].id, bars: 0..<bars, tempo: 300)
        let app = try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, Courses.shared[.passages], settings, waiting: false, part: part) })
        let window = app.drawn.window, page = CGRect(x: 0, y: 80, width: window.bounds.width, height: 600)
        /// The line at the top of the page, and where it begins.
        func top() -> (line: Int, at: CGFloat) {
            app.all.filter { $0.label!.hasPrefix("Line ") && $0.frame.minY > page.minY }.min { $0.frame.minY < $1.frame.minY }.map { (Int($0.label!.dropFirst(5).prefix { $0.isNumber }) ?? 0, $0.frame.minY) } ?? (0, 0)
        }
        try await app.wait(60, "line \(line) at the top") { app.one("Pause") != nil && top().line >= line && top().at < 206 }
        // The music waits from here on, and the lines come to rest where it stands. On a full Mac the page is behind the music: read before it waited, the line was often the one before.
        Clock.now = Clock.now; defer { Clock.release() }
        func rest() async throws -> (line: Int, at: CGFloat) {
            var stands = top(), since = Patience.now, looks = 0
            try await app.wait(3, "the lines rest") {
                let now = top(); if now != stands { (stands, since, looks) = (now, Patience.now, 0) }
                looks += 1
                return looks > 8 && Patience.now > since + 0.4
            }
            return stands
        }
        // Half a second into a line: before that the last notes of the line before can still be played, and the break goes back to them.
        var played = try await rest(), before = 0
        repeat {
            var steps = 0
            try await app.wait(5, "half a second of the music") { Clock.now += 0.1; steps += 1; return steps == 5 }
            before = played.line
            played = try await rest()
        } while played.line != before
        /// Each picture of the screen, once the lines can be scrolled.
        final class Watch: NSObject {
            let draw: () -> UIImage?
            var drawn: [UIImage] = []
            init(_ draw: @escaping () -> UIImage?) { self.draw = draw }
            @objc func tick() { if drawn.count < 12, let own = draw() { drawn.append(own) } }
        }
        // While it plays a finger scrolls, too: by another one, which draws nothing and goes with the break.
        let finger = app.drawn.views(UIScrollView.self).first
        func lines() -> UIScrollView? { app.drawn.views(UIScrollView.self).first { $0 !== finger } }
        let watch = Watch { lines() == nil ? nil : UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) } }
        let ticks = CADisplayLink(target: watch, selector: #selector(Watch.tick))
        ticks.add(to: .main, forMode: .common)
        // What the screen may show, whether a picture falls on it or not: where the lines stand each time the app has drawn them, from the moment they are seen.
        var stood: [(line: Int, at: CGFloat)] = []
        let turns = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated {
                guard stood.count < 30, let lines = lines(), sequence(first: lines.layer, next: \.superlayer).allSatisfy({ $0.opacity > 0.01 && !$0.isHidden }) else { return }
                stood.append(top())
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), turns, .commonModes)
        Places.listen(); defer { Places.seen = nil }
        // What is drawn: the dark points of each strip of the page, the first one that of the bar with the tempo.
        func strips(_ picture: UIImage) -> [Int] { stride(from: page.minY, to: page.maxY, by: 50).map { picture.count(in: CGRect(x: 0, y: $0, width: page.width, height: 50)) { $0 + $1 + $2 < 300 } } }
        let shown = strips(app.drawn.picture)
        try await app.tap("Pause")
        try await app.wait(5, "no break") { watch.drawn.count == 12 && !stood.isEmpty }
        ticks.invalidate()
        CFRunLoopObserverInvalidate(turns)
        let now = top()
        for (number, picture) in watch.drawn.prefix(4).enumerated() { Attachment.record([UInt8](picture.pngData()!), named: "break \(line) of \(bars) \(number).png") }
        #expect(now.line == played.line && abs(now.at - played.at) < 1, "line \(played.line) stood at \(played.at), in the break line \(now.line) at \(now.at)")
        #expect(stood.allSatisfy { $0.line == played.line && abs($0.at - played.at) < 1 }, "other lines were seen first: \(stood)")
        // A picture of the screen may fall between any two of them, which on a full Mac it did in two of 17 breaks.
        let place = try #require(lines()).contentOffset.y, places = Places.seen ?? []
        #expect(places.isEmpty == (line == 1) && places.allSatisfy { $0 == place }, "seen at \(places) before \(place)")
        let last = strips(app.drawn.picture), all = watch.drawn.map(strips)
        print("BREAK line \(line) of \(bars): line \(played.line) at \(played.at), then line \(now.line) at \(now.at), seen \(stood.map { "\($0.line) at \(Int($0.at))" }); \(all.map { zip($0, last).map { abs($0 - $1) }.max()! }) of \(last.max()!)")
        func isLike(_ one: [Int], _ other: [Int]) -> Bool { zip(one, other).allSatisfy { abs($0 - $1) * 20 <= last.max()! } }
        // On a full Mac the first pictures are still those of the page before the break, without "As written".
        #expect(all.drop { isLike($0, shown) }.allSatisfy { isLike($0, last) }, "other music is drawn at first: \(all.prefix(4)), before \(shown), at last \(last)")
        #expect(isLike([shown[0]], [last[0]]), "the music is seen through the bar: \(last[0]) dark points, before \(shown[0])")
        // They can be drawn down to the first one.
        try await app.drag(CGPoint(x: 410, y: 300), CGPoint(x: 410, y: 700), 0.3)
        if line > 1 { try await app.wait(5, "the lines do not move") { top().line < line || top().at > played.at + 100 } }
        try await app.close()
    }

    /// Bars, and their upper line in both hands, are practised in every key from now on; a passage that is switched off is not asked.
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
        try await app.tap("Upper line in both hands")
        try await app.tap("One octave apart")
        try await app.wait(5, "what comes of it") { app.all.contains { $0.label!.contains("its upper line in both hands") } }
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
        try await app.tap("Done")
        try await app.see("Play")
        try await app.wait(10, "one bar is left") { app.one("Bar 1", .button) != nil && app.one("Bar 2", .button) == nil }
        #expect(Pieces.shared.all[0].sheet.bars.count == 1)
        try await app.tap("Free tempo")
        try await app.tap("Play")
        try await app.tap("Begin")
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

    /// Swing or even, as the score has it, is turned round by a tap: the word stands over the music, and the piece keeps it.
    @Test func swing() async throws {
        Made.begin()
        Made.piece(2, hasLeft: false)
        let app = try await Visit()
        try await open(app, 2)
        func isSwung() -> Bool { app.one("Swing", .button)?.traits.contains(.selected) == true }
        func isWritten() -> Bool { app.all.contains { $0.label! == "Swing" && !$0.traits.contains(.button) } }
        #expect(app.one("Swing", .button) != nil && !isSwung() && !isWritten())
        try await app.tap("Swing")
        try await app.wait(10, "the word over the music") { isSwung() && isWritten() }
        try await app.back()
        try await app.tap("Little tune, C · 2 bars", [])
        try await app.wait(15, "the piece keeps it") { isSwung() && isWritten() }
        try await app.tap("Swing")
        try await app.wait(10, "even again") { !isSwung() && !isWritten() }
        try await app.close()
    }

    /// Of a piece with a repeat, all that says how it is played has its room on the page.
    @Test func optionsOfARepeat() async throws {
        Made.begin()
        var own = Made.piece(4)
        (own.sheet.bars[0].opens, own.sheet.bars[1].closes) = (true, 2)
        Pieces.shared.save(own)
        let app = try await Visit()
        try await open(app, 4)
        let page = app.drawn.window.bounds.insetBy(dx: 8, dy: 0)
        for name in ["Repeats as printed", "Both", "Right", "Left", "Swing"] { #expect(app.one(name).map { page.contains($0.frame) } == true, "\(name): \(String(describing: app.one(name)?.frame))") }
        #expect(app.drawn.faults.isEmpty)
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
            try await Patience.wait(1)   // fixed wait: long enough for the question to come again, which it may not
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

/// Each place that the app gives a scroll view that can be seen, from the moment when it lets it be seen.
@MainActor private enum Places {
    static var seen: [CGFloat]?
    /// The lines that came up: the number wheel of the tempo and the page under the finger scroll, too.
    private static weak var lines: UIScrollView?
    static func listen() { _ = hook; (seen, lines) = ([], nil) }

    private static func scroll(in layer: CALayer) -> UIScrollView? { layer.delegate as? UIScrollView ?? layer.sublayers?.lazy.compactMap { scroll(in: $0) }.first }
    private static let hook: Void = {
        let opacity = #selector(setter: CALayer.opacity), fades = class_getInstanceMethod(CALayer.self, opacity)!
        let fade = unsafeBitCast(method_getImplementation(fades), to: (@convention(c) (CALayer, Selector, Float) -> Void).self)
        method_setImplementation(fades, imp_implementationWithBlock({ layer, value in
            if Thread.isMainThread { MainActor.assumeIsolated { if seen != nil, layer.opacity < 0.01, value > 0.01, let own = scroll(in: layer), lines == nil || lines === own { lines = own; seen?.append(own.contentOffset.y) } } }
            fade(layer, opacity, value)
        } as @convention(block) (CALayer, Float) -> Void))
        let bounds = #selector(setter: UIView.bounds), moves = class_getInstanceMethod(UIScrollView.self, bounds)!
        let move = unsafeBitCast(method_getImplementation(moves), to: (@convention(c) (UIScrollView, Selector, CGRect) -> Void).self)
        method_setImplementation(moves, imp_implementationWithBlock({ view, rect in
            MainActor.assumeIsolated { if seen != nil, view === lines { seen?.append(rect.minY) } }
            move(view, bounds, rect)
        } as @convention(block) (UIScrollView, CGRect) -> Void))
    }()
}
