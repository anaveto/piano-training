import CoreGraphics
import Foundation
import Testing

/// The black and white of a photographed page: how large its staves are, whatever else is printed there, and which ink holds together.
@MainActor struct ScanInkTests {
    init() { begin() }

    /// White paper, 700 points wide and 500 high, on which single points are made black.
    private struct Paper {
        let width = 700, height = 500
        var points = [UInt8](repeating: 255, count: 700 * 500)
        mutating func ink(_ left: Int, _ top: Int, _ width: Int, _ height: Int) { for y in top..<top + height { for x in left..<left + width { points[y * self.width + x] = 0 } } }
        /// Five lines, 20 points from one to the next.
        mutating func staff() { for line in 0..<5 { ink(40, 100 + 20 * line, 620, 3) } }
        /// An area in fine dots, as a grey field is printed, under the place of the staff.
        mutating func dots(every step: Int, _ size: Int) { for y in stride(from: 240, to: 440, by: step) { for x in stride(from: 40, to: 660, by: step) { ink(x, y, size, size) } } }
        func read() throws -> ScanInk? {
            var points = points
            let context = try #require(CGContext(data: &points, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            return ScanInk(try #require(context.makeImage()))
        }
    }

    /// A field in fine dots has far more edges than the music beside it, and is not taken for staves of a few points: the staff is found at its size.
    @Test(arguments: [[], [(5, 2)], [(4, 1)], [(3, 1)]] as [[(Int, Int)]]) func aStaffBesideAFieldOfDots(_ fields: [(step: Int, size: Int)]) throws {
        var paper = Paper()
        paper.staff()
        for field in fields { paper.dots(every: field.step, field.size) }
        let ink = try #require(try paper.read())
        #expect(abs(ink.space - 20) < 0.5)
        #expect(ink.staves.count == 1)
    }

    /// Dots alone are no music.
    @Test func dotsWithoutAStaff() throws {
        var paper = Paper()
        paper.dots(every: 5, 2)
        #expect(try paper.read() == nil)
    }

    struct Ink: Sendable, CustomTestStringConvertible { let testDescription: String, rows: [String], spots: [[Int]] }
    nonisolated static let inks = [
        Ink(testDescription: "one bar", rows: ["####", "####"], spots: [[0, 0, 4, 2]]),
        Ink(testDescription: "two legs that meet at the foot", rows: ["#..#", "#..#", "####"], spots: [[0, 0, 4, 3]]),
        Ink(testDescription: "two legs that do not meet", rows: ["#..#", "#..#"], spots: [[0, 0, 1, 2], [3, 0, 1, 2]]),
        Ink(testDescription: "two points that touch at a corner", rows: ["#.", ".#"], spots: [[0, 0, 2, 2]]),
        Ink(testDescription: "two bars side by side", rows: ["##.##", "##.##", "##.##"], spots: [[0, 0, 2, 3], [3, 0, 2, 3]]),
        Ink(testDescription: "two bars one above the other", rows: ["####", "....", "####"], spots: [[0, 0, 4, 1], [0, 2, 4, 1]]),
        Ink(testDescription: "one point", rows: ["#"], spots: [[0, 0, 1, 1]]),
    ]

    /// Ink that touches is one spot, also at a corner; with paper between it is two. Each by its left and upper edge, its width and its height.
    @Test(arguments: inks) func inkThatHoldsTogether(_ own: Ink) throws {
        var paper = Paper()
        paper.staff()
        for (y, row) in own.rows.enumerated() { for (x, point) in row.enumerated() where point == "#" { paper.ink(100 + x, 20 + y, 1, 1) } }
        let ink = try #require(try paper.read())
        #expect(ink.spots.filter { $0.bottom < 60 }.map { [$0.left - 100, $0.top - 20, $0.width, $0.height] } == own.spots)
    }
}
