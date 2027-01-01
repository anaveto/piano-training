import CoreGraphics
import Foundation
import Observation
import os
import Testing

/// Choosing bars with the finger: which bar is under it, what a tap, a finger that rests and one on a handle make of the bars, and how the page goes on at its edges.
@MainActor struct BarPlacesTests {
    /// Two lines: the bars 0, 1 and 2 from 0 to 50 points down, the bars 3 and 4 from 100 to 150; each of them 100 points wide.
    let places = BarPlaces(), first = UUID(), second = UUID()
    private func frame(_ column: Int, _ y: Double) -> CGRect { CGRect(x: 100 * Double(column), y: y, width: 100, height: 50) }
    init() {
        begin()
        places.set(first, [0: frame(0, 0), 1: frame(1, 0), 2: frame(2, 0)])
        places.set(second, [3: frame(0, 100), 4: frame(1, 100)])
    }

    // MARK: Where the bars stand

    @Test func allBarsOfThePageInTheirOrder() { #expect(places.bars == [0, 1, 2, 3, 4]) }

    @Test func aLineThatIsNoLongerShownTakesItsBarsWithIt() {
        places.set(first, nil)
        #expect(places.bars == [3, 4])
        #expect(places.bar(at: CGPoint(x: 10, y: 10)) == 3)
    }

    @Test func aLineThatMovedStandsWhereItIsNow() {
        places.set(first, [0: frame(2, 200)])
        #expect(places.frame(0) == frame(2, 200))
        #expect(places.bars == [0, 3, 4])
    }

    /// Each line says its places again whenever the page is laid out.
    @Test func thePageIsDrawnAnewOnlyWhereAPlaceChanged() {
        let changes = OSAllocatedUnfairLock(initialState: 0)
        withObservationTracking { _ = places.lines } onChange: { changes.withLock { $0 += 1 } }
        places.set(second, [3: frame(0, 100), 4: frame(1, 100)])
        #expect(changes.withLock { $0 } == 0)
        places.set(second, [3: frame(0, 120), 4: frame(1, 120)])
        #expect(changes.withLock { $0 } == 1)
    }

    @Test func aBarOverTwoLinesBeginsOnTheFirstAndEndsOnTheLast() {
        places.set(first, [7: frame(0, 0)])
        places.set(second, [7: frame(1, 100)])
        #expect(places.frame(7) == frame(0, 0))
        #expect(places.frame(7, isEnd: true) == frame(1, 100))
    }

    @Test func aBarThatIsNotOnThePageHasNoPlace() { #expect(places.frame(9) == nil) }

    /// In a bar; above, below and between the lines; left and right of them; and right of a short line that is nearer than the bar above.
    @Test(arguments: [(150, 25, 1), (150, -500, 1), (150, 900, 4), (150, 70, 1), (150, 80, 4), (-300, 25, 0), (900, 25, 2), (290, 101, 4)] as [(Double, Double, Int)])
    func theNearestBar(_ x: Double, _ y: Double, _ bar: Int) { #expect(places.bar(at: CGPoint(x: x, y: y)) == bar) }

    @Test(arguments: [(150, 210, 4), (150, 211, nil), (260, 125, 4), (261, 125, nil), (-60, 25, 0), (-61, 25, nil), (150, -60, 1), (150, -61, nil)] as [(Double, Double, Int?)])
    func noneThatIsTooFarAway(_ x: Double, _ y: Double, _ bar: Int?) { #expect(places.bar(at: CGPoint(x: x, y: y), reach: 60) == bar) }

    @Test func noBarOnAnEmptyPage() { #expect(BarPlaces().bar(at: .zero) == nil) }

    /// The parts are all of the width, the heights too.
    @Test func partsOfALineBecomePlacesOnThePage() {
        let parts = [5: CGRect(x: 0.25, y: 0.125, width: 0.5, height: 0.0625)]
        #expect(BarPlaces.placed(parts, in: CGRect(x: 20, y: 300, width: 800, height: 200)) == [5: CGRect(x: 220, y: 400, width: 400, height: 50)])
    }

    // MARK: A tap

    @Test(arguments: [(3, nil, 3..<4), (3, 1..<2, 3..<4), (3, 3..<4, nil), (3, 2..<5, 3..<4), (nil, 1..<2, nil), (nil, nil, nil)] as [(Int?, Range<Int>?, Range<Int>?)])
    func aTapChoosesOneBarAndTheSameOneAgainNone(_ bar: Int?, _ chosen: Range<Int>?, _ new: Range<Int>?) { #expect(Range.tapped(bar, chosen) == new) }

    @Test(arguments: [(2, 5, 2..<6), (5, 2, 2..<6), (4, 4, 4..<5)]) func fromOneBarToAnother(_ a: Int, _ b: Int, _ all: Range<Int>) { #expect(Range.bars(a, b) == all) }

    @Test func theHandlesStandAtTheFirstAndTheLastBar() {
        #expect((2..<6).bar(atEnd: false) == 2)
        #expect((2..<6).bar(atEnd: true) == 5)
    }

    /// Behind the last bar, before the first one, and between them.
    @Test(arguments: [(8, 2..<9), (0, 0..<6), (3, 2..<4), (2, 2..<3)]) func chooseUpToHereGoesFromTheFarEnd(_ bar: Int, _ new: Range<Int>) { #expect((2..<6).upTo(bar) == new) }

    // MARK: A finger that rests, and goes on

    /// What the finger does one after the other, and the bars that are chosen then. `felt`: what it feels at each step.
    private func rest(_ steps: [(Double, Double, PullPhase)], _ chosen: Range<Int>? = nil, other: ((CGPoint, PullPhase) -> Bool)? = nil) -> (chosen: Range<Int>?, felt: [BarPull.Felt?]) {
        var pull = BarPull(), chosen = chosen
        let felt = steps.map { pull.rest(CGPoint(x: $0.0, y: $0.1), $0.2, places, &chosen, other: other) }
        return (chosen, felt)
    }

    @Test func aFingerThatRestsOnABarTakesIt() {
        let now = rest([(150, 25, .began)])
        #expect(now.chosen == 1..<2)
        #expect(now.felt == [.taken])
    }

    @Test func otherBarsThatWereChosenGiveWay() { #expect(rest([(150, 125, .began)], 0..<2).chosen == 4..<5) }

    /// It only comes to rest there: the bars stay until it moves.
    @Test func onBarsThatAreChosenTheyStay() {
        let now = rest([(150, 25, .began)], 0..<4)
        #expect(now.chosen == 0..<4)
        #expect(now.felt == [.taken])
    }

    @Test func allBarsToWhereItGoes() {
        let now = rest([(150, 25, .began), (150, 125, .moved)])
        #expect(now.chosen == 1..<5)
        #expect(now.felt == [.taken, .changed])
    }

    @Test func backBeforeTheFirstOneTheBarStays() { #expect(rest([(150, 25, .began), (250, 25, .moved), (50, 25, .moved)]).chosen == 0..<2) }

    @Test func inTheSameBarItFeelsNothingMore() { #expect(rest([(150, 25, .began), (160, 30, .moved)]).felt == [.taken, nil]) }

    @Test(arguments: [(210.0, 4..<5, BarPull.Felt.taken), (211, nil, nil)] as [(Double, Range<Int>?, BarPull.Felt?)])
    func itMeansABarUpToSixtyPointsBesideTheMusic(_ y: Double, _ chosen: Range<Int>?, _ felt: BarPull.Felt?) {
        let now = rest([(150, y, .began)])
        #expect(now.chosen == chosen)
        #expect(now.felt == [felt])
    }

    /// Far from the music none was taken: the way into it chooses none either.
    @Test func oneThatTookNoBarChoosesNoneOnItsWay() {
        let now = rest([(150, 900, .began), (150, 25, .moved)], 3..<4)
        #expect(now.chosen == 3..<4)
        #expect(now.felt == [nil, nil])
    }

    @Test func onItsWayItMayLeaveTheMusicFarBehind() { #expect(rest([(50, 25, .began), (150, 5000, .moved)]).chosen == 0..<5) }

    @Test func whenItLetsGoTheBarsStay() {
        let now = rest([(50, 25, .began), (150, 25, .moved), (150, 25, .ended), (150, 125, .moved)])
        #expect(now.chosen == 0..<2)
        #expect(now.felt == [.taken, .changed, nil, nil])
    }

    /// A note that the finger took moves with it to the end; the bars stay as they are.
    @Test func somethingElseUnderTheFingerHasItUntilItLeaves() {
        var told: [PullPhase] = []
        let now = rest([(150, 25, .began), (150, 125, .moved), (150, 125, .ended)], 2..<3) { _, phase in told.append(phase); return true }
        #expect(now.chosen == 2..<3)
        #expect(now.felt == [nil, nil, nil])
        #expect(told == [.began, .moved, .ended])
    }

    /// Bars are chosen, and a finger comes to rest on a note of them: the page chooses the note, and the bars do not come back.
    @Test func aNoteThatWasTakenInPlaceOfTheBarsStays() {
        var pull = BarPull(), bars: Range<Int>? = 0..<3, note: Int?, handed = 0
        for phase in [PullPhase.began, .moved, .ended] {
            _ = BarPull.hand({ bars }, to: { bars = $0; note = nil; handed += 1 }) {
                pull.rest(CGPoint(x: 150, y: 25), phase, places, &$0) { _, _ in (bars, note) = (nil, 7); return true }
            }
        }
        #expect(note == 7)
        #expect(bars == nil)
        #expect(handed == 0)
    }

    /// The finger stays in the bar that it took: whoever shows the bars hears of it once.
    @Test func theSameBarsAreHandedOnOnce() {
        var pull = BarPull(), bars: Range<Int>?, handed: [Range<Int>?] = []
        for phase in [PullPhase.began, .moved, .moved, .ended] {
            _ = BarPull.hand({ bars }, to: { bars = $0; handed.append($0) }) { pull.rest(CGPoint(x: 150, y: 25), phase, places, &$0, other: nil) }
        }
        #expect(handed == [1..<2])
    }

    @Test func nothingElseThereMeansTheBar() {
        var told: [PullPhase] = []
        #expect(rest([(150, 25, .began), (150, 125, .moved)]) { _, phase in told.append(phase); return false }.chosen == 1..<5)
        #expect(told == [.began])
    }

    @Test func theNextFingerIsAskedAnew() {
        var isOther = true
        let now = rest([(150, 25, .began), (150, 25, .ended), (150, 125, .began)]) { _, _ in defer { isOther = false }; return isOther }
        #expect(now.chosen == 4..<5)
    }

    /// A second finger came, to make the page larger: what the first one chose is given back, and it chooses nothing more.
    @Test(arguments: [nil, 2..<3, 1..<5]) func twoFingersGiveBackWhatTheFirstOneChose(_ chosen: Range<Int>?) {
        let now = rest([(150, 25, .began), (150, 125, .moved), (150, 125, .broken), (250, 125, .moved), (250, 125, .ended)], chosen)
        #expect(now.chosen == chosen)
        #expect(now.felt == [.taken, chosen == 1..<5 ? nil : .changed, nil, nil, nil])
    }

    /// The editor has more to give back than the bars: it is asked, and does it alone.
    @Test(arguments: [false, true]) func thePageGivesBackWhatItKnows(_ isNote: Bool) {
        var told: [PullPhase] = []
        let now = rest([(150, 25, .began), (150, 125, .broken), (150, 125, .moved)], 2..<3) { _, phase in told.append(phase); return phase == .broken || isNote }
        #expect(now.chosen == (isNote ? 2..<3 : 1..<2))
        #expect(told == [.began, .broken])
    }

    @Test func aHandleGivesBackWhatItChose() {
        var pull = BarPull(), chosen: Range<Int>? = 1..<4
        _ = pull.pull(CGPoint(x: 50, y: 125), .began, places, &chosen) { 1 }
        _ = pull.pull(CGPoint(x: 50, y: 25), .moved, places, &chosen) { 1 }
        #expect(chosen == 0..<2)
        #expect(pull.pull(CGPoint(x: 50, y: 25), .broken, places, &chosen) { 1 } == nil)
        #expect(chosen == 1..<4)
        #expect(pull.fixed == nil)
    }

    // MARK: A handle

    /// The last bar is drawn to the left over the first one, which stays.
    @Test func aHandleMovesItsEndAndTheOtherOneStays() {
        var pull = BarPull(), chosen: Range<Int>? = 1..<4
        #expect(pull.pull(CGPoint(x: 50, y: 125), .began, places, &chosen) { 1 } == .taken)
        #expect(pull.fixed == 1)
        #expect(chosen == 1..<4)
        #expect(pull.pull(CGPoint(x: 250, y: 25), .moved, places, &chosen) { 1 } == .changed)
        #expect(chosen == 1..<3)
        #expect(pull.pull(CGPoint(x: 50, y: 25), .moved, places, &chosen) { 1 } == .changed)
        #expect(chosen == 0..<2)
        #expect(pull.pull(CGPoint(x: 50, y: 25), .ended, places, &chosen) { 1 } == nil)
        #expect(pull.fixed == nil)
        #expect(chosen == 0..<2)
    }

    /// The system took the finger away: the next one begins anew.
    @Test func aHandleThatWasLetGoChoosesNothingMore() {
        var pull = BarPull(), chosen: Range<Int>? = 1..<4
        _ = pull.pull(CGPoint(x: 50, y: 125), .began, places, &chosen) { 1 }
        pull.end()
        #expect(pull.fixed == nil)
        #expect(pull.pull(CGPoint(x: 50, y: 25), .moved, places, &chosen) { 1 } == nil)
        #expect(chosen == 1..<4)
    }

    /// Two fingers: one holds a note when the other one leaves a handle.
    @Test func whoeverHasSomethingElseKeepsItWhenAHandleIsLetGo() {
        var pull = BarPull(), chosen: Range<Int>? = 1..<4, told: [PullPhase] = []
        for phase in [PullPhase.began, .moved, .ended] {
            _ = pull.rest(CGPoint(x: 150, y: 25), phase, places, &chosen) { _, phase in told.append(phase); return true }
            pull.end()
        }
        #expect(told == [.began, .moved, .ended])
    }

    /// The page with the bars was left while a finger held one.
    @Test func withoutBarsOnThePageNothingChanges() {
        var pull = BarPull(), chosen: Range<Int>? = 1..<4
        _ = pull.pull(.zero, .began, places, &chosen) { 1 }
        #expect(pull.pull(.zero, .moved, BarPlaces(), &chosen) { 1 } == nil)
        #expect(chosen == 1..<4)
    }
}

/// A page that goes on while a finger stands near one of its edges. 1000 points of it are seen, from 100 to 1100.
struct EdgeScrollTests {
    private static let area = 100.0...1100.0
    /// Where the page stands 0.3 s after a finger came to a place. It stood at 500 of 1000.
    private func step(_ finger: Double, from start: Double = 600, in area: ClosedRange<Double> = area, _ offset: Double = 500, after seconds: Double = 0.3) -> Double? {
        var scroll = EdgeScroll()
        #expect(scroll.step(finger, from: start, in: area, offset, most: 0...1000, at: 20) == nil)
        return scroll.step(finger, from: start, in: area, offset, most: 0...1000, at: 20 + seconds)
    }

    /// At the lower edge, beyond it, half way into the 70 points beside it, and where they begin; the same at the upper one.
    @Test(arguments: [(1100, 514), (1300, 514), (1065, 507), (1030, nil), (600, nil), (170, nil), (135, 493), (100, 486), (-90, 486)] as [(Double, Double?)])
    func theNearerTheEdgeTheFaster(_ finger: Double, _ offset: Double?) { #expect(step(finger) == offset) }

    /// 300 points are seen: 30 beside each edge.
    @Test(arguments: [(365, nil), (385, 507), (135, nil), (115, 493)] as [(Double, Double?)]) func aLowPageHasANarrowEdge(_ finger: Double, _ offset: Double?) {
        #expect(step(finger, from: 250, in: 100...400) == offset)
    }

    /// One that came down near the edge and goes sideways, or away from it, chooses in its line.
    @Test(arguments: [(1100, 1088, nil), (1100, 1087, 514), (1100, 1120, nil), (100, 112, nil), (100, 113, 486), (100, 80, nil)] as [(Double, Double, Double?)])
    func onlyOnItsWayToTheEdge(_ finger: Double, _ start: Double, _ offset: Double?) { #expect(step(finger, from: start) == offset) }

    @Test(arguments: [(0, nil), (0.25, nil), (0.3125, 514), (5, 514)] as [(Double, Double?)]) func aDragThatOnlyEndsThereMovesNothing(_ seconds: Double, _ offset: Double?) {
        #expect(step(1100, after: seconds) == offset)
    }

    /// Near the end of the page it goes as far as there is page, and at the end it stays.
    @Test(arguments: [(1100, 995, 1000), (1100, 1000, nil), (100, 5, 0), (100, 0, nil)] as [(Double, Double, Double?)])
    func noFurtherThanThePage(_ finger: Double, _ stood: Double, _ offset: Double?) { #expect(step(finger, stood) == offset) }

    @Test func itGoesOnForAsLongAsTheFingerStaysThere() {
        var scroll = EdgeScroll(), offset = 500.0
        for frame in 0..<10 { offset = scroll.step(1100, from: 600, in: Self.area, offset, most: 0...1000, at: 20 + 0.125 * Double(frame)) ?? offset }
        // From the fourth of them on, 0.375 s after the finger came.
        #expect(offset == 598)
    }

    @Test func whoLeavesTheEdgeWaitsThereAnew() {
        var scroll = EdgeScroll()
        func step(_ finger: Double, _ now: Double) -> Double? { scroll.step(finger, from: 600, in: Self.area, 500, most: 0...1000, at: now) }
        #expect(step(1100, 20) == nil)
        #expect(step(1100, 21) == 514)
        #expect(step(700, 22) == nil)
        #expect(step(1100, 23) == nil)
        #expect(step(1100, 23.25) == nil)
        #expect(step(1100, 23.5) == 514)
    }
}
