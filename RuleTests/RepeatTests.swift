import Foundation
import Testing

/// "when playing a piece, repeated sections don't repeat": the bars come in the order that the signs of the page ask for.
@MainActor struct RepeatTests {
    init() { begin() }

    /// `bars`: what stands at each bar. "|:" and ":|" begin and end a section, ":|3" one that is played three times, "1." and "2." are endings. `order`: the bars as they are played, counted from 1.
    struct Page: Sendable, CustomTestStringConvertible { let testDescription: String, bars: [String], order: [Int] }

    nonisolated private static let pages = [
        Page(testDescription: "a section in the middle", bars: ["", "|:", ":|", ""], order: [1, 2, 3, 2, 3, 4]),
        Page(testDescription: "a section of one bar", bars: ["", "|: :|", ""], order: [1, 2, 2, 3]),
        Page(testDescription: "all of it, without a sign at the beginning", bars: ["", "", ":|"], order: [1, 2, 3, 1, 2, 3]),
        Page(testDescription: "two sections in a row", bars: ["", ":|", "|:", ":|"], order: [1, 2, 1, 2, 3, 4, 3, 4]),
        Page(testDescription: "three times", bars: ["|:", ":|3", ""], order: [1, 2, 1, 2, 1, 2, 3]),
        Page(testDescription: "first and second ending", bars: ["|:", "1. :|", "2.", ""], order: [1, 2, 1, 3, 4]),
        Page(testDescription: "a first ending of two bars", bars: ["", "1.", "1. :|", "2."], order: [1, 2, 3, 1, 4]),
        Page(testDescription: "da capo al Fine", bars: ["", "Fine", "", "D.C. al Fine"], order: [1, 2, 3, 4, 1, 2]),
        Page(testDescription: "da capo al Fine, repeated only the first time", bars: ["|: :|", "Fine", "|: :|", "D.C. al Fine"], order: [1, 1, 2, 3, 3, 4, 1, 2]),
        Page(testDescription: "dal segno al Fine", bars: ["", "segno", "Fine", "D.S. al Fine"], order: [1, 2, 3, 4, 2, 3]),
        Page(testDescription: "da capo al Coda", bars: ["", "To Coda", "D.C. al Coda", "coda"], order: [1, 2, 3, 1, 2, 4]),
        Page(testDescription: "dal segno al Coda", bars: ["", "segno", "To Coda", "D.S. al Coda", "coda"], order: [1, 2, 3, 4, 2, 3, 5]),
        Page(testDescription: "no repeat", bars: ["", "", ""], order: [1, 2, 3]),
    ]

    /// Each bar is one long note, a step higher than the bar before.
    private func piece(_ bars: [String], _ time: (Int, Int)) -> Work {
        let line = bars.indices.map { "\(["C4", "D4", "E4", "F4", "G4", "A4"][$0]):\(time == (4, 4) ? "1" : "2.")" }.joined(separator: " | ")
        var own = sheet([(0, line)], time: time)
        for (index, signs) in bars.enumerated() {
            own.bars[index].opens = signs.contains("|:") ? true : nil
            own.bars[index].closes = signs.contains(":|3") ? 3 : signs.contains(":|") ? 2 : nil
            own.bars[index].ending = ["1.", "2."].first { signs.hasPrefix($0) }.map { String($0.prefix(1)) }
            own.bars[index].signs = ["segno", "coda"].contains(signs) ? [Sheet.Sign(name: signs, staff: 0, tick: 0)] : signs.contains(/D\.|Fine|To/) ? [Sheet.Sign(name: "jump", staff: 0, tick: 0, text: signs)] : nil
        }
        let work = Work(id: Pieces.newID(), sheet: own, source: .hand)
        Pieces.shared.save(work)
        return work
    }

    /// Opened from the page of the piece with the settings as they are, and played to its end: which bars were asked for, and whether each one was struck.
    private func played(_ work: Work, _ settings: Settings, bars: Range<Int>) throws -> (bars: [Int], share: Double?, phase: SightReader.Phase) {
        let own = Sitting(.passages, with: settings, .init(id: work.id, bars: bars, tempo: 240, asPrinted: settings.playing.asPrinted)), first = try #require(own.reader.passages.first)
        let notes = first.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.sorted { $0.start < $1.start }
        own.hand.go(Clock.now + 120) { own.reader.phase != .playing }
        return (notes.map { [60: 1, 62: 2, 64: 3, 65: 4, 67: 5, 69: 6][$0.key]! }, own.reader.accuracy, own.reader.phase)
    }

    @Test(arguments: pages, [(4, 4), (3, 4), (6, 8)]) func inTheOrderOfThePage(_ page: Page, _ time: (Int, Int)) throws {
        let played = try played(piece(page.bars, time), Settings(), bars: page.bars.indices)
        #expect(played.bars == page.order)
        #expect(played.share == 1 && played.phase == .stopped, "\(played)")
    }

    /// Some bars alone: what is repeated within them comes twice, and nothing leads out of them.
    @Test(arguments: [(1..<4, [2, 3, 2, 3, 4]), (2..<4, [3, 4]), (0..<1, [1])]) func someBarsAlone(_ bars: Range<Int>, _ order: [Int]) throws {
        #expect(try played(piece(["", "|:", ":|", ""], (4, 4)), Settings(), bars: bars).bars == order)
    }

    /// Repeated unless somebody switched it off, also in settings that were kept before there was a switch.
    @Test(arguments: [("{}", [1, 2, 1, 2]), (#"{"playing":{"tempo":70}}"#, [1, 2, 1, 2]), (#"{"playing":{"asPrinted":false}}"#, [1, 2])]) func theSwitch(_ saved: String, _ order: [Int]) throws {
        #expect(try played(piece(["|:", ":|"], (4, 4)), Settings(saved: Data(saved.utf8)), bars: 0..<2).bars == order)
    }

    // MARK: Listening to it

    /// The bars that are heard, each a second long, by the seconds at which they begin. `bars`: these alone, in this order.
    private func heard(_ page: [String], _ bars: [Int]? = nil, _ manner: Sheet.Manner = .init()) -> (bars: [Int], isEven: Bool) {
        let notes = piece(page, (4, 4)).sheet.sounding(tempo: 240, order: bars, manner).sorted { $0.on < $1.on }
        return (notes.map { [60: 1, 62: 2, 64: 3, 65: 4, 67: 5, 69: 6][$0.key]! }, zip(notes.indices, notes).allSatisfy { abs($1.on - Double($0)) < 0.001 })
    }

    /// Who listens to the piece hears each bar as often as the page asks for it, one after the other.
    @Test(arguments: pages) func listeningGoesInTheOrderOfThePage(_ page: Page) {
        let heard = heard(page.bars)
        #expect(heard.bars == page.order)
        #expect(heard.isEven)
    }

    /// Where the bars are named these are heard, in their order.
    @Test func listeningToSomeBars() {
        #expect(heard(["|:", "1. :|", "2.", ""], [2, 0]).bars == [3, 1])
    }

    /// The notes as they are written are heard once each.
    @Test func listeningToWhatIsWritten() {
        #expect(heard(["|:", "1. :|", "2.", ""], nil, .plain).bars == [1, 2, 3, 4])
    }
}
