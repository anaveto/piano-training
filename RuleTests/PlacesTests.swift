import SwiftUI
import Testing

/// A page of notes that two fingers make larger, and that is turned with the iPad: what stays where, in numbers. The fingers themselves: `PageTests/ZoomTests.swift`.
@MainActor struct PlacesTests {
    init() { begin() }

    /// A page as wide as the screen twice, on an iPad held upright, with the bar at the top and the edge at the bottom.
    private func page(_ x: Double, _ y: Double, _ content: CGSize = CGSize(width: 1640, height: 3000)) -> ScrolledPage {
        ScrolledPage(bounds: CGRect(x: x, y: y, width: 820, height: 1180), content: content, over: EdgeInsets(top: 86, leading: 0, bottom: 20, trailing: 0))
    }

    @Test("The picture is put beside the notes: the line's new view comes first, then the old one goes") func aNewViewKeepsItsPlace() {
        var places = Places<Int>()
        let old = UUID(), new = UUID()
        places.stands(6, CGRect(x: 0, y: 900, width: 820, height: 150), old)
        places.stands(6, CGRect(x: 0, y: 400, width: 410, height: 75), new)
        places.stands(6, nil, old)
        #expect(places.frames == [6: CGRect(x: 0, y: 400, width: 410, height: 75)])
        places.stands(6, nil, new)
        #expect(places.frames.isEmpty)
    }

    @Test("What is between two fingers stays there", arguments: [(1.0, 0.0, 300.0), (1.5, 102.5, 525.0), (2, 205, 750), (5, 820, 2100)])
    func betweenTheFingers(_ times: Double, _ x: Double, _ y: Double) throws {
        var places = Places<Int>()
        places.stands(1, CGRect(x: 0, y: 100, width: 820, height: 200), UUID())
        places.stands(2, CGRect(x: 0, y: 400, width: 820, height: 200), UUID())
        // A quarter of the second line from its left and from its top; the page is scrolled by 300.
        let held = try #require(places.hold(CGPoint(x: 205, y: 450), at: CGPoint(x: 205, y: 150)))
        #expect(held.id == 2)
        #expect(held.offset(CGRect(x: 0, y: 400 * times, width: 820 * times, height: 200 * times)) == CGPoint(x: x, y: y))
    }

    @Test("Fingers between two lines, above the first one or below the last one hold the nearest", arguments: [(-20.0, 1), (130, 1), (180, 2), (900, 2)])
    func besideTheLines(_ y: Double, _ line: Int) {
        var places = Places<Int>()
        places.stands(1, CGRect(x: 0, y: 0, width: 820, height: 100), UUID())
        places.stands(2, CGRect(x: 0, y: 200, width: 820, height: 100), UUID())
        places.stands(3, CGRect(x: 0, y: y, width: 820, height: 0), UUID())
        #expect(places.hold(CGPoint(x: 400, y: y), at: .zero)?.id == line)
    }

    @Test("The page does not go past its edges") func theEdges() {
        #expect(page(0, 0).reached(CGPoint(x: -50, y: -500)) == CGPoint(x: 0, y: -86))
        #expect(page(0, 0).reached(CGPoint(x: 2000, y: 5000)) == CGPoint(x: 820, y: 1840))
        #expect(page(0, 0).reached(CGPoint(x: 300, y: 700)) == CGPoint(x: 300, y: 700))
        // One bar: shorter than the screen.
        #expect(page(0, 0, CGSize(width: 820, height: 600)).reached(CGPoint(x: 0, y: 200)) == CGPoint(x: 0, y: -86))
    }

    @Test("The middle of the screen is that of what the bar at the top leaves free") func theMiddle() { #expect(page(300, 900).middle == CGPoint(x: 410, y: 623)) }

    @Test("The chosen note comes into sight, with a finger's width around it, and the page goes no further than that", arguments: [
        ("to the right", CGRect(x: 900, y: 1500, width: 44, height: 44), CGPoint(x: 168, y: 1000)),
        ("below", CGRect(x: 100, y: 2200, width: 44, height: 44), CGPoint(x: 0, y: 1128)),
        ("above", CGRect(x: 100, y: 500, width: 44, height: 44), CGPoint(x: 0, y: 370)),
        ("under the bar at the top", CGRect(x: 100, y: 1050, width: 44, height: 44), CGPoint(x: 0, y: 920)),
        ("the first of all", CGRect(x: 0, y: 10, width: 44, height: 44), CGPoint(x: 0, y: -86)),
        ("the last of all", CGRect(x: 1596, y: 2950, width: 44, height: 44), CGPoint(x: 820, y: 1840))])
    func theChosenNote(_ place: String, _ note: CGRect, _ offset: CGPoint) { #expect(page(0, 1000).showing(note, room: 44) == offset) }

    @Test func aNoteInSightMovesNothing() { #expect(page(0, 1000).showing(CGRect(x: 100, y: 1500, width: 44, height: 44), room: 44) == nil) }
    @Test("Of what is longer than the screen its beginning is shown", arguments: [
        ("a line across", 300.0, CGRect(x: 0, y: 1200, width: 1640, height: 200), CGPoint(x: 0, y: 1000)),
        ("a scan further down", 0, CGRect(x: 0, y: 1500, width: 820, height: 1400), CGPoint(x: 0, y: 1414))])
    func itsBeginning(_ what: String, _ x: Double, _ frame: CGRect, _ offset: CGPoint) { #expect(page(x, 1000).showing(frame, room: 44) == offset) }

    @Test("At its largest the head of a note is 44 points high; a page whose notes are that large already gets no larger", arguments: [(820.0, 102.5, 5.5), (375, 75, 8.8), (820, 10, 1)])
    func theLargestSize(_ width: Double, _ heads: Double, _ times: Double) { #expect(ScrolledPage.most(width, heads) == times) }
}
