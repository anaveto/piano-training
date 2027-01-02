import Foundation
import Testing

/// "between movements, there should be a pause": at the end of a movement the app waits. The pedal or the button starts the next one, with a count-off and at its own tempo.
@MainActor struct MovementTests {
    init() { begin() }

    /// The second movement: its metre, two bars of it, and the quarter notes a minute that its page asks for. `beats`: how many of its beats four seconds are.
    struct Second: Sendable, CustomTestStringConvertible { let testDescription: String, time: (Int, Int), line: String, tempo: Int, beats: Int }

    nonisolated private static let seconds = [
        Second(testDescription: "6/8 at 60 dotted quarters", time: (6, 8), line: "C4:8 D4:8 E4:8 F4:4. | G4:8 F4:8 E4:8 D4:4.", tempo: 90, beats: 4),
        Second(testDescription: "3/4, twice as fast", time: (3, 4), line: "C4:4 D4:4 E4:4 | G4:4 F4:4 E4:4", tempo: 120, beats: 8),
        Second(testDescription: "4/4, half as fast", time: (4, 4), line: "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4", tempo: 30, beats: 2),
        Second(testDescription: "2/2 at the same tempo", time: (2, 2), line: "C4:2 E4:2 | G4:2 E4:2", tempo: 60, beats: 2),
    ]

    /// The first bar of a movement is taken out: the movement begins with its next bar, and has its name there. One that had only this bar is gone, and the one after it keeps its own name.
    @Test func withoutItsFirstBar() {
        var own = sheet([(0, (0..<6).map { _ in "C4:1" }.joined(separator: " | "))])
        for (bar, name) in [(2, "Romanze"), (4, "Rondo")] { (own.bars[bar].isFirst, own.bars[bar].signs) = (true, [.init(name: "movement", staff: 0, tick: 0, text: name)]) }
        func names() -> [String?] { own.movements.map { own.name(ofMovement: $0) } }
        #expect(own.movements == [0..<2, 2..<4, 4..<6] && names() == ["movement 1", "Romanze", "Rondo"])
        own.deleteBar(2)
        #expect(own.movements == [0..<2, 2..<3, 3..<5] && names() == ["movement 1", "Romanze", "Rondo"])
        own.deleteBar(2)
        #expect(own.movements == [0..<2, 2..<4] && names() == ["movement 1", "Rondo"])
        own.deleteBar(1)
        #expect(own.movements == [0..<1, 1..<3] && own.bars[0].isFirst == nil)
    }

    /// A heading in capitals is written small, but its number keeps them; one that the page has in small letters stays as it is.
    @Test(arguments: [("II. ROMANZE", "II. Romanze"), ("MENUETTO II", "Menuetto II"), ("XIV. AIR", "XIV. Air"), ("ROMANZE", "Romanze"), ("VIVACE", "Vivace"), ("II. Romanze", "II. Romanze")]) func aHeadingInCapitals(_ printed: String, _ name: String) {
        var own = sheet([(0, "C4:1 | D4:1 | E4:1 | F4:1")])
        (own.bars[2].isFirst, own.bars[2].signs) = (true, [.init(name: "movement", staff: 0, tick: 0, text: printed)])
        #expect(own.name(ofMovement: 2..<4) == name)
    }

    /// Nothing else that stood in the bar goes over with the name: not how loud it began, nor bold words in the middle of it.
    @Test func onlyTheNameGoesOver() {
        var own = sheet([(0, "C4:1 | D4:1 | E4:1")])
        own.bars[0].signs = [.init(name: "movement", staff: 0, tick: 0, text: "Romanze"), .init(name: "p", staff: 0, tick: 0), .init(name: "movement", staff: 0, tick: 960, text: "Trio")]
        own.deleteBar(0)
        #expect(own.bars[0].signs == [.init(name: "movement", staff: 0, tick: 0, text: "Romanze")])
    }

    /// A movement of two bars at 60, and after it these.
    private func sitting(_ others: [Second]) -> Sitting {
        var own = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | E4:4 D4:4 C4:2")])
        own.tempo = 60
        for (number, other) in others.enumerated() {
            var next = sheet([(0, other.line)], time: other.time).bars
            next[0].signs = [Sheet.Sign(name: "movement", staff: 0, tick: 0, text: ["Romanze", "Rondo"][number]), Sheet.Sign(name: "metronome", number: other.tempo, staff: 0, tick: 0, text: "quarter")]
            own.bars[own.bars.count - 1].edge = "light-heavy"
            own.bars += next
        }
        let work = Work(id: Pieces.newID(), sheet: own, source: .hand)
        Pieces.shared.save(work)
        return Sitting(.passages, with: Settings(), .init(id: work.id, bars: work.sheet.bars.indices, tempo: 60, asPrinted: true))
    }

