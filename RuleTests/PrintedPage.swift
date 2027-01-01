import CoreText
import Foundation
import Testing

/// A page of music for both hands as a printer makes it, drawn here sign by sign. The notes stand in its sheet too, as the reader of pictures gives them; what a test draws besides them is what that reader leaves out.
@MainActor final class PrintedPage {
    /// From one line of a staff to the next, in points.
    static let u = 12.0
    /// Two bars stand in a line; a quarter is so wide.
    static let wide = 95.0, left = 60.0, right = 1040.0
    private let context: CGContext, height: Double
    private(set) var sheet = Sheet()

    /// For each bar the four quarters of a hand: how many half spaces each head lies above the lowest line of its staff. The stems of the right hand go down, those of the left hand up. Nothing: no note stands there, nor in the sheet.
    init(right: [[Int?]] = [[5, 6, 7, 6], [7, 6, 5, 6]], left: [[Int?]] = [[2, 3, 2, 1], [1, 2, 3, 2]]) {
        height = 150 + 330 * Double((right.count + 1) / 2) + 40
        context = CGContext(data: nil, width: 1100, height: Int(height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1100, height: height))
        context.setFillColor(gray: 0, alpha: 1)
        for line in 0..<(right.count + 1) / 2 { for staff in 0...1 {
            let top = Self.top(line, staff)
            for step in 0..<5 { stroke([(Self.left, top + Double(step) * Self.u), (Self.right, top + Double(step) * Self.u)], 1.5) }
            sign(staff == 0 ? 0xE050 : 0xE062, 72, top + (staff == 0 ? 3 : 1) * Self.u)
            for x in [Self.x(1, 0) - 45, Self.right] { stroke([(x, top), (x, top + 4 * Self.u)], 2) }
        } }
        for (bar, both) in zip(right, left).enumerated() {
            sheet.bars.append(Sheet.Bar(voices: [both.0, both.1].enumerated().map { staff, heights in
                Sheet.Voice(staff: staff, events: heights.enumerated().compactMap { beat, height in height.map { note(bar, staff, 480 * beat, [$0]) } })
            }))
        }
    }

    static func top(_ line: Int, _ staff: Int) -> Double { 150 + 330 * Double(line) + (staff == 0 ? 0 : 145) }
    static func x(_ bar: Int, _ tick: Int) -> Double { (bar % 2 == 0 ? 190 : 640) + Double(tick) / 480 * wide }
    static func y(_ bar: Int, _ staff: Int, _ height: Int) -> Double { top(bar / 2, staff) + (4 - Double(height) / 2) * u }
    /// So many spaces over the staff of the right hand, or under that of the left one.
    static func over(_ bar: Int, _ spaces: Double) -> Double { top(bar / 2, 0) - spaces * u }
    static func under(_ bar: Int, _ spaces: Double) -> Double { top(bar / 2, 1) + (4 + spaces) * u }

    /// Draws a quarter or what `length` says, and gives it as the reader does, with the place of its head.
    func note(_ bar: Int, _ staff: Int, _ tick: Int, _ heights: [Int], length: Sheet.Length = Sheet.Length()) -> Sheet.Event {
        let x = Self.x(bar, tick), low = (staff == 0 ? Sheet.Clef.treble : .bass).low, side = (staff == 0 ? -0.55 : 0.55) * Self.u, ys = heights.map { Self.y(bar, staff, $0) }
        for y in ys { sign(length.type == 2 ? 0xE0A3 : 0xE0A4, x - 0.59 * Self.u, y) }
        stroke([(x + side, staff == 0 ? ys.min()! : ys.max()!), (x + side, staff == 0 ? ys.max()! + 3.5 * Self.u : ys.min()! - 3.5 * Self.u)], 1.5)
        var event = Sheet.Event(pitches: heights.map { Sheet.Pitch(step: low + $0, alter: 0) }, length: length)
        event.spot = CGPoint(x: x, y: ys[0])
        return event
    }

    /// What the reader took for something else.
    func change(_ change: (inout Sheet) -> Void) { change(&sheet) }

