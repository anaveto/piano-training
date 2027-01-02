import Foundation
import Testing

/// "It should always be possible to scroll": where the page stands while a finger draws it and the music goes on.
@MainActor struct PageScrollTests {
    init() { begin() }

    /// Six lines of different heights, 720 points together.
    private static let heights = [100.0, 200, 50, 150, 100, 120]
    private let lines = LineStack(count: 6) { Self.heights[$0] }

    // MARK: Places among the lines

    @Test(arguments: [(0, 0, 0), (0, 1, 100), (0, 1.5, 200), (1.5, 2, 100), (0.25, 3.5, 400), (2, 1, -200), (3.5, 0.25, -400), (0, 6, 720), (2, 9, 420)] as [(Double, Double, Double)])
    func howFarItIs(_ from: Double, _ to: Double, _ points: Double) { #expect(abs(lines.way(from: from, to: to) - points) < 0.001) }

    /// A page that the finger draws goes as far as the finger, over lines of any height, and no further than the lines reach.
    @Test(arguments: [(2, 0, 2), (2, 25, 2.5), (2, 50, 3), (2, 125, 3.5), (1.5, 100, 2), (2, -100, 1.5), (2, -250, 0.5), (1.5, -50, 1.25), (2, -900, 0), (2, 900, 6), (0, -10, 0), (6, 10, 6)] as [(Double, Double, Double)])
    func whereItComesTo(_ from: Double, _ points: Double, _ to: Double) { #expect(abs(lines.place(points, from: from) - to) < 0.001) }

    /// The lines of which a part is seen, one that only just comes in at the lower edge, too.
    @Test(arguments: [(0, 300, 0..<2), (0, 301, 0..<3), (0.5, 300, 0..<3), (0.5, 301, 0..<4), (1.5, 100, 1..<2), (4, 1000, 4..<6), (6, 300, 5..<6)] as [(Double, Double, Range<Int>)])
    func whatIsSeen(_ place: Double, _ height: Double, _ seen: Range<Int>) { #expect(lines.seen(at: place, height) == seen) }

    @Test func withoutLinesNothingMoves() {
        let none = LineStack(count: 0) { _ in 100 }
        #expect(none.place(50, from: 0) == 0 && none.way(from: 0, to: 3) == 0 && none.seen(at: 0, 300).isEmpty)
    }

    // MARK: The finger and the music

    /// The page with the third line at the top, drawn down by so many points.
    private func drawn(_ points: Double, _ own: PageScroll? = nil, top: Int = 2, offset: Double = 300) -> PageScroll {
        let page = own ?? PageScroll()
        page.begins(top: top, offset: offset)
        page.moves(to: offset + points, page.lines(6) { Self.heights[$0] }, height: 300)
        return page
    }

    @Test func untouchedItGoesWithTheMusic() {
        let page = PageScroll()
        page.moves(to: 500, lines, height: 300)
        #expect(page.at == nil && page.seen == nil && !page.follows())
    }

    /// Back to what was played, and ahead to what comes.
    @Test(arguments: [(-250, 0.5, 0..<3), (125, 3.5, 3..<6)] as [(Double, Double, Range<Int>)]) func bothWays(_ points: Double, _ at: Double, _ seen: Range<Int>) {
        let page = drawn(points)
        #expect(page.at == at && page.seen == seen)
    }

    /// After the finger has gone it stays where it is, until the next line is played.
    @Test func itStaysUntilTheNextLine() {
        let page = drawn(-250)
        page.rests()
        #expect(page.at == 0.5)
        #expect(page.follows() && page.at == nil && page.seen == nil)
        #expect(!page.follows())
    }

    /// The music takes the page from no finger, and from none that has let it glide.
    @Test func heldItDoesNotFollow() {
        let page = drawn(-250)
        #expect(!page.follows() && page.at == 0.5)
        page.moves(to: 200, lines, height: 300)
        #expect(page.at == 1.5)
        page.rests()
        #expect(page.follows())
    }

    /// A second finger goes on from where the first one left the page, whichever line the music has come to; one that catches a gliding page does not begin anew.
    @Test func fromWhereItStands() {
        let page = drawn(-250)
        page.begins(top: 4, offset: 999)
        page.moves(to: 100, lines, height: 300)
        #expect(page.at == 1)
        page.rests()
        _ = drawn(50, page, top: 4, offset: 0)
        #expect(page.at == 1.25)
    }

    /// The page goes with the finger from where it stood, not from the moment when it was clear that this is no tap: or each finger would leave it a little behind, and the first line out of reach.
    /// A scroll view that is not where it was sent counts from where it is.
    @Test(arguments: [(280, 200, 1.5), (420, 320, 1.5)] as [(Double, Double, Double)]) func fromWhereItStood(_ first: Double, _ last: Double, _ at: Double) {
        let page = PageScroll()
        page.stands(at: 300)
        page.begins(top: 2, offset: first)
        page.moves(to: last, lines, height: 300)
        #expect(page.at == at)
    }

    /// Ten points below the top the first move of a finger is already the last one that there is room for: it brings the first line to the top all the same.
    @Test func theLastFewPoints() {
        let page = drawn(-290)
        page.rests()
        page.stands(at: 10)
        page.begins(top: 2, offset: 0)
        page.moves(to: 0, lines, height: 300)
        #expect(page.at.map { abs($0) < 0.001 } == true)
    }

    /// A line counts as high as it was drawn; before that, and after the page has become wider, as it is reckoned.
    @Test func asHighAsItWasDrawn() {
        let page = PageScroll()
        page.measures(1, 400)
        _ = drawn(-100, page)
        #expect(page.at == 1.75)
        page.rests(); _ = page.follows()
        page.forgets()
        _ = drawn(-100, page)
        #expect(page.at == 1.5)
    }
}
