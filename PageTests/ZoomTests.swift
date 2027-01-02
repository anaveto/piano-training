import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

private extension CGPoint { var box: CGRect { CGRect(origin: self, size: .zero).insetBy(dx: -4, dy: -4) } }

/// Two fingers make a page of notes larger while it is changed: what lies between them stays there, each note is reached, and all other gestures stay as they are.
@MainActor @Suite(.serialized, .shown) struct ZoomTests {
    typealias Spot = Engraving.Spot
    /// Chords with notes beside each other, and two hands that nearly touch.
    nonisolated static let chords = Sheet("C5:4 C5+D5+E5+G5:4 A4+C5+E5+G5+B5:2 | C4+E4:2 D4:2", "C3:4 C3+E3+G3+C4:4 G2+B2+D3+F3+G3:2 | A3+C4:2 B3:2")
    nonisolated static let single = Sheet("G4:1", "C3:1")
    nonisolated static let long: Sheet = {
        var all = EditorTests.page
        for _ in 0..<11 { all.append(EditorTests.page) }
        return all
    }()
    /// The same with lines that are much higher than the others in between, as real scores have them.
    nonisolated static let uneven: Sheet = {
        var all = EditorTests.page
        for number in 1..<12 {
            if number % 3 != 0 { all.append(Sheet("C7:4 E7:4 G7:4 C8:4 | C8:1 | G7:1 | C7:1", "C2:4 G1:4 E1:4 C1:4 | C1:1 | E1:1 | C2:1")) }
            all.append(EditorTests.page)
        }
        return all
    }()
    init() {
        Pieces.shared = Pieces(emptyFolder())
        for name in ["editorBesideAcross", "editorBesideUpright"] { UserDefaults.standard.removeObject(forKey: name) }
    }

    /// The editor with a page, and where each head lies on the screen.
    @MainActor private struct Page {
        let app: Visit, plate: Plate

        init(_ sheet: Sheet, picture: UIImage? = nil, bars: Range<Int>? = nil, _ size: CGSize = Drawn.upright) async throws {
            let work = Work(id: "page", sheet: sheet, source: picture == nil ? .file : .picture), rows = picture.map { sheet.fitted.rows(in: $0.size) } ?? []
            plate = try Plate(sheet.fitted, most: rows.isEmpty ? 4 : 8, empty: true, stops: Set(rows.map(\.bars.lowerBound)))
            app = try await Visit(on: SheetEditor(player: Drawn.player, draft: Draft(work, picture: picture, bars: bars, isNew: false)) { _, _ in }, size)
            try await app.wait(5, "the notes") { line(bars?.lowerBound ?? 0) != nil }
            try await app.drawn.settle()
        }