    // MARK: What is drawn

    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: height - y) }

    func stroke(_ points: [(Double, Double)], _ width: Double) {
        context.setLineWidth(width)
        context.addLines(between: points.map { point($0.0, $0.1) })
        context.strokePath()
    }

    private static let font = CTFontCreateWithFontDescriptor((CTFontManagerCreateFontDescriptorsFromURL(Bundle.main.url(forResource: "Bravura", withExtension: "otf")! as CFURL) as! [CTFontDescriptor])[0], 4 * u, nil)
    /// A sign of the music font, its origin there.
    func sign(_ code: UInt16, _ x: Double, _ y: Double, size: Double = 1) {
        var code = code, glyph = CGGlyph(), place = point(x, y)
        let font = CTFontCreateCopyWithAttributes(Self.font, 4 * Self.u * size, nil, nil)
        CTFontGetGlyphsForCharacters(font, &code, &glyph, 1)
        context.textPosition = .zero
        CTFontDrawGlyphs(font, &glyph, &place, 1, context)
    }

    /// The middle of its first letter stands over `x`, its foot on `y`.
    func text(_ text: String, _ x: Double, _ y: Double, font: String = "TimesNewRomanPS-BoldMT", size: Double = 23) {
        let own = CTFontCreateWithName(font as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): own]))
        context.textPosition = point(x - CTLineGetOffsetForStringIndex(line, 1, nil) / 2, y)
        CTLineDraw(line, context)
    }

    /// From one place to another, so many spaces high at its middle: up, or down below 0.
    func slur(_ from: (x: Double, y: Double), _ to: (x: Double, y: Double), high: Double = 1.3) {
        let path = CGMutablePath(), wide = to.x - from.x
        func control(_ share: Double, _ more: Double) -> CGPoint { point(from.x + share * wide, from.y + share * (to.y - from.y) - (high * Self.u + (high > 0 ? more : -more)) * 4 / 3) }
        path.move(to: point(from.x, from.y))
        path.addCurve(to: point(to.x, to.y), control1: control(0.25, 1.4), control2: control(0.75, 1.4))
        path.addCurve(to: point(from.x, from.y), control1: control(0.75, -1.4), control2: control(0.25, -1.4))
        context.addPath(path)
        context.setLineWidth(1)
        context.drawPath(using: .fillStroke)
    }

    /// Over or under the heads of two notes of the same hand, as most are printed.
    func slur(_ staff: Int, _ from: (bar: Int, beat: Int), _ to: (bar: Int, beat: Int), high: Double = 1.3) {
        func end(_ at: (bar: Int, beat: Int)) -> (x: Double, y: Double) {
            let step = sheet.bars[at.bar].voices[staff].events[at.beat].pitches[0].step - (staff == 0 ? Sheet.Clef.treble : .bass).low
            return (Self.x(at.bar, 480 * at.beat) + (at == from ? 0.3 : -0.3) * Self.u, Self.y(at.bar, staff, step) + (staff == 0 ? -1.2 : 1.2) * Self.u)
        }
        let (a, b) = (end(from), end(to))
        // Outside the staff all the way.
        let y = staff == 0 ? min(a.y, b.y, Self.over(from.bar, 0.6)) : max(a.y, b.y, Self.under(from.bar, 0.6))
        slur((a.x, y), (b.x, y), high: staff == 0 ? high : -high)
    }

    /// Its lines so many spaces apart at each end.
    func hairpin(_ from: Double, _ to: Double, _ y: Double, open: Double, close: Double) {
        for side in [-0.5, 0.5] { stroke([(from, y + side * open * Self.u), (to, y + side * close * Self.u)], 1.8) }
    }

    // MARK: What is read

    func picture() -> CGImage { context.makeImage()! }

    /// `size`: of the picture. In one that is twice as large there are 24 points from one line to the next.
    func read(size: Double = 1) throws -> (sheet: Sheet, said: [String], unclear: [Sheet.Place], doubts: [ScanRepair.Change]) {
        var (picture, sheet) = (picture(), sheet)
        if size != 1 {
            let own = try #require(CGContext(data: nil, width: Int(1100 * size), height: Int(height * size), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            own.interpolationQuality = .high
            own.draw(picture, in: CGRect(x: 0, y: 0, width: own.width, height: own.height))
            picture = own.makeImage()!
            for bar in sheet.bars.indices { for voice in sheet.bars[bar].voices.indices { for event in sheet.bars[bar].voices[voice].events.indices {
                let spot = sheet.bars[bar].voices[voice].events[event].spot!
                sheet.bars[bar].voices[voice].events[event].spot = CGPoint(x: spot.x * size, y: spot.y * size)
            } } }
        }
        return ScanSigns.added(to: sheet, ink: try #require(ScanInk(picture)), picture: picture)
    }
}

/// What stands in a sheet, in words: the bar and its quarter, from 1.
extension Sheet {
    private static func at(_ bar: Int, _ tick: Int) -> String { "\(bar + 1).\(tick % 480 == 0 ? "\(tick / 480 + 1)" : String(Double(tick) / 480 + 1))" }
    private func at(_ place: Place) -> String { Self.at(place.bar, Self.starts(bars[place.bar].voices[place.voice].events, bar: ticks(of: place.bar))[place.event]) }
    private func hand(_ staff: Int) -> String { staff == 0 ? "right" : "left" }

    var slursInWords: [String] { slurs.sorted { ($0.from, $0.to) < ($1.from, $1.to) }.map { "\(hand(bars[$0.from.bar].voices[$0.from.voice].staff)) \(at($0.from)) to \(at($0.to))" } }
    /// Hairpins, words and the like.
    var signsInWords: [String] { bars.indices.flatMap { bar in (bars[bar].signs ?? []).map { "\($0.text ?? $0.name) \(hand($0.staff)) \(Self.at(bar, $0.tick))" } } }
    private func each(_ words: (Event) -> String?) -> [String] {
        bars.indices.flatMap { bar in bars[bar].voices.indices.flatMap { voice in bars[bar].voices[voice].events.indices.compactMap { event in
            words(bars[bar].voices[voice].events[event]).map { "\(hand(bars[bar].voices[voice].staff)) \(at(Place(bar: bar, voice: voice, event: event))): \($0)" }
        } } }
    }
    /// From the lowest note up, "-" for one without.
    var fingersInWords: [String] { each { own in own.pitches.contains { $0.finger != nil } ? own.pitches.sorted { $0.step < $1.step }.map { $0.finger ?? "-" }.joined(separator: " ") : nil } }
    var marksInWords: [String] { each { $0.marks.isEmpty ? nil : $0.marks.sorted().joined(separator: " ") } }
}
