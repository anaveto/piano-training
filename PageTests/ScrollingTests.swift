import SwiftUI
import Testing
@testable import PianoTraining

/// "It should always be possible to scroll": a finger draws the music while it goes on, back to what was played and ahead to what comes, and the music takes the page back with its next line.
@MainActor @Suite(.serialized) struct ScrollingTests {
    init() { Drawn.step("silent") }

    /// Lines of three heights with the music at one of them, as all pages of music have them; `taps`: what reached the page under the finger; `tops`: where the layout has put each line. Of a line that is half over the upper edge the snapshot told 0 where it was drawn at 26.
    @Observable final class Music {
        var now = 5
        var count = 40
        var taps = 0
        @ObservationIgnored var tops: [Int: CGFloat] = [:]
    }
    private struct Page: View {
        static let heights = [90.0, 140, 110]
        let music: Music, size: CGSize

        var body: some View {
            Lines(top: music.now, end: min(music.count, music.now + 9), now: music.now, count: music.count, seconds: 0.2, high: { Self.heights[$0 % 3] }) { line in
                Text("Line \(line)").frame(maxWidth: .infinity).frame(height: Self.heights[line % 3], alignment: .top).background(line % 2 == 0 ? Color.card : Color.paper)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { music.tops[line] = $0 }
                    .onDisappear { music.tops[line] = nil }
            }
            .frame(width: size.width, height: size.height).clipped().contentShape(.rect)
            .onTapGesture { music.taps += 1 }
        }
    }
    /// Upright, across, and the low page over the settings of a training.
    nonisolated static let sizes = [CGSize(width: 780, height: 900), CGSize(width: 800, height: 520), CGSize(width: 700, height: 260)]