        private func number(_ bar: Int) -> Int { plate.engraving.lines.firstIndex { $0.contains(bar) }! }
        /// The line of a bar.
        func line(_ bar: Int) -> CGRect? { app.one("Line \(number(bar) + 1), ", begins: true)?.frame }
        func space(_ bar: Int = 0) throws -> Double { try #require(line(bar)).width / SheetLine.heads }
        /// The middle of a head; `pitch` from the lowest.
        func head(_ spot: Spot, _ place: SourceLocation = #_sourceLocation) throws -> CGPoint {
            let frame = try #require(line(spot.bar), "the line of bar \(spot.bar + 1) is not there", sourceLocation: place)
            return try #require(heads(number(spot.bar), in: frame)[spot], sourceLocation: place)
        }
        /// All heads of a line that stands there.
        private func heads(_ number: Int, in frame: CGRect) -> [Spot: CGPoint] {
            let scale = frame.width / SheetLine.width
            return Dictionary(plate.engraving.piece.lines[number].heads.map { (plate.engraving.spots[$0.note], CGPoint(x: frame.minX + (Double($0.x) + 0.6 * Drawing.space + Drawing.margin) * scale, y: frame.minY + Double($0.y) * scale)) }) { a, _ in a }
        }
        /// All heads of the lines that are there. Their places are asked for once: each question goes through all that the page tells, and one for each of 500 heads took five minutes.
        func shown() -> [Spot: CGPoint] {
            let all = app.all
            return plate.engraving.lines.indices.reduce(into: [:]) { out, number in
                if let frame = all.first(where: { $0.label!.hasPrefix("Line \(number + 1), ") })?.frame { out.merge(heads(number, in: frame)) { a, _ in a } }
            }
        }
        var heads: [Spot] { plate.engraving.piece.lines.flatMap { $0.heads.map { plate.engraving.spots[$0.note] } } }
        var scroll: UIScrollView { app.drawn.views(UIScrollView.self).filter { $0.contentSize.height > 0 && $0.bounds.width > 200 }.max { $0.bounds.height < $1.bounds.height }! }
        /// The part of the screen on which notes are, below the buttons at the top.
        var room: CGRect { scroll.convert(scroll.bounds.inset(by: scroll.adjustedContentInset), to: app.drawn.window) }

        /// Two fingers around a point, from one distance to the other.
        func pinch(_ point: CGPoint, _ from: Double, _ to: Double, upright: Bool = true) async throws {
            try await app.hand.fingerPinch(at: point, fromDistance: from, toDistance: to, angle: upright ? .pi / 2 : 0, duration: 0.3)
            try await app.drawn.settle()
        }
        /// As large as it gets, each time around the note.
        func larger(_ spot: Spot) async throws {
            for _ in 0..<12 {
                guard try space(spot.bar) < Zoom.head - 0.1 else { return }
                let point = try head(spot), (wide, isUpright) = wide(point)
                try await pinch(point, 40, wide, upright: isUpright)
            }
        }
        /// As wide as the screen again.
        func smaller(_ point: CGPoint) async throws {
            for _ in 0..<12 where scroll.contentSize.width > scroll.bounds.width + 0.1 {
                let (wide, isUpright) = wide(point)
                try await pinch(point, wide, 40, upright: isUpright)
            }
        }
        /// How far from each other two fingers around a point can be with both on the notes, and whether one above the other.
        private func wide(_ point: CGPoint) -> (Double, Bool) {
            let high = 2 * min(point.y - room.minY, room.maxY - point.y) - 10, across = 2 * min(point.x - room.minX, room.maxX - point.x) - 10
            return (min(320, max(high, across)), high >= across)
        }
        func keep(_ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }
        var isUntouched: Bool { app.one("Undo", .button)?.traits.contains(.notEnabled) == true }
    }