    /// The first movement is over: the next one stands at the top of the page, and nothing sounds or counts, however long the player rests.
    @Test(arguments: seconds) func theNextOneWaits(_ second: Second) throws {
        let own = sitting([second]), reader = own.reader, first = reader.passages[0]
        own.hand.go(first.end + 5) { reader.phase != .playing }
        let ticks = own.player.clicks.count
        own.hand.go(Clock.now + 60)
        #expect(reader.phase == .ready && reader.isBetween && reader.count == nil && own.player.clicks.count == ticks)
        #expect(own.player.clicks.allSatisfy { $0.at < first.end - 0.01 }, "it ticks on after the end")
        #expect(reader.passages.count == 2 && reader.rows[reader.current].passage === reader.passages[1])
        reader.stop()
    }

    /// The pedal: four seconds are counted off in its own beats, and it is played at its own tempo.
    @Test(arguments: seconds) func itIsCountedOffAtItsTempo(_ second: Second) throws {
        let own = sitting([second]), reader = own.reader
        own.hand.go(Clock.now + 60) { reader.phase != .playing }
        try #require(reader.passages.count == 2)
        let next = reader.passages[1], ticks = own.player.clicks.count
        reader.resume()
        var numbers: [Int] = []
        own.hand.go(Clock.now + 60) {
            if let number = reader.count, numbers.last != number { numbers.append(number) }
            return next.isScheduled && Clock.now > next.start
        }
        #expect(next.tempo == second.tempo && !reader.isBetween)
        #expect(numbers == Array((1...second.beats).reversed()))
        #expect(own.player.clicks.dropFirst(ticks).filter { $0.at < next.start - 0.01 }.count == second.beats)
        own.hand.go(Clock.now + 60) { reader.phase != .playing }
        #expect(reader.phase == .stopped && reader.accuracy == 1, "\(next.account)")
    }

    /// The next one is drawn while the player rests, and waits; the pedal before that begins it all the same.
    @Test(arguments: [false, true]) func theNextOneIsDrawnInThePause(_ isPressed: Bool) {
        let held = HeldPages(), own = sitting([Self.seconds[0]]), reader = own.reader
        held.draw()
        own.hand.go(Clock.now + 60) { reader.phase != .playing }
        #expect(reader.passages.count == 1 && reader.phase == .ready && reader.isBetween && held.all.count == 1)
        if isPressed { reader.resume() } else { held.draw() }
        #expect(reader.passages.count == 2 && reader.playing == 1 && reader.isBetween == !isPressed && reader.phase == (isPressed ? .playing : .ready))
        reader.stop()
    }

    /// Three movements: each one waits for the pedal, and after the last one it is over.
    @Test func eachWaits() throws {
        let own = sitting([Self.seconds[0], Self.seconds[1]]), reader = own.reader
        var stood: [Int] = []
        for _ in 0..<2 {
            own.hand.go(Clock.now + 60) { reader.phase != .playing }
            #expect(reader.phase == .ready && reader.isBetween)
            stood.append(reader.passages.count)
            reader.resume()
        }
        own.hand.go(Clock.now + 60) { reader.phase != .playing }
        #expect(stood == [2, 3] && reader.passages.count == 3 && reader.phase == .stopped && reader.accuracy == 1)
    }

    /// The pedal right after the end is a pause: the movement does not come again, and the next one waits.
    @Test(arguments: [0.1, 0.5]) func pausedRightAfterItsEnd(_ seconds: Double) throws {
        let own = sitting([Self.seconds[0]]), reader = own.reader
        own.hand.go(reader.passages[0].end + seconds)
        reader.pause()
        own.hand.go(Clock.now + 20)
        #expect(reader.phase == .ready && reader.isBetween && reader.playing == 1)
        reader.stop()
    }

    /// With the last note struck the pedal means the next movement: it is counted off at once. Before that note it is a pause.
    @Test func goneOnWithTheLastNoteDown() throws {
        let own = sitting([Self.seconds[0]]), reader = own.reader, first = reader.passages[0]
        own.hand.go(first.end - 2.5)
        #expect(!reader.asksDone)
        own.hand.go(first.end - 0.5)
        #expect(reader.asksDone && reader.asksNext)
        reader.done()
        own.hand.go(Clock.now + 1)
        #expect(reader.phase == .playing && reader.playing == 1 && !reader.isBetween && reader.count != nil)
        reader.stop()
    }
}