    private func open(_ music: Music, _ size: CGSize) async throws -> (app: Visit, top: CGFloat) {
        let app = try await Visit(on: Page(music: music, size: size))
        return (app, try #require(app.one("Line \(music.now)")).frame.minY)
    }
    /// Draws the page by so many points and lets it stand there. Back: how far it went.
    private func draw(_ app: Visit, _ points: CGFloat, _ size: CGSize) async throws {
        let middle = app.drawn.window.bounds.midY, half = min(abs(points), size.height - 40) / 2 * (points < 0 ? -1 : 1)
        try await app.draw([CGPoint(x: 400, y: middle - half), CGPoint(x: 400, y: middle + half)], stays: 0.3)
    }
    private func place(_ app: Visit, _ line: Int) -> CGFloat? { app.everything.first { $0.label == "Line \(line)" }?.frame.minY }
    /// Each line stands right under the one before, whichever are seen.
    private func isWhole(_ app: Visit, _ music: Music) -> Bool {
        let all = app.all.compactMap { own in own.label.flatMap { $0.hasPrefix("Line ") ? Int($0.dropFirst(5)) : nil } }.sorted()
        return all.count > 1 && zip(all, all.dropFirst()).allSatisfy { one, next in
            guard let y = music.tops[one], let under = music.tops[next] else { return false }
            return next == one + 1 && abs(under - y - Page.heights[one % 3]) < 1
        }
    }

    /// The lines go with the finger, back and ahead, and the next line that is played stands at the top as ever.
    @Test(arguments: sizes, [150.0, -150]) func itGoesWithTheFinger(_ size: CGSize, _ points: Double) async throws {
        let music = Music(), (app, top) = try await open(music, size)
        try await draw(app, points, size)
        let now = try #require(place(app, 6)) - Page.heights[2] - top
        // The first few points say whether it is a tap.
        #expect(now * points > 0 && abs(now) <= 151 && abs(now) > 120, "drawn by \(points), the lines went by \(now)")
        #expect(isWhole(app, music), "\(app.all.compactMap(\.label))")
        #expect(music.taps == 0)
        try await Task.sleep(for: .seconds(1))   // fixed wait: long enough for the page to go back by itself, which it may not
        #expect(try #require(place(app, 6)) - Page.heights[2] - top == now)
        music.now = 6
        try await app.wait(3, "the music takes the page back") { place(app, 6).map { abs($0 - top) < 0.5 } == true }
        #expect(isWhole(app, music))
        try await app.close()
    }

    /// Back to the first line and ahead to the last one, far more than a page away, and from there back to the music.
    @Test(arguments: zip(sizes, [40, 26, 14])) func toBothEnds(_ size: CGSize, _ count: Int) async throws {
        let music = Music(), (app, top) = try await open(music, size), bottom = top + size.height, middle = count / 2, last = count - 1
        (music.now, music.count) = (middle, count)
        try await app.wait(3, "line \(middle)") { place(app, middle).map { abs($0 - top) < 0.5 } == true }
        for (points, line, isThere) in [(900.0, 0, { place(app, 0).map { abs($0 - top) < 1 } == true }), (-900, last, { place(app, last).map { abs($0 + Page.heights[last % 3] - bottom) < 1 } == true })] as [(Double, Int, () -> Bool)] {
            for _ in 0..<12 { if isThere() { break }; try await draw(app, points, size) }
            // After so quick a finger it glides past its end and comes back.
            try await app.wait(3, "the page rests with line \(line) at its edge") { isThere() && isWhole(app, music) }
            #expect(isWhole(app, music), "line \(line) at \(place(app, line) ?? .nan), the page from \(top) to \(bottom): \(app.all.map { "\($0.label ?? "") at \($0.frame.minY)" }), laid out at \(music.tops.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })")
        }
        music.now = middle + 1
        try await app.wait(3, "the music takes the page back") { place(app, middle + 1).map { abs($0 - top) < 0.5 } == true }
        #expect(isWhole(app, music))
        try await app.close()
    }

    /// While the finger is down the music takes nothing from under it, and the line after that one takes the page back.
    @Test func underTheFingerItStays() async throws {
        let size = Self.sizes[0], music = Music(), (app, top) = try await open(music, size)
        try await app.hand.fingerDown(at: CGPoint(x: 400, y: 400))
        try await app.hand.fingerMove(to: CGPoint(x: 400, y: 600), duration: 0.4)
        try await app.drawn.settle()
        let before = try #require(place(app, 5))
        #expect(before > top + 150)
        music.now = 6
        try await Task.sleep(for: .seconds(0.6))   // fixed wait: three times as long as the page would take to go back
        #expect(place(app, 5) == before)
        try await app.hand.fingerUp()
        try await app.drawn.settle()
        music.now = 7
        try await app.wait(3, "the music takes the page back") { place(app, 7).map { abs($0 - top) < 0.5 } == true }
        try await app.close()
    }

    /// A tap tells the page what it told before, and moves nothing; neither does a finger on a page that is all there.
    @Test func aTapReachesThePage() async throws {
        let size = Self.sizes[0], music = Music(), (app, top) = try await open(music, size)
        try await app.touch(CGPoint(x: 400, y: 500))
        #expect(music.taps == 1 && place(app, 5) == top)
        (music.now, music.count) = (0, 5)
        try await app.wait(3, "the short page") { place(app, 0).map { abs($0 - top) < 0.5 } == true }
        try await draw(app, -150, size)
        #expect(place(app, 0) == top)
        try await app.close()
    }

    /// Lines that are taken off the page while it is drawn to them leave no empty page.
    @Test func linesThatGo() async throws {
        let size = Self.sizes[0], music = Music(), (app, top) = try await open(music, size)
        // So quick a finger lets the page glide: how far is the system's own.
        for _ in 0..<3 { try await draw(app, -800, size) }
        let seen = app.all.compactMap(\.label).filter { $0.hasPrefix("Line ") }.compactMap { Int($0.dropFirst(5)) }
        #expect(seen.min().map { $0 > 9 } == true, "\(seen)")
        music.count = 9
        try await app.wait(3, "the line that is played") { place(app, 5).map { abs($0 - top) < 0.5 } == true }
        #expect(isWhole(app, music))
        try await app.close()
    }

    /// A piece as it is played, and while it is counted off: "Pause" stands there all the time.
    @Test(arguments: [1, 4]) func aPieceIsScrolledWhileItPlays(_ line: Int) async throws {
        Made.begin()
        Pieces.shared.save(Work(id: Pieces.newID(), sheet: Made.sheet(40), source: .hand))
        defer { Drawn.step("loud") }
        let part = SightReader.Part(id: Pieces.shared.all[0].id, bars: 0..<40, tempo: 300)
        let app = try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, Courses.shared[.passages], Settings(), waiting: false, part: part) })
        /// The line at the top of the page, and where it begins.
        func top() -> (line: Int, at: CGFloat) {
            app.all.filter { $0.label!.hasPrefix("Line ") && $0.frame.maxY > 140 }.min { $0.frame.minY < $1.frame.minY }.map { (Int($0.label!.dropFirst(5).prefix { $0.isNumber }) ?? 0, $0.frame.minY) } ?? (0, 0)
        }
        try await app.wait(60, "line \(line)") { app.one("Pause") != nil && top().line >= line }
        // The music waits from here on, and goes on by the steps below.
        Clock.now = Clock.now; defer { Clock.release() }
        try await app.drawn.settle()
        let now = top()
        var before = now
        for points in line == 1 ? [-300.0] : [300, -300] {
            try await app.draw([CGPoint(x: 410, y: 500 - points / 2), CGPoint(x: 410, y: 500 + points / 2)], stays: 0.3)
            let drawn = top()
            #expect(points > 0 ? drawn.line < before.line : drawn.line > before.line || drawn.at < before.at - 100, "line \(before.line) at \(before.at), drawn by \(points): line \(drawn.line) at \(drawn.at)")
            #expect(app.one("Pause") != nil)
            before = drawn
        }
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "scrolled at line \(line).png")
        var next = 0
        try await app.wait(60, "the next line takes the page back") { Clock.now += 0.1; next = top().line; return next > now.line && abs(top().at - now.at) < 60 && app.one("Pause") != nil && next <= now.line + 2 }
        try await app.close()
    }
}