    private func far(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    // MARK: Each note is reached

    /// A note alone, each one of dense chords, and those of two hands beside each other, on the whole screen and in a small window: the finger comes down a third of a
    /// space beside the middle, on the side of its nearest neighbour. The notes of one chord are tapped one after the other, without another pinch as long as they are in sight.
    @Test(arguments: [(single, Drawn.upright), (chords, Drawn.upright), (chords, CGSize(width: 375, height: 1000))]) func eachNoteIsReached(_ sheet: Sheet, _ size: CGSize) async throws {
        let page = try await Page(sheet, size), app = page.app, before = try #require(page.line(0))
        let chords = Dictionary(grouping: page.heads) { $0.place }.sorted { $0.key < $1.key }.map { $0.value.sorted { ($0.pitch ?? 0) < ($1.pitch ?? 0) } }
        #expect(chords.count == (page.heads.count > 2 ? 10 : 2))
        for chord in chords {
            try await page.larger(chord[chord.count / 2])
            for spot in chord {
                if try !page.room.insetBy(dx: 25, dy: 25).contains(page.head(spot)) {
                    try await page.smaller(page.head(chord[chord.count / 2]))
                    try await page.larger(spot)
                }
                let all = page.shown(), there = try #require(all[spot]), space = try page.space(spot.bar)
                #expect(space > 40, "\(spot): a head is \(space) high")
                let near = all.filter { $0.key != spot }.values.min { far($0, there) < far($1, there) }
                let aside = near.map { CGPoint(x: there.x + ($0.x - there.x) / far($0, there) * space / 3, y: there.y + ($0.y - there.y) / far($0, there) * space / 3) } ?? there
                try await app.touch(aside)
                #expect(app.state == name(spot, in: sheet), "\(spot), touched at \(aside), its middle at \(there)")
            }
            page.keep("each-\(Int(size.width))-\(page.heads.count)-\(chord[0].voice)-\(chord[0].event)")
            try await page.smaller(page.head(chord[chord.count / 2]))
            let after = try #require(page.line(0))
            #expect(abs(after.width - before.width) < 0.5 && page.scroll.contentOffset.x == 0, "\(before) became \(after), \(page.scroll.contentOffset)")
        }
        #expect(page.isUntouched)
        try await app.close()
    }

    private func name(_ spot: Spot, in sheet: Sheet) -> String { sheet.said(of: Pick([spot])) }

    /// In the middle of a long score, at any speed and while the fingers wander: the bar between them stays there.
    @Test(arguments: [0.05, 0.1, 0.3, 1.0]) func thePlaceStays(_ seconds: Double) async throws {
        let bar = try #require(Self.uneven.bars.indices.first { $0 > 90 && Self.uneven.bars[$0].voices[0].events.count > 2 })
        let page = try await Page(Self.uneven, bars: bar..<bar + 1), app = page.app, spot = Spot(bar: bar, voice: 0, event: 1, pitch: 0)
        let from = try page.head(spot)
        for (a, b, dx, dy) in [(60.0, 180.0, 0.0, 0.0), (60, 180, 40, -30), (180, 90, -40, 30), (60, 240, 0, 0), (240, 40, 0, 0), (240, 40, 0, 0), (240, 40, 0, 0)] {
            let start = try page.head(spot)
            let to = CGPoint(x: start.x + dx, y: start.y + dy), indices: [FingerIndex] = [.rightThumb, .rightIndex]
            try await app.hand.fingerDown(indices, at: [CGPoint(x: start.x, y: start.y - a / 2), CGPoint(x: start.x, y: start.y + a / 2)])
            try await app.hand.fingerMove(indices, to: [CGPoint(x: to.x, y: to.y - b / 2), CGPoint(x: to.x, y: to.y + b / 2)], duration: seconds)
            try await app.hand.fingerUp(indices)
            try await app.drawn.settle()
            let there = try page.head(spot), isWide = page.scroll.contentOffset.x > 1 && page.scroll.contentOffset.x < page.scroll.contentSize.width - page.scroll.bounds.width - 1
            // Of a very fast pinch a part is over before iPadOS takes it for one.
            let most = seconds < 0.1 ? 0.6 * hypot(dx, dy) + 12 : 12
            #expect(abs(there.y - to.y) < most && (!isWide || abs(there.x - to.x) < most), "\(a) to \(b): \(there), not \(to)")
        }
        #expect(try abs(page.head(spot).x - from.x) < 1 && page.scroll.contentOffset.x == 0)
        #expect(app.state == "Bar \(bar + 1)" && page.isUntouched)
        try await app.close()
    }

    /// After two fingers one finger draws the page on, over lines that come only then, and a note is changed: the page stays where the finger left it.
    @Test func itStaysWhereItIsDrawn() async throws {
        let page = try await Page(Self.long, bars: 60..<61), app = page.app
        try await page.pinch(page.head(Spot(bar: 60, voice: 0, event: 1, pitch: 0)), 60, 120)
        let middle = CGPoint(x: page.room.midX, y: page.room.midY), start = page.scroll.contentOffset.y
        for _ in 0..<3 { try await app.draw(CGPoint(x: middle.x, y: middle.y + 200), CGPoint(x: middle.x, y: middle.y - 200)) }
        let there = page.scroll.contentOffset
        #expect(there.y > start + 1000)
        try await Patience.wait(0.5)   // fixed wait: a page that goes on by itself would have gone
        #expect(page.scroll.contentOffset == there)
        let shown = page.shown(), own = try #require(page.heads.first { shown[$0].map { page.room.insetBy(dx: 60, dy: 100).contains($0) } == true })
        try await app.touch(page.head(own))
        #expect(app.state == name(own, in: Self.long))
        let old = try page.head(own)
        try await app.hand.keyPress(.arrowUp)
        try await app.drawn.settle()
        #expect(!page.isUntouched)
        try await app.tap("Undo")
        let now = try page.head(own)
        #expect(far(now, old) < 2, "\(old) went to \(now)")
        try await app.close()
    }

    /// The iPad is turned, or the window gets smaller, while the page is larger: what was in the middle of it is there again. With the picture beside the notes, too.
    @Test(arguments: [Drawn.across, CGSize(width: 375, height: 1000)], [false, true]) func theMiddleStays(_ size: CGSize, _ isScan: Bool) async throws { try await turned(size, isScan) }

    /// The same while the iPad is busy: each of the first steps takes longer than the app waits before it lets go of the page.
    @Test(arguments: [false, true]) func theMiddleStaysOnABusyIPad(_ isScan: Bool) async throws { try await turned(Drawn.across, isScan, busy: 0.35) }

    /// `busy`: so many seconds the app does not get on, four times.
    private func turned(_ size: CGSize, _ isScan: Bool, busy: Double = 0) async throws {
        let own = isScan ? EditorTests.page.read() : nil, sheet = own?.sheet ?? Self.long, bar = isScan ? 5 : 65, page = try await Page(sheet, picture: own?.picture, bars: bar..<bar + 1), app = page.app
        let spot = Spot(bar: bar, voice: 0, event: 1, pitch: 0)
        /// How far from the middle, in heads.
        func aside() throws -> CGPoint {
            let room = page.room, at = try page.head(spot), space = try page.space(spot.bar)
            return CGPoint(x: (at.x - room.midX) / space, y: (at.y - room.midY) / space)
        }
        try await page.pinch(page.head(spot), 60, 200)
        // Beside the picture the notes stand elsewhere than below it: the note itself is drawn to the middle, with one finger.
        let old = try page.space(spot.bar)
        for _ in 0..<3 {
            let way = try aside(), room = page.room
            guard hypot(way.x, way.y) * old > 40 else { break }
            let far = CGPoint(x: max(-300, min(300, way.x * old)) / 2, y: max(-300, min(300, way.y * old)) / 2)
            try await app.draw(CGPoint(x: room.midX + far.x, y: room.midY + far.y), CGPoint(x: room.midX - far.x, y: room.midY - far.y))
        }
        let start = try aside()
        #expect(hypot(start.x, start.y) * old < 60, "\(start)")
        for size in [size, Drawn.upright] {
            func stands() -> String { "\(page.scroll.bounds) of \(page.scroll.contentSize), over it \(page.scroll.adjustedContentInset.top), the line \(page.line(spot.bar).map { "\($0)" } ?? "is not there")" }
            // Each step of the way, for whoever looks for the cause when it ends elsewhere.
            var steps = [stands()]
            app.drawn.turn(to: size)
            for step in 0..<60 {
                if step < 4, busy > 0 { Thread.sleep(forTimeInterval: busy) }   // fixed wait: the app does something else
                let now = stands()
                if now != steps.last { steps.append(now) }
                try await Patience.wait(0.016)   // fixed wait: one picture of the screen
            }
            Attachment.record(Array(steps.joined(separator: "\n").utf8), named: "turn-\(isScan)-\(Int(size.width)).txt")
            try await app.drawn.settle()
            page.keep("turn-\(isScan)-\(Int(size.width))")
            let now = try aside(), space = try page.space(spot.bar)
            #expect(far(start, now) * space < 12, "\(size): \(now) heads from the middle, not \(start)")
            #expect(space <= Zoom.head + 0.5)
        }
        #expect(try abs(page.space(spot.bar) - old) < 0.1 && page.isUntouched)
        // A finger that rests on a note finds it where it is now.
        try await app.draw(page.head(spot), page.head(Spot(bar: bar, voice: 0, event: 2, pitch: 0)), rests: true)
        #expect(app.state == "2 notes, bar \(bar + 1), right hand", "\(app.state ?? "nothing")")
        try await app.close()
    }

    // MARK: Two fingers choose nothing and change nothing

    /// The first finger is on the chosen note and has moved it already, or has rested on another one, or on a bar, and chosen it: with the second one that is as if it had not been.
    @Test func aPinchChangesNothing() async throws {
        let page = try await Page(EditorTests.page), app = page.app, own = Spot(bar: 5, voice: 0, event: 1, pitch: 0), other = Spot(bar: 6, voice: 0, event: 1, pitch: 0)
        try await app.touch(page.head(own))
        let state = app.state
        #expect(state == name(own, in: EditorTests.page))
        let fingers: [FingerIndex] = [.rightThumb, .rightIndex]
        for (spot, rests, dx, dy) in [(own, 0.0, 0.0, -30.0), (own, 0, 60, 0), (other, 0.6, 0, 0), (other, 0.6, 60, 0), (other, 0, 0, 0)] {
            let at = try page.head(spot), moved = CGPoint(x: at.x + dx, y: at.y + dy)
            try await app.hand.fingerDown([fingers[0]], at: [at])
            try await app.rest(rests, at: at)
            if dx != 0 || dy != 0 { try await app.hand.fingerMove([fingers[0]], to: [moved], duration: 0.2) }
            try await app.hand.fingerDown([fingers[1]], at: [CGPoint(x: moved.x, y: moved.y + 100)])
            try await app.hand.fingerMove(fingers, to: [moved, CGPoint(x: moved.x, y: moved.y + 260)], duration: 0.3)
            // One finger goes first; the other one is no tap and no drag.
            try await app.hand.fingerUp([fingers[1]])
            try await app.hand.fingerMove([fingers[0]], to: [CGPoint(x: moved.x + 20, y: moved.y + 20)], duration: 0.1)
            try await app.hand.fingerUp([fingers[0]])
            try await app.drawn.settle()
            #expect(app.state == state && page.isUntouched, "\(spot), \(rests) s, \(dx) \(dy): \(app.state ?? "nothing")")
            #expect(try page.space() > 7)
            try await page.smaller(page.head(own))
        }
        try await app.close()
    }

    /// A sign that waits for its last note still waits, also when the first finger had come to rest: the page is made larger just to reach that note.
    @Test(arguments: [0.0, 0.6]) func aSignGoesOnWaiting(_ rests: Double) async throws {
        let page = try await Page(EditorTests.page), app = page.app, from = Spot(bar: 5, voice: 0, event: 0, pitch: 0), last = Spot(bar: 5, voice: 0, event: 2, pitch: 0)
        try await app.touch(page.head(from))
        try await app.tap("Slur")
        #expect(app.said == "Tap the note where it ends.")
        let at = try page.head(last), fingers: [FingerIndex] = [.rightThumb, .rightIndex]
        try await app.hand.fingerDown([fingers[0]], at: [at])
        try await app.rest(rests, at: at)
        try await app.hand.fingerDown([fingers[1]], at: [CGPoint(x: at.x, y: at.y + 60)])
        try await app.hand.fingerMove(fingers, to: [CGPoint(x: at.x, y: at.y - 40), CGPoint(x: at.x, y: at.y + 140)], duration: 0.3)
        try await app.hand.fingerUp(fingers)
        try await app.drawn.settle()
        #expect(app.said == "Tap the note where it ends." && page.isUntouched && app.here.isEmpty)
        try await app.touch(page.head(last))
        #expect(app.here == ["Slur C–E"], "\(app.here)")
        try await app.close()
    }

    /// Beside the notes the first finger had begun to choose bars: the chosen note is chosen again.
    @Test func theBarsAreGivenBack() async throws {
        let page = try await Page(EditorTests.page), app = page.app, own = Spot(bar: 5, voice: 0, event: 1, pitch: 0)
        try await app.touch(page.head(own))
        let state = app.state, bar = try app.middle("Bar 7"), fingers: [FingerIndex] = [.rightThumb, .rightIndex]
        try await app.hand.fingerDown([fingers[0]], at: [bar])
        try await app.rest(0.6, at: bar)
        #expect(app.state != state)
        try await app.hand.fingerDown([fingers[1]], at: [CGPoint(x: bar.x, y: bar.y + 60)])
        try await app.hand.fingerMove(fingers, to: [CGPoint(x: bar.x, y: bar.y - 40), CGPoint(x: bar.x, y: bar.y + 140)], duration: 0.3)
        try await app.hand.fingerUp(fingers)
        try await app.drawn.settle()
        #expect(app.state == state && page.isUntouched, "\(app.state ?? "nothing")")
        #expect(try page.space() > 7)
        try await app.close()
    }

    // MARK: One finger does what it did

    /// Larger, and at the largest size, one finger still scrolls, chooses, and moves a note, each by what is under it.
    @Test(arguments: [false, true]) func oneFingerAtALargerSize(_ isLargest: Bool) async throws {
        let page = try await Page(EditorTests.page), app = page.app, own = Spot(bar: 5, voice: 0, event: 1, pitch: 0)
        if isLargest { try await page.larger(own) } else { try await page.pinch(page.head(own), 60, 160) }
        #expect(try page.space() > (isLargest ? 43 : 12))
        // It scrolls, also aside.
        let start = page.scroll.contentOffset, from = try page.head(own)
        try await app.draw(CGPoint(x: from.x, y: from.y + 60), CGPoint(x: from.x - 120, y: from.y - 60))
        #expect(page.scroll.contentOffset.x > start.x + 60 && page.scroll.contentOffset.y > start.y + 60 && app.state == "Tap a note or a bar.")
        try await app.draw(CGPoint(x: from.x - 120, y: from.y - 60), CGPoint(x: from.x, y: from.y + 60))
        // It rests and is drawn.
        let last = Spot(bar: 5, voice: 0, event: 2, pitch: 0)
        try await app.draw(page.head(own), page.head(last), rests: true)
        #expect(app.state == "2 notes, bar 6, right hand")
        // Drawn sideways from the chosen note, without a rest.
        try await app.touch(page.head(own))
        try await app.draw(page.head(own), page.head(last))
        #expect(app.state == "2 notes, bar 6, right hand" && page.isUntouched)
        // Up by three steps, as many as the note has gone.
        try await app.touch(page.head(own))
        let at = try page.head(own), space = try page.space()
        try await app.draw(at, CGPoint(x: at.x, y: at.y - 1.5 * space))
        #expect(app.state == "G5, bar 6, right hand")
        try await app.tap("Undo")
        #expect(app.state == "D5, bar 6, right hand" && page.isUntouched)
        try await app.close()
    }

    /// Drawn to the edge, the finger goes on: the page comes along, and the notes that were beside the screen are chosen.
    @Test func theEdgeGoesOnAside() async throws {
        let page = try await Page(EditorTests.page), app = page.app, own = Spot(bar: 5, voice: 0, event: 0, pitch: 0)
        try await page.pinch(page.head(own), 60, 160)
        let from = try page.head(own), old = page.scroll.contentOffset.x
        try await app.draw([from, CGPoint(x: page.room.maxX - 8, y: from.y)], rests: 0.5, stays: 2)
        #expect(page.scroll.contentOffset.x > old + 100)
        #expect(app.state?.hasSuffix("notes, bars 6 to 8, right hand") == true || app.state?.hasSuffix("notes, bars 6 to 7, right hand") == true, "\(app.state ?? "nothing")")
        try await app.close()
    }

    /// The buttons and arrows lead to a note beside the screen: it comes into sight. A tap leaves the page where it is.
    @Test func theChosenNoteIsSeen() async throws {
        let page = try await Page(Self.long), app = page.app, own = Spot(bar: 5, voice: 0, event: 0, pitch: 0)
        try await page.larger(own)
        let old = page.scroll.contentOffset
        try await app.touch(page.head(own))
        #expect(page.scroll.contentOffset == old)
        for bar in 5..<9 {
            for event in 0..<Self.long.bars[bar].voices[0].events.count {
                let spot = Spot(bar: bar, voice: 0, event: event, pitch: 0)
                let there = try page.head(spot)
                #expect(app.state == name(spot, in: Self.long) && page.room.contains(there), "\(spot): \(app.state ?? "nothing")")
                try await app.hand.keyPress(.arrowRight)
                try await app.drawn.settle()
            }
        }
        // Far away, in a line that has not been made yet: the page goes there, too.
        for bar in [15, 25, 35] {
            try await app.tap("Next bar to look at")
            #expect(app.state?.hasPrefix("Bar \(bar): ") == true, "\(app.state ?? "nothing")")
            #expect(page.room.intersects(try page.head(Spot(bar: bar - 1, voice: 0, event: 0, pitch: 0)).box))
        }
        try await app.close()
    }

    // MARK: With the picture, and on paper

    /// The picture gets larger with its notes, above them and beside them, and a tap on it finds the note there.
    @Test(arguments: [false, true]) func thePictureGetsLarger(_ isBeside: Bool) async throws {
        UserDefaults.standard.set(isBeside, forKey: "editorBesideUpright")
        let own = EditorTests.page.read(), page = try await Page(own.sheet, picture: own.picture), app = page.app, old = try #require(app.one("Picture")).frame
        // The second note of bar 2 in it.
        let spot = try #require(own.sheet.bars[1].voices[0].events[1].spot), row = try #require(own.sheet.fitted.rows(in: own.picture.size).first?.frame)
        func there() throws -> CGPoint { let frame = try #require(app.one("Picture")).frame; return CGPoint(x: frame.minX + (spot.x - row.minX) / row.width * frame.width, y: frame.minY + (spot.y - row.minY) / row.height * frame.height) }
        let from = try there()
        try await page.pinch(from, 60, 170)
        #expect(try #require(app.one("Picture")).frame.width > 1.8 * old.width)
        try await app.touch(there())
        #expect(app.state == "C5, bar 2, right hand", "\(app.state ?? "nothing")")
        try await app.close()
        UserDefaults.standard.removeObject(forKey: "editorBesideUpright")
    }

    /// The other page on which a note is tapped to change it: the fingers of a print.
    @Test func aFingerOnPaper() async throws {
        let sheet = Self.chords, work = Work(id: "print", sheet: sheet, source: .hand)
        Pieces.shared.save(work)
        let app = try await Visit(on: PrintSheet(work))
        try await app.see("Page 1", within: 30)
        try await app.turn("Write fingerings")
        try await app.see("Tap a note.")
        let scroll = try #require(app.drawn.views(UIScrollView.self).max { $0.bounds.height < $1.bounds.height })
        var wish: [String: String] = [:]
        for number in stride(from: 0, to: 16, by: 5) {
            // Where the notes lie on the paper is asked of the same page, made here: with each finger they move.
            let paper = try PrintedScore(sheet.written(over: nil), title: sheet.title, composer: "", paper: .a4, size: PrintedScore.size, fingers: wish, numbers: Store.shared.settings.playing.numbers), page = paper.paper.page
            var places: [String: CGPoint] = [:]
            for y in stride(from: 20.0, to: page.height / 3, by: 0.4) { for x in stride(from: 15.0, to: page.width - 15, by: 0.8) { if let own = paper.note(at: CGPoint(x: x, y: y), on: 0) { places[own.place] = CGPoint(x: own.box.midX, y: own.box.midY) } } }
            #expect(places.count > 15)
            let own = places.sorted { $0.key < $1.key }[number]
            func there() throws -> CGPoint { let frame = try #require(app.one("Page 1")).frame, scale = frame.width / page.width; return CGPoint(x: frame.minX + scale * own.value.x, y: frame.minY + scale * own.value.y) }
            for _ in 0..<2 { try await app.hand.fingerPinch(at: there(), fromDistance: 40, toDistance: 200, angle: .pi / 2, duration: 0.3); try await app.drawn.settle() }
            #expect(scroll.contentSize.width > 3 * scroll.bounds.width)
            Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "paper-\(number).png")
            try await app.touch(there())
            try await app.see("Finger")
            wish[own.key] = "\(number / 5 + 1)"
            try await app.tap("\(number / 5 + 1)")
            for _ in 0..<3 { try await app.hand.fingerPinch(at: there(), fromDistance: 200, toDistance: 40, angle: .pi / 2, duration: 0.3); try await app.drawn.settle() }
            let kept = try JSONDecoder().decode([String: String].self, from: #require(Pieces.shared.kept("print", "fingers")))
            #expect(kept == wish, "\(kept), not \(wish)")
        }
        try await app.close()
    }
}
