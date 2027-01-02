import CoreGraphics
import Foundation
import Testing

/// Whole runs of the reader of PDFs that a program for notes made, and of what is known of a piece: made-up pages and files, drawn sign by sign, and all that is read from them, written down.
/// It is compared line by line with what stands in RuleTests/Runs/, as in RunTests.swift: whether the app is right is what EngravedTests and KnownPieceTests say.
/// Where a place or a size is moved step by step, all steps in a row with the same result stand in one line.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct PdfRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    private func same(_ name: String, _ tell: (inout WholeRun) throws -> Void) throws {
        var run = WholeRun()
        try tell(&run)
        try run.compare("pdf " + name)
    }
    @Test func staves() throws { try same("staves") { Self.staves(&$0) } }
    @Test func words() throws { try same("words") { Self.words(&$0) } }
    @Test func barLines() throws { try same("bar lines") { Self.barLines(&$0) } }
    @Test func headsAndStems() throws { try same("heads and stems") { Self.headsAndStems(&$0) } }
    @Test func chordsAndVoices() throws { try same("chords and voices") { Self.chordsAndVoices(&$0) } }
    @Test func dots() throws { try same("dots") { Self.dots(&$0) } }
    @Test func beamsAndFlags() throws { try same("beams and flags") { Self.beamsAndFlags(&$0) } }
    @Test func tremolos() throws { try same("tremolos") { Self.tremolos(&$0) } }
    @Test func triplets() throws { try same("triplets") { Self.triplets(&$0) } }
    @Test func clefsAndOctaveLines() throws { try same("clefs and octave lines") { Self.clefsAndOctaves(&$0) } }
    @Test func keysAndMetres() throws { try same("keys and metres") { Self.keysAndMetres(&$0) } }
    @Test func sharpsAndFlats() throws { try same("sharps and flats") { Self.sharpsAndFlats(&$0) } }
    @Test func timesInABar() throws { try same("times in a bar") { Self.timesInABar(&$0) } }
    @Test func ties() throws { try same("ties") { Self.ties(&$0) } }
    @Test func slurs() throws { try same("slurs") { Self.slurs(&$0) } }
    @Test func fingers() throws { try same("fingers") { Self.fingers(&$0) } }
    @Test func marksAndPedals() throws { try same("marks and pedals") { Self.marksAndPedals(&$0) } }
    @Test func linesBelowEachOther() throws { try same("lines below each other") { Self.linesBelowEachOther(&$0) } }
    @Test func wholeMusic() throws { try same("whole music") { Self.wholeMusic(&$0) } }
    @Test func musicByTheDice() throws { try same("music by the dice") { Self.musicByTheDice(&$0) } }
    @Test func signsOfTheFonts() throws { try same("signs of the fonts") { Self.signsOfTheFonts(&$0) } }
    @Test func commands() throws { try same("commands") { Self.commands(&$0) } }
    @Test func fonts() throws { try same("fonts") { Self.fonts(&$0) } }
    @Test func packedAndLockedFiles() throws { try same("packed and locked files") { Self.packedAndLocked(&$0) } }
    @Test func damagedFiles() throws { try same("damaged files") { Self.damagedFiles(&$0) } }
    @Test func piecesOfAFile() throws { try same("pieces of a file") { Self.piecesOfAFile(&$0) } }
    @Test func barsOfAWrongLength() throws { try same("bars of a wrong length") { Self.barsOfAWrongLength(&$0) } }
    @Test func knownBars() throws { try same("known bars") { Self.knownBars(&$0) } }
    @Test func knownNotes() throws { try same("known notes") { Self.knownNotes(&$0) } }
    @Test func knownAndRead() throws { try same("known and read") { Self.knownAndRead(&$0) } }
    @Test func knownSignsInThePicture() throws { try same("known signs in the picture") { Self.knownSigns(&$0) } }
    @Test func knownHeadsInThePicture() throws { try same("known heads in the picture") { Self.knownHeads(&$0) } }
    @Test func placesInThePicture() throws { try same("places in the picture") { Self.placesInThePicture(&$0) } }
    @Test func knownInAPhoto() throws { try same("known in a photo") { Self.knownInAPhoto(&$0) } }
    @Test func knownHollowHeads() throws { try same("known hollow heads") { Self.knownHollowHeads(&$0) } }
    @Test func knownWithoutStaves() throws { try same("known without staves") { Self.knownWithoutStaves(&$0) } }
    @Test func names() throws { try same("names") { Self.names(&$0) } }
    @Test func titles() throws { try same("titles") { Self.titles(&$0) } }
    @Test func strokesOfSmallNotes() throws { try same("strokes of small notes") { Self.strokes(&$0) } }
    @Test func piecesOnAPage() throws { try same("pieces on a page") { Self.piecesOnAPage(&$0) } }

    // MARK: How it is told

    static func steps(_ from: Double, _ to: Double, _ by: Double) -> [Double] { (0...Int(((to - from) / by).rounded(.down))).map { from + Double($0) * by } }
    private static func figure(_ value: Double) -> String { String(format: "%.2f", value) }
    private static func read(_ leaf: PrintedLines, _ metre: Sheet.Time? = nil) -> String { InWords.page(EngravedPage(leaf.ink, metre: metre)) }

    /// What comes for each of these values.
    private static func sweep(_ run: inout WholeRun, _ name: String, _ values: [Double], metre: Sheet.Time? = nil, _ draw: (Double) -> PrintedLines) { sweep(&run, name, values) { read(draw($0), metre) } }
    private static func sweep(_ run: inout WholeRun, _ name: String, _ values: [Double], tell: (Double) -> String) {
        var rows: [(from: Double, to: Double, text: String)] = []
        for value in values {
            let text = tell(value)
            if rows.last?.text == text { rows[rows.count - 1].to = value } else { rows.append((value, value, text)) }
        }
        for row in rows { run.say("\(name) \(figure(row.from))\(row.from == row.to ? "" : " to \(figure(row.to))"): \(row.text)") }
    }
    private static func each(_ run: inout WholeRun, _ base: PrintedLines, metre: Sheet.Time? = nil, _ all: [(name: String, change: (inout PrintedLines) -> Void)]) {
        for one in all {
            var own = base
            one.change(&own)
            run.say("\(one.name): \(read(own, metre))")
        }
    }
    /// A whole note for each hand.
    private static func plain(_ leaf: PrintedLines = PrintedLines(), _ change: (inout PrintedLines) -> Void = { _ in }) -> PrintedLines {
        var own = leaf
        for staff in own.tops.indices { own.note(own.left + 14 * own.gap, staff, 4, kind: 1, up: nil) }
        change(&own)
        return own
    }
    /// Two bars with a whole note for each hand, the line between them at 300.
    private static func two(_ leaf: PrintedLines = PrintedLines(), line: Bool = true, _ change: (inout PrintedLines) -> Void = { _ in }) -> PrintedLines {
        plain(leaf) { own in
            for staff in own.tops.indices { own.note(330, staff, 4, kind: 1, up: nil) }
            if line { own.bar(300) }
            change(&own)
        }
    }

    // MARK: The staves, words and bar lines of a page

    private static func staves(_ run: inout WholeRun) {
        func geometry(_ leaf: PrintedLines) -> String {
            let page = EngravedPage(leaf.ink)
            return page.systems.map { $0.staves.map { "\(figure($0.top))+\(figure($0.gap)) from \(figure($0.left)) to \(figure($0.right))" }.joined(separator: ", ") }.joined(separator: " // ") + " | " + InWords.page(page)
        }
        func moved(_ name: String, _ values: [Double], _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in geometry(plain { change(&$0, by) }) } }
        for (name, line) in [("the first line", 0), ("the second line", 1), ("the third line", 2), ("the lowest line", 4)] {
            moved("\(name) lower by", steps(-0.61, 0.6, 0.08)) { $0.ink.strokes[line].from.y += $1; $0.ink.strokes[line].to.y += $1 }
            moved("\(name) begins later by", steps(-7.3, 7.3, 0.73)) { $0.ink.strokes[line].from.x += $1 }
            moved("\(name) ends later by", steps(-7.3, 7.3, 0.73)) { $0.ink.strokes[line].to.x += $1 }
            moved("\(name) leans by", steps(0.01, 0.1, 0.02)) { $0.ink.strokes[line].to.y += $1 }
            run.say("without \(name): " + geometry(plain { $0.ink.strokes.remove(at: line) }))
        }
        moved("lines as thick as", steps(0.3, 3, 0.2)) { leaf, wide in for line in 0..<10 { leaf.ink.strokes[line].width = wide } }
        sweep(&run, "a space of", steps(1.55, 17, 0.35)) { gap in geometry(plain(PrintedLines([100, 100 + 12 * gap], gap: gap, right: 50 + 90 * gap))) }
        sweep(&run, "lines as long as", steps(21, 40, 1.5)) { long in geometry(PrintedLines([100, 130], gap: 2.5, right: 50 + long, clefs: "", time: nil)) }
        // Each line drawn bar by bar.
        func pieces(_ leaf: inout PrintedLines, apart: Double, lower: Double = 0) {
            for line in 0..<10 {
                let y = leaf.ink.strokes[line].from.y
                leaf.ink.strokes[line].to.x = 300
                leaf.stroke(300 + apart, y + lower, 500, y + lower)
            }
        }
        moved("lines in two pieces, apart by", steps(-1.05, 1.5, 0.1)) { pieces(&$0, apart: $1) }
        moved("the second piece lower by", steps(0.005, 0.12, 0.01)) { pieces(&$0, apart: 0, lower: $1) }
        run.say("three pieces, the last one first: " + geometry(plain { leaf in pieces(&leaf, apart: 0); for line in 0..<10 { let y = leaf.ink.strokes[line].from.y; leaf.stroke(498, y, 540, y); leaf.stroke(30, y, 52, y) }; leaf.ink.strokes.reverse() }))
        for (name, from, to) in [("a short stroke", 240.0, 275.0), ("a stroke longer than the staff", 30, 520), ("a stroke beside the staff", 510, 560), ("one before the staff", 5, 45)] {
            moved("\(name) above a line by", steps(0.01, 0.09, 0.02)) { $0.stroke(from, $0.y(1, 4) - $1, to, $0.y(1, 4) - $1) }
        }
        for place in [-2, 3, 10, 12] { run.say("one line more at \(place): " + geometry(plain { $0.stroke(50, $0.y(0, Double(place)), 500, $0.y(0, Double(place))) })) }
        run.say("ten lines without a space between the hands: " + geometry(plain(PrintedLines([100, 125]))))
        // Two staves beside each other.
        var left = PrintedLines(right: 260), right = PrintedLines(left: 290)
        for staff in 0...1 { left.note(140, staff, 4, kind: 1, up: nil); right.note(380, staff, 4, kind: 1, up: nil) }
        left.add(right)
        run.say("two beside each other: " + geometry(left))
        left.ink.strokes.reverse()
        run.say("the same, drawn from the end: " + geometry(left))
        // What joins two staves.
        let open = PrintedLines(isJoined: false)
        func joined(_ name: String, _ values: [Double], _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in geometry(plain(open) { change(&$0, by); $0.bar(500) }) } }
        run.say("not joined: " + geometry(plain(open)))
        joined("joined at", steps(37.2, 63, 1.1)) { $0.bar($1) }
        joined("joined down to", steps(-3, 9, 0.9)) { $0.stroke(50, $0.y(0, 0), 50, $0.y(1, $1)) }
        joined("joined from", steps(-32, 12, 2.1)) { $0.stroke(50, $0.y(0, $1), 50, $0.y(1, 8)) }
        joined("in two pieces, apart by", steps(-0.95, 1, 0.1)) { $0.stroke(50, $0.y(0, 0), 50, 140); $0.stroke(50, 140 + $1, 50, $0.y(1, 8)) }
        joined("in two pieces, beside each other by", steps(0.05, 0.6, 0.1)) { $0.stroke(50, $0.y(0, 0), 50, 142); $0.stroke(50 + $1, 140, 50 + $1, $0.y(1, 8)) }
        joined("a long piece and a short one in it, beside it by", [0, 0.2, 0.5]) { $0.stroke(50, $0.y(0, 0), 50, $0.y(1, 8)); $0.stroke(50 + $1, $0.y(0, 2), 50 + $1, $0.y(0, 4)) }
        for (name, tops, clefs) in [("one staff", [100.0], "G"), ("three staves", [100, 155, 210], "GGF"), ("four staves", [100, 155, 210, 265], "GFGF"), ("three staves, farther apart", [100, 160, 220], "GGF"), ("four staves, farther apart", [100, 160, 220, 280], "GFGF")] { run.say("\(name): " + geometry(plain(PrintedLines(tops, clefs: clefs)))) }
        run.say("nothing: " + geometry(PrintedLines([])))
        // The same page larger and smaller.
        let usual = two { $0.note(200, 0, 2, alter: 1); $0.word("3", 202, 80) }
        for scale in [0.5, 0.8, 1.5, 2.6] { run.say("as large as \(scale): " + geometry(usual.scaled(scale))) }
    }

    private static func words(_ run: inout WholeRun) {
        func lines(_ leaf: PrintedLines) -> String { EngravedPage(leaf.ink).lines.map { "“\($0.text)” \($0.font) \(figure($0.size)) from \(figure($0.left)) to \(figure($0.right)) at \(figure($0.y))" }.joined(separator: ", ") }
        sweep(&run, "two letters apart by", steps(-9.5, 9, 0.5), tell: { by in var own = PrintedLines([]); own.word("a", 100, 50); own.word("b", 105 + by, 50); return lines(own).replacingOccurrences(of: figure(105 + by), with: "the second").replacingOccurrences(of: figure(110 + by), with: "its end") })
        sweep(&run, "the second lower by", steps(-6.25, 6.5, 0.5), tell: { by in var own = PrintedLines([]); own.word("a", 100, 50); own.word("b", 105, 50 + by); return lines(own).replacingOccurrences(of: figure(50 + by), with: "its height") })
        var page = PrintedLines([])
        for (text, x, y) in [("Slowly now", 300.0, 90.0), ("   ", 40, 20), ("at the foot", 60, 700), ("left", 60, 90), ("and", 90, 90.2), ("a ", 120, 200), ("b", 133, 200), ("c", 141.5, 200)] { page.word(text, x, y) }
        run.say(lines(page))
    }

    private static func barLines(_ run: inout WholeRun) {
        func moved(_ name: String, _ values: [Double], line: Bool = false, _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in two(line: line) { change(&$0, by) } } }
        moved("a line at", steps(45.1, 515, 4.7)) { $0.bar($1) }
        run.say("none: " + read(two(line: false)))
        for (name, parts) in [("one for each staff", [(0, 0.0, 0, 8.0), (1, 0, 1, 8)]), ("the upper staff alone", [(0, 0, 0, 8)]), ("the lower staff alone", [(1, 0, 1, 8)]), ("between the staves", [(0, 8, 1, 0)]), ("from between them on", [(0, 12, 1, 8)])] as [(String, [(Int, Double, Int, Double)])] {
            run.say("\(name): " + read(two(line: false) { leaf in for part in parts { leaf.stroke(300, leaf.y(part.0, part.1), 300, leaf.y(part.2, part.3)) } }))
        }
        moved("one for each staff, the lower one beside by", steps(-0.45, 0.5, 0.1)) { $0.stroke(300, $0.y(0, 0), 300, $0.y(0, 8)); $0.stroke(300 + $1, $0.y(1, 0), 300 + $1, $0.y(1, 8)) }
        moved("it begins lower by", steps(-1.05, 1, 0.1)) { $0.stroke(300, 100 + $1, 300, 180) }
        moved("it ends higher by", steps(-1.05, 1, 0.1)) { $0.stroke(300, 100, 300, 180 - $1) }
        moved("for each staff, each begins lower by", steps(-0.95, 1, 0.1)) { leaf, by in for staff in 0...1 { leaf.stroke(300, leaf.y(staff, 0) + by, 300, leaf.y(staff, 8)) } }
        moved("for each staff, each ends higher by", steps(-0.95, 1, 0.1)) { leaf, by in for staff in 0...1 { leaf.stroke(300, leaf.y(staff, 0), 300, leaf.y(staff, 8) - by) } }
        moved("as thick as", steps(0.3, 4, 0.3)) { $0.bar(300, width: $1) }
        moved("a second one behind it by", steps(0.1, 12, 0.5)) { $0.bar(300); $0.bar(300 + $1) }
        moved("a thick one behind it by", steps(0.1, 12, 0.5)) { $0.bar(300); $0.bar(300 + $1, width: 3) }
        moved("a thick one before it by", steps(0.1, 12, 0.5)) { $0.bar(300); $0.bar(300 - $1, width: 3) }
        // As LilyPond draws it.
        moved("an area as wide as", steps(1.3, 6, 0.3)) { $0.area(300, 100, $1, 80) }
        moved("an area as high as", steps(10, 82, 4)) { $0.area(300, 100, 3, $1) }
        moved("an area from above, as far up as", steps(-90, 20, 9)) { $0.area(300, 100 + $1, 3, 80 - $1) }
        for (name, isFilled, isCurved) in [("not filled", false, false), ("with a curve", true, true)] { run.say("an area \(name): " + read(two(line: false) { $0.area(300, 100, 3, 80, isFilled: isFilled, isCurved: isCurved) })) }
        // Repeats: the dots stand on the side to which it is repeated.
        for (name, width) in [("single", nil), ("double", 0.8), ("thick", 3)] as [(String, Double?)] {
            moved("dots beside a \(name) line, away by", steps(-11.3, 11.3, 0.8)) { leaf, by in
                leaf.bar(300)
                if let width { leaf.bar(303, width: width) }
                leaf.repeats(by < 0 ? 300 + by : 303 + by)
            }
        }
        for (name, all) in [("one dot", [(0, 3.0), (1, 3)]), ("two in one staff", [(0, 3), (0, 5)]), ("two in the lower staff", [(1, 3), (1, 5)]), ("in other spaces", [(0, 1), (0, 3), (1, 1), (1, 3)]), ("in three spaces", [(0, 1), (0, 3), (0, 5), (1, 1), (1, 3), (1, 5)]), ("a little off", [(0, 3.15), (0, 5.15), (1, 3), (1, 5)]), ("more off", [(0, 3.25), (0, 5.25), (1, 3), (1, 5)])] as [(String, [(Int, Double)])] {
            for side in [-4.0, 7] { run.say("\(name) \(side < 0 ? "before" : "behind") it: " + read(two { leaf in leaf.bar(303, width: 3); for dot in all { leaf.sign(.dot, 300 + side, dot.0, dot.1) } })) }
        }
        moved("one pair beside the other by", steps(0.05, 1, 0.1), line: true) { leaf, by in leaf.bar(303, width: 3); for place in [3.0, 5] { leaf.sign(.dot, 296, 0, place); leaf.sign(.dot, 296 + by, 1, place) } }
        // At the beginning and the end of the line, and where nothing stands between two lines.
        for (name, change) in [
            ("it opens at the beginning", { $0.bar(95, width: 3); $0.bar(98); $0.repeats(100) }), ("it opens without its dots", { $0.bar(95, width: 3); $0.bar(98) }), ("a line behind the key", { $0.bar(96) }),
            ("it closes at the end", { $0.free(500); $0.bar(497, width: 0.8); $0.bar(500, width: 3); $0.repeats(491) }), ("it ends", { $0.free(500); $0.bar(496); $0.bar(500, width: 3) }), ("it opens at the end", { $0.bar(484, width: 3); $0.bar(487); $0.repeats(489) }),
            ("both sides", { $0.bar(303, width: 3); $0.bar(306); $0.repeats(294); $0.repeats(308) }), ("two with nothing between them", { $0.bar(312) }), ("and the second one opens", { $0.bar(312, width: 3); $0.bar(315); $0.repeats(317) }), ("and the second one closes", { $0.bar(312); $0.bar(315, width: 3); $0.repeats(306) }),
            ("the line thick at the left edge", { $0.bar(50, width: 3) })
        ] as [(String, (inout PrintedLines) -> Void)] { run.say("\(name): " + read(two { change(&$0) })) }
        sweep(&run, "the last line before the edge by", steps(0.5, 24, 1)) { by in two(PrintedLines(isJoined: false)) { $0.bar(50); $0.bar(500 - by) } }
        sweep(&run, "the last thick line before the edge by", steps(0.5, 24, 1)) { by in two(PrintedLines(isJoined: false)) { $0.bar(50); $0.bar(496 - by); $0.bar(500 - by, width: 3) } }
        // One staff: a stem may be as long as a bar line.
        let one = PrintedLines([100], clefs: "G", time: "2/4")
        each(&run, one, [
            ("one staff, a line", { $0.note(120, 0, 4, kind: 2); $0.bar(300); $0.note(330, 0, 4, kind: 2) }), ("a stem up", { $0.note(120, 0, 9, long: 4.5); $0.note(330, 0, 4) }), ("a stem down", { $0.note(120, 0, -1, up: false, long: 4.5); $0.note(330, 0, 4) }),
            ("no head at it", { $0.note(120, 0, 4); $0.stroke(200, 100, 200, 120); $0.note(330, 0, 4) })
        ])
    }

    // MARK: Notes

    /// The left hand holds a whole note, the right hand has quarters: the first is the one that is asked about.
    private static func quarters(_ leaf: PrintedLines = PrintedLines(), first: Bool = false, _ change: (inout PrintedLines) -> Void) -> PrintedLines {
        var own = leaf
        own.note(120, 1, 4, kind: 1, up: nil)
        for x in [120.0, 210, 300, 390].dropFirst(first ? 0 : 1) { own.note(x, 0, 5) }
        change(&own)
        return own
    }

    private static func headsAndStems(_ run: inout WholeRun) {
        func moved(_ name: String, _ values: [Double], _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in quarters { change(&$0, by) } } }
        for isUp in [true, false] {
            let way = isUp ? "up" : "down", sign = isUp ? -1.0 : 1
            moved("a stem \(way) beside its head by", steps(-3.1, 11.3, 0.3)) { $0.sign(.head(4), 120, 0, 5); $0.stroke(120 + $1, $0.y(0, 5), 120 + $1, $0.y(0, 5) + 17.5 * sign) }
            moved("a stem \(way) away from its head by", steps(-6.1, 6, 0.3)) { $0.sign(.head(4), 120, 0, 5); let x = isUp ? 125.9 : 120.25; $0.stroke(x, $0.y(0, 5) + $1 * sign, x, $0.y(0, 5) + 17.5 * sign) }
            moved("a stem \(way) as long as", steps(1.1, 20, 0.6)) { $0.note(120, 0, 5, up: isUp, long: $1 / 5) }
            moved("a stem \(way) as thick as", steps(0.2, 3, 0.2)) { $0.sign(.head(4), 120, 0, 5); let x = isUp ? 125.9 : 120.25; $0.stroke(x, $0.y(0, 5), x, $0.y(0, 5) + 17.5 * sign, $1) }
            moved("a stem \(way) through the head, as far as", steps(0.2, 20, 1.1)) { $0.sign(.head(4), 120, 0, 5); let x = isUp ? 125.9 : 120.25; $0.stroke(x, $0.y(0, 5) - $1 * sign, x, $0.y(0, 5) + 17.5 * sign) }
        }
        moved("a bracket beside it by", steps(-20, 20, 1.3)) { $0.note(120, 0, 5); $0.stroke(120 + $1, $0.y(0, 2), 120 + $1, $0.y(0, 12)) }
        for kind in [0, 1, 2, 4] { for isUp in [true, false, nil] as [Bool?] { run.say("a head \(kind) with a stem \(isUp.map { $0 ? "up" : "down" } ?? "missing"): " + read(quarters { $0.note(120, 0, 5, kind: kind, up: isUp) })) } }
        // Between the staves and far away the ledger lines say whose it is.
        for (name, staff) in [("the upper staff", 0), ("the lower staff", 1), ("none", nil)] as [(String, Int?)] {
            sweep(&run, "ledger lines of \(name), a note at", steps(-15, 46, 1)) { place in
                quarters { leaf in
                    leaf.sign(.head(1), 120, 0, place)
                    if let staff { leaf.ledgers(120, staff, Int(place) - 24 * staff) }
                }
            }
        }
        moved("ledger lines beside the head by", steps(-11.2, 11, 0.9)) { leaf, by in leaf.sign(.head(1), 120, 0, 18); leaf.ledgers(120 + by, 0, 18) }
        moved("ledger lines lower by", steps(-2.1, 2.1, 0.3)) { leaf, by in leaf.sign(.head(1), 120, 0, 18); for place in steps(10, 18, 2) { leaf.stroke(118, leaf.y(0, place) + by, 128, leaf.y(0, place) + by) } }
        moved("ledger lines as long as", steps(3, 40, 3)) { leaf, long in leaf.sign(.head(1), 120, 0, 18); for place in steps(10, 18, 2) { leaf.stroke(118, leaf.y(0, place), 118 + long, leaf.y(0, place)) } }
        moved("ledger lines as thick as", steps(0.3, 3, 0.3)) { leaf, wide in leaf.sign(.head(1), 120, 0, 18); for place in steps(10, 18, 2) { leaf.stroke(118, leaf.y(0, place), 128, leaf.y(0, place), wide) } }
        moved("a head lower by", steps(-2.55, 2.5, 0.3)) { $0.ink.glyphs.append($0.glyph(.head(1), 120, $0.y(0, 5) + $1)) }
        // Small heads.
        moved("a head as large as", steps(0.42, 1.3, 0.06)) { $0.note(120, 0, 5); $0.note(195, 0, 4, size: $1, flags: 1) }
        each(&run, PrintedLines(), [
            ("no heads at all", { _ in }),
            ("the last note first", { leaf in for x in [390.0, 120, 300, 210] { leaf.note(x, 0, Int(x / 60)) }; leaf.note(120, 1, 4, kind: 1, up: nil); leaf.ink.glyphs.reverse() })
        ])
        for type in [0, 1, 2, 4, 8, 16, 32, 64, 128] { run.say("a rest \(type): " + read(quarters { $0.sign(.rest(type), 120, 0, 4) })) }
        moved("a rest beside the head of another voice by", steps(-9, 9, 0.9)) { $0.note(120, 0, 5); $0.sign(.rest(4), 120 + $1, 0, 5) }
        moved("a rest over the head of another voice by", steps(-12, 12, 0.9)) { $0.note(120, 0, 5); $0.ink.glyphs.append($0.glyph(.rest(4), 121, $0.y(0, 5) - $1)) }
        sweep(&run, "a rest at", steps(-12, 40, 2)) { place in quarters { $0.sign(.rest(4), 120, 0, place) } }
    }

    private static func chordsAndVoices(_ run: inout WholeRun) {
        let half = PrintedLines(time: "2/4")
        func moved(_ name: String, _ values: [Double], _ base: PrintedLines = PrintedLines(time: "2/4"), _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in var own = base; own.note(120, 1, 4, kind: 2); change(&own, by); return own } }
        // Seconds stand on both sides of the stem.
        for isUp in [true, false] {
            for places in [[4, 3], [3, 4], [6, 5, 4], [4, 3, 2], [7, 4, 3], [6, 5, 3, 2]] {
                moved("places \(places) around a stem \(isUp ? "up" : "down"), the second ones beside by", [0, 2, 4, 5.2, 5.9, 6.5, 8, 9]) { leaf, by in
                    let stem = isUp ? 125.9 : 120.25
                    for (number, place) in places.enumerated() { leaf.sign(.head(2), 120 + (number % 2 == 0 ? 0 : isUp ? by : -by), 0, Double(place)) }
                    leaf.stroke(stem, leaf.y(0, isUp ? Double(places.max()!) : Double(places.min()!)), stem, isUp ? leaf.y(0, Double(places.min()!)) - 17.5 : leaf.y(0, Double(places.max()!)) + 17.5)
                }
            }
        }
        // Two voices that come near each other.
        for (name, upper, lower, without) in [("one height", [4], [4], []), ("a second", [3], [4], [-1.3, 0]), ("a second the other way", [4], [3], [-1.3, 0]), ("chords", [1, 3], [5, 7], []), ("crossed chords", [3, 6], [2, 5], [-1.3, 0]), ("a shared note", [2, 5], [5, 8], []), ("an octave crossed", [9], [2], [3.9, 6.5, 7.8])] as [(String, [Int], [Int], [Double])] {
            for kinds in [(2, 2), (2, 4), (4, 2)] {
                // Heads a step apart are never printed one over the other.
                sweep(&run, "\(name), \(kinds), the lower voice beside by", steps(-13, 13, 1.3).filter { by in !without.contains { abs($0 - by) < 0.01 } }) { by in
                    var leaf = half
                    leaf.note(140, 1, 4, kind: 2)
                    leaf.note(140, 0, upper, kind: kinds.0); leaf.note(140 + by, 0, lower, kind: kinds.1, up: false)
                    if kinds.0 == 4 { leaf.note(300, 0, upper) }
                    if kinds.1 == 4 { leaf.note(300 + by, 0, lower, up: false) }
                    return leaf
                }
            }
        }
        // The tip of a stem comes to the head of the other voice.
        sweep(&run, "a stem up from 9, as long as", steps(1.2, 6.4, 0.2)) { long in var own = half; own.note(120, 1, 4, kind: 2); own.note(120, 0, 9, kind: 2, long: long); own.note(120, 0, 2, kind: 2, up: false); return own }
        sweep(&run, "a stem down from 1, as long as", steps(1.2, 6.4, 0.2)) { long in var own = half; own.note(120, 1, 4, kind: 2); own.note(120, 0, 1, kind: 2, up: false, long: long); own.note(126, 0, 8, kind: 2); return own }
        each(&run, half, [
            ("one head, two stems", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 4, kind: 2); $0.stroke(120.25, 110, 120.25, 127.5) }),
            ("one head, one stem through it", { $0.note(120, 1, 4, kind: 2); $0.sign(.head(2), 120, 0, 4); $0.stroke(125.9, 92.5, 125.9, 127.5) }),
            ("both voices on one stem, drawn twice", { leaf in leaf.note(120, 1, 4, kind: 2); leaf.note(120, 0, 2, 6, kind: 2); leaf.stroke(125.9, leaf.y(0, 6) - 0.84, 125.9, leaf.y(0, 2) - 12) }),
            ("one voice with a part of the other's chord", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 2, 6, kind: 2); $0.stroke(125.9, $0.y(0, 2), 125.9, $0.y(0, 2) - 17.5) }),
            ("the same head twice, no stem", { leaf in leaf.note(120, 1, 4, kind: 1, up: nil); for x in [120, 120.5] { leaf.note(x, 0, 4, kind: 1, up: nil) } }),
            ("the same head twice, one stem", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 4, kind: 2); $0.sign(.head(2), 121, 0, 4) }),
            ("a half and a quarter on one place, one stem", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 4, kind: 2); $0.sign(.head(4), 127, 0, 4) }),
            ("three stems at one place", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 4, kind: 2); $0.note(127, 0, 4, kind: 2, up: false); $0.note(120, 0, 8, kind: 2, up: false) })
        ])
        // One stem through both staves.
        for (name, heads) in [("one of each", [(0, 8), (1, 0)]), ("two below", [(0, 8), (1, 0), (1, 2)]), ("two above", [(0, 6), (0, 8), (1, 0)])] {
            run.say("a chord of both hands, \(name): " + read({
                var own = half
                for head in heads { own.sign(.head(2), 120, head.0, Double(head.1)) }
                own.stroke(125.9, own.y(0, 2), 125.9, own.y(1, Double(heads.filter { $0.0 == 1 }.map(\.1).max()!)))
                return own
            }()))
        }
        // More than two voices, held notes, rests of one voice.
        let whole = { (leaf: inout PrintedLines) in leaf.note(120, 1, 4, kind: 1, up: nil) }
        func quarter(_ leaf: inout PrintedLines, _ place: Int, up: Bool, from: Double = 120) { for x in [120.0, 210, 300, 390] where x >= from { leaf.note(x, 0, place, up: up) } }
        each(&run, PrintedLines(), [
            ("two voices", { whole(&$0); quarter(&$0, 2, up: true); $0.note(120, 0, 8, kind: 2, up: false); $0.note(300, 0, 7, kind: 2, up: false) }),
            ("the second one ends before", { whole(&$0); quarter(&$0, 2, up: true); $0.note(120, 0, 8, kind: 2, up: false) }),
            ("the second one begins later", { whole(&$0); quarter(&$0, 2, up: true); $0.note(300, 0, 8, kind: 2, up: false) }),
            ("the first one begins later", { leaf in for x in [120.0, 210, 300, 390] { leaf.note(x, 1, 4) }; quarter(&leaf, 2, up: true, from: 200); leaf.note(120, 0, 8, kind: 1, up: nil) }),
            ("a whole note under quarters", { whole(&$0); quarter(&$0, 2, up: true); $0.note(120, 0, 8, kind: 1, up: nil) }),
            ("a whole note over quarters", { whole(&$0); quarter(&$0, 8, up: false); $0.note(120, 0, 0, kind: 1, up: nil) }),
            ("three voices", { whole(&$0); quarter(&$0, 1, up: true); $0.note(120, 0, 9, kind: 2, up: false); $0.note(300, 0, 9, kind: 2, up: false); $0.note(120, 0, 5, kind: 1, up: nil) }),
            ("four voices", { leaf in whole(&leaf); quarter(&leaf, 1, up: true); leaf.note(120, 0, 9, kind: 2, up: false); leaf.note(300, 0, 9, kind: 2, up: false); leaf.note(120, 0, 5, kind: 1, up: nil); leaf.note(128, 0, 6, kind: 1, up: nil) }),
            ("five voices", { leaf in whole(&leaf); quarter(&leaf, 1, up: true); leaf.note(120, 0, 9, kind: 2, up: false); leaf.note(300, 0, 9, kind: 2, up: false); for (number, place) in [4, 5, 6, 7].enumerated() { leaf.note(112 + 8 * Double(number), 0, place, kind: 1, up: nil) } }),
            ("two whole notes as a chord", { whole(&$0); $0.note(120, 0, 2, 6, kind: 1, up: nil) }), ("three whole notes", { whole(&$0); $0.note(120, 0, 2, 4, 6, kind: 1, up: nil) }),
            ("two whole notes a second apart", { whole(&$0); $0.note(120, 0, 4, kind: 1, up: nil); $0.note(128, 0, 3, kind: 1, up: nil) }), ("two whole notes of one height", { whole(&$0); $0.note(120, 0, 4, kind: 1, up: nil); $0.note(128, 0, 4, kind: 1, up: nil) }),
            ("two whole notes, far from each other", { whole(&$0); $0.note(120, 0, 4, kind: 1, up: nil); $0.note(134, 0, 2, kind: 1, up: nil) }),
            ("a whole and a double whole note", { whole(&$0); $0.note(120, 0, 4, kind: 1, up: nil); $0.note(120, 0, 1, kind: 0, up: nil) }),
            ("two whole notes where two voices come after", { $0.note(120, 1, 4, kind: 1, up: nil); $0.bar(300); $0.note(120, 0, 2, 6, kind: 1, up: nil); $0.note(330, 1, 4, kind: 1, up: nil); $0.note(330, 0, 2, kind: 2); $0.note(330, 0, 8, kind: 2, up: false); $0.note(420, 0, 2, kind: 2); $0.note(420, 0, 8, kind: 2, up: false) })
        ])
        for (name, isUp, rest) in [("a rest over the lower voice", false, 0.0), ("a rest under the upper voice", true, 9), ("a rest in the middle", true, 4), ("a rest in the middle, over the lower voice", false, 4)] {
            run.say("\(name): " + read({ var own = PrintedLines(); whole(&own); quarter(&own, isUp ? 2 : 7, up: isUp); own.sign(.rest(2), 120, 0, rest); own.sign(.rest(2), 300, 0, rest); return own }()))
            run.say("\(name), then a note: " + read({ var own = PrintedLines(); whole(&own); quarter(&own, isUp ? 2 : 7, up: isUp); own.sign(.rest(2), 120, 0, rest); own.note(300, 0, isUp ? 9 : 0, kind: 2, up: !isUp); return own }()))
        }
        each(&run, PrintedLines(), [
            ("a rest of the whole bar beside notes", { whole(&$0); quarter(&$0, 2, up: true); $0.sign(.rest(1), 270, 0, 8) }), ("rests in both voices", { whole(&$0); $0.note(120, 0, 2, kind: 2); $0.sign(.rest(2), 300, 0, 1); $0.sign(.rest(2), 120, 0, 8); $0.note(300, 0, 8, kind: 2, up: false) }),
            ("a rest and a whole note", { whole(&$0); $0.note(120, 0, 0, kind: 1, up: nil); $0.sign(.rest(4), 120, 0, 7); for x in [210.0, 300, 390] { $0.note(x, 0, 8, up: false) } }),
            ("the lower staff in two voices", { leaf in for x in [120.0, 210, 300, 390] { leaf.note(x, 0, 4) }; leaf.note(120, 1, 8, kind: 1, up: nil); for x in [210.0, 300, 390] { leaf.note(x, 1, 2) } }),
            ("alone for its time, upper staff", { whole(&$0); $0.note(120, 0, 2, kind: 2); $0.note(120, 0, 8, kind: 2, up: false); $0.note(300, 0, 5, kind: 2, up: false) }),
            ("alone for its time, lower staff", { $0.note(120, 0, 4, kind: 1, up: nil); $0.note(120, 1, 2, kind: 2); $0.note(120, 1, 8, kind: 2, up: false); $0.note(300, 1, 5, kind: 2) })
        ])
    }

    private static func dots(_ run: inout WholeRun) {
        /// A half note with its dot, and a quarter.
        func moved(_ name: String, _ values: [Double], place: Int = 5, _ change: @escaping (inout PrintedLines, Double) -> Void) {
            sweep(&run, name, values) { by in var own = PrintedLines(); own.note(120, 1, 4, kind: 1, up: nil); own.note(120, 0, place, kind: 2); own.note(390, 0, 5); change(&own, by); return own }
        }
        moved("a dot behind its note by", steps(-6, 24, 0.9)) { $0.sign(.dot, 120 + $1, 0, 5) }
        moved("a dot lower by", steps(-5.1, 5.1, 0.6)) { $0.ink.glyphs.append($0.glyph(.dot, 128.4, $0.y(0, 5) + $1)) }
        moved("a dot beside a note on a line, lower by", steps(-5.1, 5.1, 0.6), place: 4) { $0.ink.glyphs.append($0.glyph(.dot, 128.4, $0.y(0, 4) + $1)) }
        moved("a second dot behind the first by", steps(0.1, 11, 0.5)) { $0.sign(.dot, 128.4, 0, 5); $0.sign(.dot, 128.4 + $1, 0, 5) }
        // Two halves, one of them with a dot: the bar is as long with the one as with the other.
        func pair(_ name: String, _ values: [Double], _ change: @escaping (inout PrintedLines, Double) -> Void) {
            sweep(&run, name, values) { by in var own = PrintedLines(time: nil); own.note(120, 1, 4, kind: 1, up: nil); own.note(390, 1, 4); own.note(120, 0, 5, kind: 2); change(&own, by); return own }
        }
        pair("the next note behind this one by", steps(6.5, 24, 1.1)) { $0.note(120 + $1, 0, 5, kind: 2); $0.sign(.dot, 130.4 + $1 / 2, 0, 5) }
        pair("the next note lower by, before the dot", steps(-3, 3, 1)) { $0.note(130, 0, 5 + Int($1), kind: 2); $0.sign(.dot, 137, 0, 5) }
        for dots in 0...3 { for kind in [1, 2, 4] { run.say("\(dots) dots at a note \(kind): " + read(plain(PrintedLines(time: nil)) { $0.ink.glyphs.removeAll { $0.sign == .head(1) }; $0.note(120, 0, 5, kind: kind, up: kind == 1 ? nil : true, dots: dots); $0.note(120, 1, 5, kind: kind, up: kind == 1 ? nil : true, dots: dots) })) } }
        each(&run, PrintedLines(), [
            ("a dotted chord", { $0.note(120, 1, 4, kind: 1, up: nil); $0.note(120, 0, 3, 5, 7, kind: 2, dots: 1); $0.note(390, 0, 5) }), ("one dot at a chord", { $0.note(120, 1, 4, kind: 1, up: nil); $0.note(120, 0, 3, 7, kind: 2); $0.sign(.dot, 128.4, 0, 7); $0.note(390, 0, 5) }),
            ("a dotted rest", { $0.note(120, 1, 4, kind: 1, up: nil); $0.sign(.rest(2), 120, 0, 4); $0.sign(.dot, 128, 0, 3); $0.note(390, 0, 5) }), ("a dotted whole chord", { $0.note(120, 0, 2, 4, 6, kind: 1, up: nil, dots: 1); $0.note(120, 1, 2, 6, kind: 1, up: nil, dots: 1) })
        ])
        // A dot that may be of either voice: the bar decides.
        let waltz = PrintedLines(time: "3/4")
        for (name, lower) in [("halves below", [(2, 120.0), (4, 390)]), ("quarters below", [(4, 120), (4, 255), (4, 390)]), ("a dotted half below", [(2, 120)])] as [(String, [(Int, Double)])] {
            for places in [(4, 5), (5, 5), (5, 6), (4, 7)] {
                for beside in [0.0, 6, 6.5, 7.5] where beside > 0 || places.1 - places.0 != 1 {
                    run.say("\(name), \(places), beside by \(figure(beside)): " + read({
                        // Behind both heads, each in a space; two in the same one are printed as one.
                        func dot(_ place: Int) -> Double { Double(place - 1 + place % 2) }
                        var own = waltz
                        own.note(120, 1, 4, kind: 2, dots: 1)
                        own.note(120, 0, places.0, kind: 2)
                        own.sign(.dot, 128.5 + beside, 0, dot(places.0))
                        for (kind, x) in lower { own.note(x + beside, 0, places.1, kind: kind, up: false) }
                        if lower.count == 1, dot(places.1) != dot(places.0) { own.sign(.dot, 128.5 + beside, 0, dot(places.1)) }
                        return own
                    }()))
                }
            }
        }
        run.say("two dotted voices that are too long: " + read({ var own = waltz; own.note(120, 1, 4, kind: 2, dots: 1); own.note(120, 0, 4, kind: 2, dots: 1); own.note(390, 0, 4); own.note(127, 0, 5, kind: 2, up: false, dots: 1); return own }()))
    }

    private static func beamsAndFlags(_ run: inout WholeRun) {
        let half = PrintedLines(time: "2/4")
        /// Two eighths and a quarter over a half note: the beam is what is asked about.
        func pair(_ change: (inout PrintedLines) -> Void) -> PrintedLines { var own = half; own.note(120, 1, 4, kind: 2); own.note(120, 0, 5); own.note(160, 0, 5); own.note(300, 0, 5); change(&own); return own }
        func moved(_ name: String, _ values: [Double], _ change: @escaping (inout PrintedLines, Double) -> Void) { sweep(&run, name, values) { by in pair { change(&$0, by) } } }
        let tip = half.y(0, 5) - 17.5
        run.say("no beam: " + read(pair { _ in }))
        moved("a beam that begins later by", steps(-5, 5, 0.6)) { $0.beam(125.9 + $1, 165.9, tip) }
        moved("a beam that ends later by", steps(-5, 5, 0.6)) { $0.beam(125.9, 165.9 + $1, tip) }
        moved("a beam lower by", steps(-9, 24, 0.9)) { $0.beam(125.9, 165.9, tip + $1) }
        moved("a beam as thick as", steps(0.4, 8, 0.4)) { $0.beam(125.9, 165.9, tip, thick: $1 / 5) }
        moved("a beam that is a line, as thick as", steps(0.3, 4, 0.3)) { $0.stroke(125.9, tip + 1, 165.9, tip + 1, $1) }
        moved("a short beam that is a line, as long as", steps(1, 8, 0.5)) { $0.beam(125.9, 165.9, tip); $0.stroke(125.9, tip + 5, 125.9 + $1, tip + 5, 2.5) }
        moved("a short beam as long as", steps(1, 8, 0.5)) { $0.beam(125.9, 165.9, tip); $0.beam(125.9, 125.9 + $1, tip + 3.75) }
        for (name, isFilled, isCurved) in [("not filled", false, false), ("with a curve", true, true)] { run.say("a beam \(name): " + read(pair { $0.beam(125.9, 165.9, tip, isFilled: isFilled, isCurved: isCurved) })) }
        run.say("an upright line as thick as a beam: " + read(pair { $0.stroke(140, tip - 5, 140, tip + 5, 2.5) }))
        for levels in 1...4 { for side in [0, 1, 2] { run.say("\(levels) beams, \(["whole", "the last ones short at the left", "the last ones short at the right"][side]): " + read(pair { leaf in for level in 0..<levels { leaf.beam(level > 0 && side == 2 ? 161 : 125.9, level > 0 && side == 1 ? 131 : 165.9, tip + 3.75 * Double(level)) } })) } }
        // Slanted, as a shape and as a line.
        for lean in [-12.0, -6, 6, 12] {
            for isLine in [false, true] {
                run.say("a beam that leans by \(Int(lean))\(isLine ? ", a line" : ""): " + read({
                    var own = half
                    own.note(120, 1, 4, kind: 2); own.note(300, 0, 5)
                    // The shortest stem is as long as any other.
                    let tip = tip - max(0, lean)
                    for (number, x) in [120.0, 150, 180, 210].enumerated() { own.sign(.head(4), x, 0, 5); own.stroke(x + 5.9, own.y(0, 5), x + 5.9, tip + lean * Double(number) / 3) }
                    for level in [0.0, 3.75] { if isLine { own.stroke(125.9, tip + level + 1, 215.9, tip + level + lean + 1, 2.5) } else { own.beam(125.9, 215.9, tip + level, tip + level + lean) } }
                    return own
                }()))
            }
        }
        for isUp in [true, false] {
            for flags in 1...5 { run.say("\(flags) flags \(isUp ? "up" : "down"): " + read(quarters { $0.note(120, 0, 5, up: isUp, flags: flags) })) }
            let x = isUp ? 125.9 : 120.25, end = half.y(0, 5) + (isUp ? -17.5 : 17.5)
            sweep(&run, "a flag \(isUp ? "up" : "down") beside the stem by", steps(-4.1, 4, 0.4)) { by in quarters { $0.note(120, 0, 5, up: isUp); $0.ink.glyphs.append($0.glyph(.flag(1, isUp: isUp), x + by, end)) } }
            sweep(&run, "a flag \(isUp ? "up" : "down") lower by", steps(-30, 30, 1.9)) { by in quarters { $0.note(120, 0, 5, up: isUp); $0.ink.glyphs.append($0.glyph(.flag(1, isUp: isUp), x, end + by)) } }
        }
        each(&run, half, [
            ("a flag and a beam", { $0.note(120, 1, 4, kind: 2); $0.note(120, 0, 5, flags: 2); $0.note(160, 0, 5); $0.note(300, 0, 5); $0.beam(125.9, 165.9, tip) }),
            ("a beam of two voices, one over the other", { leaf in leaf.note(120, 1, 4, kind: 2); for x in [120.0, 160, 300, 340] { leaf.note(x, 0, 3); leaf.note(x, 0, 7, up: false) }; for x in [125.9, 305.9] { leaf.beam(x, x + 40, leaf.y(0, 3) - 17.5); leaf.beam(x - 5.65, x + 34.35, leaf.y(0, 7) + 15) } }),
            ("a beam over both staves", { leaf in for (x, staff) in [(120.0, 0), (160, 1), (300, 0), (340, 1)] { leaf.sign(.head(4), x, staff, staff == 0 ? 7 : 1); let isUp = staff == 1; leaf.stroke(isUp ? x + 5.9 : x + 0.25, leaf.y(staff, staff == 0 ? 7 : 1), isUp ? x + 5.9 : x + 0.25, 140) }; leaf.beam(120.25, 165.9, 139); leaf.beam(300.25, 345.9, 139) }),
            ("small notes under a beam", { leaf in leaf.note(140, 1, 4, kind: 2); leaf.note(140, 0, 5, kind: 2); for x in [118.0, 127] { leaf.note(x, 0, 6, size: 0.6) }; leaf.beam(121.5, 130.5, leaf.y(0, 6) - 17.5, thick: 0.3) }),
            ("a rest under a beam", { leaf in leaf.note(120, 1, 4, kind: 2); for x in [120.0, 200] { leaf.note(x, 0, 5) }; leaf.sign(.rest(8), 160, 0, 4); leaf.note(300, 0, 5, flags: 1); leaf.beam(125.9, 205.9, tip) }),
            ("two beams that share a note", { leaf in leaf.note(120, 1, 4, kind: 2); for x in [120.0, 160, 200, 240] { leaf.note(x, 0, 5) }; leaf.sign(.rest(8), 300, 0, 4); leaf.beam(125.9, 165.9, tip); leaf.beam(165.9, 245.9, tip); leaf.beam(205.9, 245.9, tip + 3.75) })
        ])
    }

    private static func tremolos(_ run: inout WholeRun) {
        struct Both { var kinds = (2, 2), dots = (0, 0), staves = (0, 0), ups = (true, true) as (Bool?, Bool?), strokes = 3, from = 135.0, to = 190.0, lower = 0.0, small = false }
        func page(_ own: Both, time: String = "2/4", _ change: (inout PrintedLines) -> Void = { _ in }) -> PrintedLines {
            var leaf = PrintedLines(time: time)
            leaf.note(120, own.staves.0, 5, kind: own.kinds.0, up: own.ups.0, dots: own.dots.0)
            leaf.note(200, own.staves.1, 5, kind: own.kinds.1, up: own.ups.1, dots: own.dots.1)
            if own.staves == (0, 0) { leaf.note(120, 1, 4, kind: own.kinds.0, up: own.kinds.0 == 1 ? nil : true, dots: own.dots.0) }
            for level in 0..<own.strokes { leaf.beam(own.from, own.to, leaf.y(0, 5) - 12 + own.lower + 3.75 * Double(level)) }
            change(&leaf)
            return leaf
        }
        for (name, change) in [
            ("two halves", { _ in }), ("two wholes", { $0.kinds = (1, 1); $0.ups = (nil, nil); $0.lower = 8 }), ("two quarters", { $0.kinds = (4, 4) }), ("a half and a quarter", { $0.kinds = (2, 4) }), ("dotted ones", { $0.dots = (1, 1) }), ("one dotted", { $0.dots = (1, 0) }), ("in both staves", { $0.staves = (0, 1) }),
            ("one stem down", { $0.ups = (true, false) }), ("both down", { $0.ups = (false, false); $0.lower = 14 }), ("one stroke", { $0.strokes = 1 }), ("two strokes", { $0.strokes = 2 }), ("four strokes", { $0.strokes = 4 }), ("none", { $0.strokes = 0 })
        ] as [(String, (inout Both) -> Void)] {
            var own = Both()
            change(&own)
            for time in ["2/4", "4/4"] { run.say("\(name) in \(time): " + read(page(own, time: time))) }
        }
        sweep(&run, "strokes that begin at", steps(113, 180, 3)) { page(Both(from: $0)) }
        sweep(&run, "strokes that end at", steps(140, 215, 3)) { page(Both(to: $0)) }
        sweep(&run, "strokes lower by", steps(-40, 50, 3)) { page(Both(lower: $0)) }
        for (name, change) in [
            ("a note between them", { $0.note(160, 0, 5) }), ("a note of another voice between them", { $0.note(160, 0, 8, up: false) }), ("a rest between them", { $0.sign(.rest(4), 160, 0, 5) }), ("a small note between them", { $0.note(160, 0, 5, size: 0.6) }),
            ("a note before them", { $0.note(100, 0, 5) }), ("a rest behind them", { $0.sign(.rest(2), 300, 0, 4) }), ("eighths with flags", { leaf in leaf.ink.glyphs.append(leaf.glyph(.flag(1, isUp: true), 125.9, leaf.y(0, 5) - 17.5)); leaf.ink.glyphs.append(leaf.glyph(.flag(1, isUp: true), 205.9, leaf.y(0, 5) - 17.5)) })
        ] as [(String, (inout PrintedLines) -> Void)] { run.say("\(name): " + read(page(Both(), time: "4/4", change))) }
    }
}

extension PdfRunTests {
    private static func triplets(_ run: inout WholeRun) {
        let half = PrintedLines(time: "2/4")
        /// Three eighths under a beam and a quarter, over a half note; the number is what is asked about. The middle of the three is at 154.
        func three(_ base: PrintedLines = PrintedLines(time: "2/4"), beamed: Bool = true, _ change: (inout PrintedLines) -> Void) -> PrintedLines {
            var own = base
            own.note(120, 1, 4, kind: 2)
            for x in [120.0, 150, 180] { own.note(x, 0, 5, flags: beamed ? 0 : 1) }
            own.note(300, 0, 5)
            if beamed { own.beam(125.9, 185.9, own.y(0, 5) - 17.5) }
            change(&own)
            return own
        }
        // Larger than the number of a finger, as it is printed.
        let over = half.y(0, 5) - 20, middle = 150.25, italic = "Edwin-Italic", large = 15.0
        run.say("no number: " + read(three { _ in }))
        for beamed in [true, false] {
            sweep(&run, "a number \(beamed ? "over a beam" : "over flags") beside the middle by", steps(-60, 170, 2.3)) { by in three(beamed: beamed) { $0.word("3", middle + by, over, size: large, font: italic) } }
            sweep(&run, "a number \(beamed ? "over a beam" : "over flags") lower by", steps(-60, 120, 3.1)) { by in three(beamed: beamed) { $0.word("3", middle, over + by, size: large, font: italic) } }
            // With a bracket: a line on each side of the number.
            func bracket(_ leaf: inout PrintedLines, _ from: Double, _ to: Double, lower: Double = 0, lean: Double = 0, width: Double = 0.5, sides: (Bool, Bool) = (true, true), apart: Double = 2) {
                leaf.word("3", middle, over, size: large, font: italic)
                let y = over - 5.25 + lower
                if sides.0 { leaf.stroke(from, y - lean, middle - apart, y, width) }
                if sides.1 { leaf.stroke(middle + 7.5 + apart, y, to, y + lean, width) }
            }
            let name = beamed ? "over a beam" : "over flags"
            sweep(&run, "a bracket \(name) that begins at", steps(100, 146, 2)) { from in three(beamed: beamed) { bracket(&$0, from, 188) } }
            sweep(&run, "a bracket \(name) that ends at", steps(162, 320, 5)) { to in three(beamed: beamed) { bracket(&$0, 120, to) } }
            sweep(&run, "a bracket \(name) lower by", steps(-12, 12, 1.1)) { by in three(beamed: beamed) { bracket(&$0, 120, 188, lower: by) } }
            sweep(&run, "a bracket \(name) as thick as", steps(0.3, 3, 0.3)) { width in three(beamed: beamed) { bracket(&$0, 120, 188, width: width) } }
            sweep(&run, "a bracket \(name) away from the number by", steps(0, 12, 0.9)) { by in three(beamed: beamed) { bracket(&$0, 120, 188, apart: by) } }
            sweep(&run, "a bracket \(name) that leans by", steps(-6, 6, 1.5)) { by in three(beamed: beamed) { bracket(&$0, 120, 188, lean: by) } }
            run.say("a bracket \(name), its left half: " + read(three(beamed: beamed) { bracket(&$0, 120, 188, sides: (true, false)) })); run.say("its right half: " + read(three(beamed: beamed) { bracket(&$0, 120, 188, sides: (false, true)) }))
            run.say("a bracket \(name) in short pieces: " + read(three(beamed: beamed) { leaf in bracket(&leaf, 120, 188); for x in [146.0, 147] { leaf.stroke(x, over - 4.8, x + 1.5, over - 4.8, 0.2) } }))
            run.say("a bracket \(name) over the bar line: " + read(three(beamed: beamed) { bracket(&$0, 120, 420); $0.bar(260) }))
        }
        sweep(&run, "a number as large as", steps(3, 4.8, 0.9) + steps(14.1, 20, 0.5)) { size in three { $0.word("3", 154 - size / 4, over, size: size, font: italic) } }
        for font in ["Edwin-Roman", "EDWIN-ITALIC", "Helvetica-Oblique", "Leland"] { run.say("a number in \(font): " + read(three { $0.word("3", middle, over, size: large, font: font) })) }
        for text in ["3:2", "3:4", "3 ", " 3", "3x", "x", "1", "2", "4", "5", "6", "15", "16", "22", "33", "333", "13:8", "66", "55:4", "3:"] { run.say("the number “\(text)”: " + read(three { $0.word(text, 154 - large / 4 * Double(text.count), over, size: large, font: italic) })) }
        sweep(&run, "a number at the beginning of the line, at", steps(40, 70, 3)) { x in three { $0.word("3", x, over, size: large, font: italic) } }
        sweep(&run, "“33” at", steps(40, 70, 3)) { x in three { $0.word("33", x, over, size: large, font: italic) } }
        for (name, code) in [("its own sign", 0xE883), ("the sign for 2", 0xE882), ("the sign for 9", 0xE889), ("the sign for 1", 0xE881), ("the sign behind them", 0xE88A)] as [(String, UInt32)] { run.say("\(name): " + read(three { $0.sign(.other, middle, 0, -5, text: String(Unicode.Scalar(code)!)) })) }
        run.say("two numbers for the same notes: " + read(three { $0.word("3", middle, over, size: large, font: italic); $0.word("3", middle + 1, over - 16, size: large, font: italic) }))
        run.say("a number in a bar without notes: " + read(three { $0.bar(330); $0.word("3", 400, over, size: large, font: italic) }))
        // So many in the time of so many, in several metres.
        for (time, text, number, rest) in [
            ("2/4", "C5:4t D5:4t E5:4t", nil, "C3:2"), ("2/4", "C5:4t D5:8t E5:4", nil, "C3:2"), ("2/4", "C5:8t D5:4t E5:4", nil, "C3:2"), ("2/4", "r:8t D5:8t E5:8t F5:4", nil, "C3:2"), ("2/4", "C5:8t r:8t E5:8t F5:4", nil, "C3:2"), ("2/4", "C5:16t D5:16t E5:16t F5:8 G5:4", nil, "C3:2"),
            ("4/4", "C5:8s D5:8s E5:8s F5:8s E5:8s D5:8s C5:8s G4:2", nil, "C3:1"), ("3/4", "C5:8t D5:8t E5:8t F5:8t E5:8t D5:8t C5:8t B4:8t A4:8t", nil, "C3:2."),
            ("6/8", "C5:8 D5:8 E5:4.", "2", "C3:2."), ("6/8", "C5:8 D5:8 E5:8 F5:8 E5:4.", "4", "C3:2."), ("4/4", "C5:8 D5:8 E5:8 F5:8 G5:8 G4:2", "5", "C3:1"), ("4/4", "C5:8 D5:8 E5:8 F5:8 G5:8 A5:8 G4:2", "6", "C3:1"), ("3/8", "C5:16 D5:16 E5:16 F5:16 G5:16 A5:16 B5:16 C6:16", "8", "C3:4."),
            ("4/4", "C5:8 D5:8 E5:8 F5:8 G5:8 A5:8 B5:8 C6:8 D6:8", "9", "C3:1"), ("2/4", "C5:16 D5:16 E5:16 F5:16 G5:16 A5:16 B5:16 C6:16 B5:16 A5:16", "10", "C3:2"), ("2/4", "C5:16 D5:16 E5:16 F5:16 G5:16 A5:16 B5:16 C6:16 B5:16 A5:16 G5:16", "11:8", "C3:2")
        ] as [(String, String, String?, String)] {
            for numbers in [true, false] where numbers || number == nil || text.count > 20 {
                let own = PrintedLines.made(right: 800, time: time, [(0, true, text), (1, nil, rest)], beat: 1920, numbers: number == nil && numbers) { leaf, xs in
                    if let number, numbers {
                        let all = text.split(separator: " "), count = all.prefix { $0.contains(":8") || $0.contains(":16") }.count, center = (xs[0][0] + xs[0][count - 1]) / 2 + 3.2, half = large / 4 * Double(number.count)
                        leaf.word(number, center - half, leaf.y(0, -14), size: large, font: italic)
                        leaf.stroke(xs[0][0], leaf.y(0, -16), center - half - 2, leaf.y(0, -16)); leaf.stroke(center + half + 2, leaf.y(0, -16), xs[0][count - 1] + 8, leaf.y(0, -16))
                    }
                }
                run.say("\(time), \(text)\(number.map { ", “\($0)”" } ?? "")\(numbers ? "" : ", without its number"): \(read(own))")
            }
        }
        // Whose number it is: of the nearer hand, and of the voice on its side.
        func both(_ change: (inout PrintedLines) -> Void) -> PrintedLines {
            var own = half
            for staff in 0...1 { for x in [120.0, 150, 180] { own.note(x, staff, 5) }; own.note(300, staff, 5); own.beam(125.9, 185.9, own.y(staff, 5) - 17.5) }
            change(&own)
            return own
        }
        sweep(&run, "three in both hands, one number lower by", steps(-20, 110, 5)) { by in both { $0.word("3", middle, over + by, size: large, font: italic) } }
        run.say("a number for each hand: " + read(both { leaf in for staff in [0.0, 60] { leaf.word("3", middle, over + staff, size: large, font: italic) } }))
        func voices(_ change: (inout PrintedLines) -> Void) -> PrintedLines {
            var own = half
            own.note(120, 1, 4, kind: 2)
            for x in [120.0, 150, 180] { own.note(x, 0, 2) }
            own.note(300, 0, 2); own.beam(125.9, 185.9, own.y(0, 2) - 17.5)
            for x in [120.0, 165] { own.note(x, 0, 8, up: false) }
            own.note(300, 0, 8, up: false); own.beam(120.25, 165.25, own.y(0, 8) + 15)
            change(&own)
            return own
        }
        sweep(&run, "three against two in one hand, a number lower by", steps(-30, 60, 5)) { by in voices { $0.word("3", middle, over + by, size: large, font: italic) } }
        sweep(&run, "three notes, the first two apart by", steps(2.5, 20, 1.3)) { by in var own = half; own.note(150 - by, 1, 4, kind: 2); for x in [150 - by, 150, 180] { own.note(x, 0, 5, flags: 1) }; own.note(300, 0, 5); own.word("3", 164.5 - by / 2, over, size: large, font: italic); return own }
        run.say("small notes among them: " + read(three { $0.note(140, 0, 6, size: 0.6, flags: 1); $0.word("3", middle, over, size: large, font: italic) }))
        run.say("dotted ones among them: " + read({ var own = half; own.note(120, 1, 4, kind: 2); own.note(120, 0, 5, dots: 1); own.note(165, 0, 5, flags: 2); own.note(180, 0, 5, flags: 1); own.note(300, 0, 5); own.word("3", middle, over, size: large, font: italic); return own }()))
        run.say("a triplet beside a longer voice under one beam: " + read(PrintedLines.made(time: "4/4", [(0, true, "C5:8 D5:16t E5:16t F5:16t G5:8 A5:8 C5:2"), (1, nil, "C3:1")], beat: 1920)))
        // Without numbers, where only threes fill the bar.
        for (time, upper, lower) in [
            ("4/4", "C5:8t D5:8t E5:8t F5:8t E5:8t D5:8t C5:8t D5:8t E5:8t F5:8t E5:8t D5:8t", "C3:4 E3:4 G3:4 E3:4"), ("4/4", "C5:2 E5:2", "C3:8t E3:8t G3:8t C3:8t E3:8t G3:8t C3:8t E3:8t G3:8t C3:8t E3:8t G3:8t"), ("2/4", "C5:8t D5:8t E5:8t F5:8 E5:8", "C3:8t E3:8t G3:8t C3:8 E3:8"),
            ("2/4", "r:8t D5:8t E5:8t F5:4", "C3:4 D3:4"), ("2/4", "C5:8t D5:8t r:8t F5:4", "C3:4 D3:4"), ("2/4", "C5:4t D5:8t F5:4", "C3:4 D3:4"), ("2/4", "C5:8. D5:16 E5:8t F5:8t G5:8t", "C3:4 D3:4"), ("4/4", "C5:8s D5:8s E5:8s F5:8s E5:8s D5:8s C5:8s G4:2", "C3:4 D3:4 E3:4 F3:4")
        ] { run.say("\(time), \(upper) over \(lower), without numbers: " + read(PrintedLines.made(right: 900, time: time, [(0, true, upper), (1, false, lower)], numbers: false))) }
    }

    private static func clefsAndOctaves(_ run: inout WholeRun) {
        for name in ["G", "F", "C"] { sweep(&run, "the clef \(name) at", steps(-2, 11, 0.45)) { place in plain(PrintedLines(clefs: "-F")) { $0.sign(.clef(name), 53, 0, place) } } }
        sweep(&run, "a clef between the staves, lower by", steps(0, 60, 4)) { by in plain(PrintedLines(clefs: "")) { $0.ink.glyphs.append($0.glyph(.clef("G"), 53, 110 + by)) } }
        for (name, clefs, tops) in [("no clefs", "--", [100.0, 160]), ("one clef", "G-", [100, 160]), ("the other one", "-F", [100, 160]), ("two treble clefs", "GG", [100, 160]), ("two bass clefs", "FF", [100, 160]), ("one staff without a clef", "-", [100]), ("one staff with a bass clef", "F", [100])] { run.say("\(name): " + read(plain(PrintedLines(tops, clefs: clefs)))) }
        // Another clef in the line: before a note, before the bar line, at the end.
        for staff in 0...1 {
            sweep(&run, "another clef in the \(staff == 0 ? "upper" : "lower") staff at", steps(56, 498, 9)) { x in two { leaf in leaf.note(200, 0, 5, 7, kind: 1, up: nil); leaf.note(200, 1, 5, 7, kind: 1, up: nil); leaf.note(420, 0, 5); leaf.clef(staff == 0 ? "F" : "G", x, staff, size: 0.8) } }
        }
        run.say("two clefs at one place: " + read(two { $0.clef("F", 290, 0, size: 0.8); $0.clef("C", 294, 0, size: 0.8) }))
        run.say("the same clef again: " + read(two { $0.clef("G", 290, 0, size: 0.8) }))
        // Octave lines over six half notes.
        func line(_ base: PrintedLines = PrintedLines(time: "3/1"), _ change: (inout PrintedLines) -> Void) -> PrintedLines {
            var own = base
            for x in stride(from: 120.0, through: 420, by: 60) { for staff in 0...1 { own.note(x, staff, 4, kind: 2) } }
            change(&own)
            return own
        }
        func dashes(_ leaf: inout PrintedLines, _ from: Double, _ to: Double, _ y: Double, apart: Double = 4, width: Double = 0.5) { for x in stride(from: from, to: to, by: 4 + apart) { leaf.stroke(x, y, min(to, x + 4), y, width) } }
        run.say("no octave line: " + read(line { _ in }))
        for (name, count) in [("8", 8), ("15", 15)] { for y in [75.0, 135, 145, 205] { run.say("the sign \(name) at \(Int(y)): " + read(line { $0.ink.glyphs.append($0.glyph(.octave(count), 180, y)); dashes(&$0, 190, 320, y) })) } }
        sweep(&run, "an octave line lower by", steps(-40, 16, 8) + [56, 64, 72, 120, 128]) { by in line { $0.word("8va", 180, 80 + by); dashes(&$0, 200, 320, 78 + by) } }
        sweep(&run, "its dashes lower by", steps(-16, 6, 1.1)) { by in line { $0.word("8va", 180, 80); dashes(&$0, 200, 320, 80 + by) } }
        sweep(&run, "its dashes apart by", steps(2, 22, 1.7)) { by in line { $0.word("8va", 180, 80); dashes(&$0, 197, 320, 78, apart: by) } }
        sweep(&run, "its dashes as thick as", steps(0.3, 3, 0.3)) { width in line { $0.word("8va", 180, 80); dashes(&$0, 200, 320, 78, width: width) } }
        sweep(&run, "an octave line that ends at", steps(186, 450, 8)) { to in line { $0.word("8va", 180, 80); dashes(&$0, 197, to, 78) } }
        sweep(&run, "an octave line that begins at", steps(100, 300, 8)) { from in line { $0.word("8va", from, 80); dashes(&$0, from + 17, 330, 78) } }
        for text in ["8va", "8vb", "15ma", "15mb", "15va", "(8va)", "8va bassa", "8va.", "8va – – –", "8", "8v", "9va", "8va x", "loco"] { for y in [80.0, 205] { run.say("“\(text)” at \(Int(y)): " + read(line { $0.word(text, 180, y); dashes(&$0, 180 + 5 * Double(text.count) + 2, 320, y - 2) })) } }
        sweep(&run, "the sign 8 beside a clef by", steps(-16, 16, 2)) { by in line { $0.ink.glyphs.append($0.glyph(.octave(8), 53 + by, 80)); dashes(&$0, 70, 200, 80) } }
        run.say("a clef under an octave line: " + read(line { $0.word("8va", 180, 80); dashes(&$0, 197, 400, 78); $0.clef("F", 290, 0, size: 0.8) }))
        // Clefs for another octave are not read.
        sweep(&run, "an 8 under the clef at", steps(5, 18, 0.8)) { place in plain { $0.word("8", 54, $0.y(0, place)) } }
        sweep(&run, "an 8 under the clef, beside it by", steps(-10, 18, 2)) { by in plain { $0.word("8", 53 + by, $0.y(0, 11)) } }
        run.say("the same with a 9: " + read(plain { $0.word("9", 54, $0.y(0, 11)) })); run.say("a clef with its 8: " + read(plain { $0.sign(.octaveClef, 53, 0, 6) }))
        sweep(&run, "a clef with its 8, lower by", steps(0, 200, 20)) { by in var own = plain(); own.add(plain(PrintedLines([300, 360], time: nil))); own.ink.glyphs.append(own.glyph(.octaveClef, 53, 115 + by)); return own }
    }

    private static func keysAndMetres(_ run: inout WholeRun) {
        for sharps in -7...7 { run.say("\(sharps) sharps: " + read(plain(PrintedLines(time: nil)) { $0.key(sharps, 68); $0.note(200, 0, 0, 1, 2, 3, 5, 6, kind: 1, up: nil); $0.note(200, 1, 0, 1, 2, 3, 5, 6, kind: 1, up: nil); $0.ink.glyphs.removeAll { $0.sign == .head(1) && $0.x == 120 } })) }
        func key(_ change: (inout PrintedLines) -> Void) -> PrintedLines { two(PrintedLines(time: nil), change) }
        for (name, change) in [
            ("in the upper staff alone", { $0.key(3, 68, staves: [0]) }), ("in the lower staff alone", { $0.key(3, 68, staves: [1]) }), ("otherwise in each staff", { $0.key(3, 68, staves: [0]); $0.key(2, 68, staves: [1]) }), ("sharps and flats", { $0.key(2, 68, staves: [0]); $0.key(-2, 68, staves: [1]) }),
            ("sharps, then flats", { $0.key(2, 68); $0.key(-2, 80) }), ("the sharps in another order", { leaf in for (x, place) in [(68.0, 3.0), (73, 0)] { leaf.sign(.accidental(1), x, 0, place); leaf.sign(.accidental(1), x, 1, place + 2) } }), ("double sharps", { leaf in leaf.sign(.accidental(2), 68, 0, 0); leaf.sign(.accidental(2), 68, 1, 2) }),
            ("naturals and sharps", { leaf in for staff in 0...1 { leaf.sign(.accidental(0), 68, staff, 4); leaf.sign(.accidental(0), 73, staff, 1) }; leaf.key(1, 78) }), ("naturals alone", { leaf in for staff in 0...1 { leaf.sign(.accidental(0), 68, staff, 4) } }), ("eight sharps", { leaf in leaf.key(7, 68); leaf.sign(.accidental(1), 103, 0, 0) }),
            ("far above the staff", { leaf in leaf.sign(.accidental(1), 68, 0, -5) }), ("a tenor clef and two sharps", { leaf in leaf.ink.glyphs.removeAll { $0.sign == .clef("G") }; leaf.sign(.clef("C"), 53, 0, 2); leaf.sign(.accidental(1), 68, 0, 3); leaf.sign(.accidental(1), 73, 0, 6); leaf.key(2, 68, staves: [1]) })
        ] as [(String, (inout PrintedLines) -> Void)] { run.say("the key \(name): " + read(key(change))) }
        sweep(&run, "three sharps apart by", steps(2, 14, 0.7)) { by in key { leaf in for (number, place) in [0.0, 3, -1].enumerated() { for staff in 0...1 { leaf.sign(.accidental(1), 68 + by * Double(number), staff, place + 2 * Double(staff)) } } } }
        sweep(&run, "the key begins behind the clef by", steps(-10, 50, 3)) { by in key { $0.key(2, 53 + by) } }
        sweep(&run, "a sharp before a note of its height by", steps(3, 44, 2)) { by in key { leaf in leaf.sign(.accidental(1), 120 - by, 0, 4); leaf.sign(.accidental(1), 120 - by, 1, 4) } }
        sweep(&run, "a sharp of the key before a note of its height by", steps(3, 44, 2)) { by in two(PrintedLines(time: nil)) { leaf in for staff in 0...1 { leaf.note(120, staff, 2 * staff, kind: 1, up: nil); leaf.sign(.accidental(1), 120 - by, staff, Double(2 * staff)) } } }
        // Another key in the line.
        for (name, change) in [
            ("in both staves", { $0.key(2, 304) }), ("in the upper staff", { $0.key(2, 304, staves: [0]) }), ("naturals before it", { leaf in for staff in 0...1 { leaf.sign(.accidental(0), 304, staff, 1); leaf.sign(.accidental(0), 309, staff, 4) }; leaf.key(1, 314) }), ("naturals alone", { leaf in for staff in 0...1 { leaf.sign(.accidental(0), 304, staff, 4); leaf.sign(.accidental(0), 309, staff, 1) } }),
            ("at the end", { $0.bar(470); $0.key(-3, 474) }), ("before the bar line", { $0.key(2, 270) }), ("the staves apart", { $0.key(2, 304, staves: [0]); $0.key(1, 304, staves: [1]) }), ("with a clef and a metre", { $0.clef("F", 303, 0, size: 0.8); $0.sign(.accidental(-1), 309, 0, 6); $0.key(-1, 309, staves: [1]); $0.metre("3/4", 316) })
        ] as [(String, (inout PrintedLines) -> Void)] { for first in [0, -2] { run.say("another key after \(first), \(name): " + read(two(PrintedLines(time: nil)) { leaf in if first != 0 { leaf.key(first, 68) }; leaf.note(400, 0, 0, 3, 4, 1, kind: 1, up: nil); change(&leaf) })) } }
        sweep(&run, "another key behind the bar line by", steps(0.5, 26, 1.3)) { by in two(PrintedLines(time: nil)) { $0.key(2, 300 + by) } }
        // Metres.
        for time in ["4/4", "3/4", "2/2", "3/2", "6/8", "12/8", "9/16", "C", "cut", "5/4", "7/32", "2/1", "4/3", "0/4", "24/16", "4", "15/8"] {
            for metre in [nil, Sheet.Time(beats: 3, unit: 4)] { run.say("the metre \(time)\(metre == nil ? "" : " after 3/4"): " + read(plain(PrintedLines(time: time)), metre)) }
            run.say("the metre \(time) in the second bar: " + read(two { $0.metre(time, 306) }))
            run.say("the metre \(time) at the end of the line: " + read(two { $0.bar(470); $0.metre(time, 478) }))
        }
        for metre in [nil, Sheet.Time(beats: 3, unit: 4), Sheet.Time(beats: 2, unit: 2)] { run.say("no metre after \(metre.map { "\($0.beats)/\($0.unit)" } ?? "nothing"): " + read(two(PrintedLines(time: nil)), metre)) }
        // A metre for each hand: that of the upper staff is told.
        for (high, low) in [("3/4", "6/8"), ("6/8", "3/4"), ("2/2", "12/8"), ("4/4", "2/4")] {
            run.say("\(high) over \(low): " + read(plain(PrintedLines(time: nil)) { $0.metre(high, 85, staves: [0]); $0.metre(low, 85, staves: [1]) }))
            run.say("\(high) over \(low) in the second bar: " + read(two { $0.metre(high, 306, staves: [0]); $0.metre(low, 306, staves: [1]) }))
        }
        for staff in 0...1 { run.say("a metre in the \(staff == 0 ? "upper" : "lower") staff alone: " + read(plain(PrintedLines(time: nil)) { $0.metre("3/4", 85, staves: [staff]) })) }
        sweep(&run, "the two digits apart by", steps(0, 20, 1.5)) { by in plain(PrintedLines(time: nil)) { leaf in leaf.sign(.digit(3), 85, 0, 2); leaf.ink.glyphs.append(leaf.glyph(.digit(4), 85, leaf.y(0, 2) + by)) } }
        sweep(&run, "the digits lower by", steps(-20, 90, 5)) { by in plain(PrintedLines(time: nil)) { leaf in leaf.ink.glyphs.append(leaf.glyph(.digit(3), 85, 105 + by)); leaf.ink.glyphs.append(leaf.glyph(.digit(4), 85, 115 + by)) } }
        sweep(&run, "digits as large as", steps(0.3, 1.3, 0.08)) { size in plain(PrintedLines(time: nil)) { leaf in leaf.sign(.digit(3), 85, 0, 2, size: size); leaf.sign(.digit(4), 85, 0, 6, size: size) } }
        sweep(&run, "a metre at", steps(52, 160, 9)) { x in plain(PrintedLines(time: nil)) { $0.metre("3/4", x) } }
        sweep(&run, "the sign C lower by", steps(-40, 100, 10)) { by in plain(PrintedLines(time: nil)) { $0.ink.glyphs.append($0.glyph(.common, 85, 110 + by)) } }
        // Signs that are not known, where a metre would stand.
        for (name, sign, text, size) in [("an unknown sign", EngravedSign.other, "\u{E0B0}", 1.0), ("a large letter", nil, "Z", 1), ("a small letter", nil, "Z", 0.4), ("a space", nil, " ", 1), ("an unknown space", .other, " ", 1)] as [(String, EngravedSign?, String, Double)] {
            for (x, place) in [(85.0, 4.0), (85, 12), (40, 4), (200, 4)] { run.say("\(name) at \(Int(x)), \(Int(place)): " + read(plain(PrintedLines(time: nil)) { $0.sign(sign, x, 0, place, size: size, text: text) })) }
            run.say("\(name) after a metre: " + read(plain(PrintedLines(time: nil)) { $0.sign(sign, 85, 0, 4, size: size, text: text) }, Sheet.Time(beats: 3, unit: 4))); run.say("\(name) beside a metre: " + read(plain { $0.sign(sign, 95, 0, 4, size: size, text: text) }))
        }
    }

    private static func sharpsAndFlats(_ run: inout WholeRun) {
        sweep(&run, "a flat before its note by", steps(-2, 32, 1.1)) { by in plain { $0.sign(.accidental(-1), 120 - by, 0, 4) } }
        sweep(&run, "a flat lower than its note by", steps(-3.1, 3, 0.3)) { by in plain { $0.ink.glyphs.append($0.glyph(.accidental(-1), 112, $0.y(0, 4) + by)) } }
        for value in -2...2 { run.say("the sign \(value), held in the bar: " + read(quarters(first: true) { $0.sign(.accidental(value), 202, 0, 5); $0.note(210, 1, 5); $0.note(300, 0, -2); $0.bar(345) })) }
        run.say("a sign in the key of five sharps: " + read(quarters(PrintedLines(time: nil), first: true) { $0.key(5, 67); $0.sign(.accidental(0), 202, 0, 5) }))
        run.say("two signs before one note: " + read(plain { $0.sign(.accidental(0), 106, 0, 4); $0.sign(.accidental(-1), 112, 0, 4) }))
        run.say("one sign before two notes of one height: " + read(quarters { $0.note(120, 0, 5); $0.note(127, 0, 5, up: false); $0.sign(.accidental(1), 112, 0, 5) }))
        sweep(&run, "one sign, the other voice beside by", steps(4, 14, 0.8)) { by in quarters { $0.note(120, 0, 5); $0.note(120 + by, 0, 5, up: false); $0.sign(.accidental(1), 112, 0, 5) } }
        sweep(&run, "a bar line behind the sign by", steps(1, 20, 1.3)) { by in two(line: false) { $0.bar(300); $0.sign(.accidental(-1), 300 - by, 0, 4) } }
        // Ornaments have signs of their own.
        for name in ["turn", "trill-mark", "mordent", "inverted-mordent", "staccato"] { run.say("a flat over the sign \(name): " + read(plain { $0.sign(.mark(name), 120, 0, -5); $0.sign(.accidental(-1), 121, 0, -8) })) }
        sweep(&run, "a flat beside a turn by", steps(-12, 12, 1.5)) { by in plain { $0.sign(.mark("turn"), 120, 0, -5); $0.sign(.accidental(-1), 120 + by, 0, -8) } }
        sweep(&run, "a flat over a turn by", steps(-30, 30, 3)) { by in plain { $0.sign(.mark("turn"), 120, 0, -6); $0.ink.glyphs.append($0.glyph(.accidental(-1), 121, $0.y(0, -6) - by)) } }
        run.say("a flat without a note, behind all notes: " + read(plain { $0.sign(.accidental(-1), 400, 0, 4) })); run.say("a flat in a line without notes: " + read({ var own = PrintedLines(); own.sign(.accidental(-1), 300, 0, 4); return own }()))
        // Signs that are not known.
        for (code, name) in [(0xE264, nil), (0xE265, nil), (0xE269, nil), (0xE26A, nil), (0xE26D, nil), (0xE26E, nil), (0xE2FF, nil), (0xE300, nil), (0x78, "accidentals.M1"), (0x78, "accidentals.leftparen"), (0x78, "scripts.sforzato"), (0xE270, "accidentals.rightparen")] as [(UInt32, String?)] {
            run.say("the unknown sign \(String(code, radix: 16)) \(name ?? "without a name"): " + read(plain { leaf in leaf.sign(.other, 112, 0, 4, text: String(Unicode.Scalar(code)!)); leaf.ink.glyphs[leaf.ink.glyphs.count - 1].name = name }))
        }
        // Each bar begins anew; each hand and each octave has its own.
        run.say("the next bar and the other octave: " + read(PrintedLines.made(right: 900, [(0, nil, "C5:4 C#5:4 C5:4 C6:4 | C5:4 C#5:4 C#5:4 C#6:4 | Cb5:4 C5:4 C#5:4 C#5:4"), (1, nil, "C3:4 C#4:4 C4:4 C#3:4 | C#4:2 C4:2 | C4:1")])))
        for sharps in [-5, -1, 2, 6] { run.say("in the key of \(sharps) sharps: " + read(PrintedLines.made(right: 900, sharps: sharps, [(0, nil, "C5:4 D5:4 E5:4 F5:4 | G5:4 A5:4 B5:4 C6:4 | Bb4:4 A4:4 F#4:4 G4:4"), (1, nil, "C3:2 Bb3:2 | F3:2 B2:2 | E3:1")], from: 120))) }
    }

    private static func timesInABar(_ run: inout WholeRun) {
        // One hand printed beside the other.
        for (name, upper, lower) in [("quarters over quarters", "C5:4 D5:4 E5:4 F5:4", "C3:4 D3:4 E3:4 F3:4"), ("eighths over quarters", "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8", "C3:4 D3:4 E3:4 F3:4"), ("a long note first", "C5:4. D5:8 E5:2", "C3:8 D3:8 E3:8 F3:8 G3:4 F3:4"), ("sixteenths", "C5:16 D5:16 E5:16 F5:16 G5:4 C5:2", "C3:8 G3:8 C3:4 G2:2"), ("rests", "r:8 D5:8 r:4 E5:4 r:4", "C3:4 r:8 D3:8 r:2")] {
            for right in [500.0, 330] { sweep(&run, "\(name)\(right < 400 ? ", close" : ""), the lower hand beside by", steps(-14, 14, 1)) { by in PrintedLines.made(right: right, [(0, nil, upper), (1, nil, lower)], shift: by) } }
        }
        for right in steps(180, 420, 20) { run.say("as wide as \(Int(right)): " + read(PrintedLines.made(right: right, [(0, true, "C5:8 D5:8 E5:16 F5:16 G5:8 F5:4 E5:4"), (0, false, "E4:4 G4:4 F4:2"), (1, nil, "C3:4 G3:8 E3:8 C3:2")]))) }
        // Shorter and longer bars, with a metre and without.
        for (upper, lower) in [("C5:4", "C3:4"), ("C5:2.", "C3:2."), ("C5:4 D5:4", "C3:4"), ("C5:4", "C3:2"), ("C5:1 D5:4", "C3:1 D3:4"), ("C5:1 D5:4", "C3:1"), ("C5:8", "r:8"), ("C5:4 D5:4 E5:4", "C3:1"), ("C5:2", "r:4 C3:4"), ("C5:4. D5:8 E5:8", "C3:2"), ("C5:8 D5:8 E5:8", "C3:4."), ("C5:4", ""), ("", "C3:2")] {
            for (time, metre) in [("4/4", nil), (nil, nil), (nil, Sheet.Time()), ("3/4", nil)] as [(String?, Sheet.Time?)] { run.say("\(upper.isEmpty ? "nothing" : upper) over \(lower.isEmpty ? "nothing" : lower) in \(time ?? (metre == nil ? "no metre" : "the metre from before")): " + read(PrintedLines.made(time: time, [(0, nil, upper), (1, nil, lower)].filter { !$0.2.isEmpty }), metre)) }
        }
        for (upper, second, lower) in [("C5:4 D5:4 E5:4 F5:4", "E4:2 F4:4", "C3:1"), ("C5:4 D5:4 E5:4 F5:4", "E4:2. F4:2", "C3:1"), ("C5:2 D5:2", "r:4 E4:4 r:4 F4:4", "C3:1"), ("C5:8 D5:8 E5:8", "E4:4.", "C3:4."), ("C5:2", "E4:4", "C3:2"), ("C5:2. D5:4", "E4:4 F4:2 G4:4", "C3:2 D3:2")] {
            for time in ["4/4", "3/8"] { run.say("\(upper) over \(second) over \(lower) in \(time): " + read(PrintedLines.made(time: time, [(0, true, upper), (0, false, second), (1, nil, lower)]))) }
        }
        // Rests of whole bars, also in long bars.
        for time in ["4/4", "3/4", "6/4", "3/1", "2/4"] {
            if ["6/4", "3/1"].contains(time) { run.say("rests of the bar in \(time): " + read({ var own = PrintedLines(time: time); for staff in 0...1 { own.sign(.rest(1), 270, staff, 2) }; return own }())) }
            run.say("a rest of the bar over a note in \(time): " + read(plain(PrintedLines(time: time)) { $0.ink.glyphs.removeAll { $0.sign == .head(1) && $0.y < 130 }; $0.sign(.rest(1), 270, 0, 2) }))
            sweep(&run, "a whole rest beside a whole note in \(time) by", steps(-11, 12, 1.9)) { by in var own = PrintedLines(time: time); own.note(120, 1, 4, kind: 1, up: nil); own.sign(.rest(1), 120 + by, 0, 2); own.note(300, 0, 4, kind: 2); own.note(300, 1, 4, kind: 2); return own }
        }
        // Small notes: before a note, at the end of a bar, two of them, one before the first column.
        for (name, notes) in [("one", "C5:4 D5:8g E5:4 F5:4 G5:4"), ("two", "C5:4 D5:16g E5:16g F5:4 G5:4 A5:4"), ("at the beginning", "D5:8g C5:4 E5:4 F5:4 G5:4"), ("at the end", "C5:4 E5:4 F5:4 G5:4 A5:8g")] { run.say("small notes, \(name): " + read(PrintedLines.made([(0, nil, notes), (1, nil, "C3:1")]))) }
        // Notes of one hand that stand close beside each other.
        for kinds in [(4, 4), (1, 1), (2, 4)] { sweep(&run, "two notes \(kinds) of one hand apart by", steps(kinds.1 == 4 ? 6 : 1, 20, 1)) { by in var own = PrintedLines(); own.note(120, 1, 4, kind: 1, up: nil); own.note(120, 0, 5, kind: kinds.0, up: kinds.0 == 1 ? nil : true); own.note(120 + by, 0, 3, kind: kinds.1, up: kinds.1 == 1 ? nil : true); return own } }
        sweep(&run, "a rest beside a note of the other voice by", steps(0, 20, 1)) { by in var own = PrintedLines(time: "2/4"); own.note(120, 1, 4, kind: 2); own.note(120, 0, 2, kind: 2); own.sign(.rest(4), 120 + by, 0, 8); own.note(300, 0, 8, up: false); return own }
        for shift in steps(-8, 8, 2) { run.say("three against two, beside by \(Int(shift)): " + read(PrintedLines.made(right: 330, time: "2/4", [(0, true, "C5:8t D5:8t E5:8t F5:8t E5:8t D5:8t"), (1, false, "C3:8 D3:8 E3:8 F3:8")], shift: shift, numbers: shift != 0))) }
    }

    // MARK: Curves

    private static func ties(_ run: inout WholeRun) {
        /// Two half notes of one height over a whole note.
        func pair(_ base: PrintedLines = PrintedLines(), places: (Int, Int) = (5, 5), ups: (Bool, Bool) = (true, true), _ change: (inout PrintedLines) -> Void) -> PrintedLines { var own = base; own.note(120, 1, 4, kind: 1, up: nil); own.note(120, 0, places.0, kind: 2, up: ups.0); own.note(300, 0, places.1, kind: 2, up: ups.1); change(&own); return own }
        let low = PrintedLines().y(0, 5) + 4
        for font in ["Leland", "Emmentaler-20"] {
            let base = PrintedLines(font: font), name = font == "Leland" ? "" : ", LilyPond"
            sweep(&run, "a curve\(name) that begins beside the note by", steps(-10, 20, 0.9)) { by in pair(base) { $0.curve(120 + by, low, 299, low, high: -3) } }
            sweep(&run, "a curve\(name) that ends beside the note by", steps(-20, 12, 0.9)) { by in pair(base) { $0.curve(126.5, low, 300 + by, low, high: -3) } }
            sweep(&run, "a curve\(name) lower by", steps(-30, 26, 1.1)) { by in pair(base) { $0.curve(126.5, low - 4 + by, 299, low - 4 + by, high: by < 0 ? 3 : -3) } }
            sweep(&run, "a curve\(name) that ends lower by", steps(-9, 9, 0.9)) { by in pair(base) { $0.curve(126.5, low, 299, low + by, high: -3) } }
            sweep(&run, "a curve\(name) to the end of the line, to", steps(304, 502, 6)) { to in pair(base) { $0.curve(306.5, low, to, low, high: -3) } }
            sweep(&run, "a curve\(name) from the line before, from", steps(60, 124, 3)) { from in pair(base) { $0.curve(from, low, 119, low, high: -3) } }
            run.say("the whole chord\(name): " + read(pair(base) { leaf in for x in [120.0, 300] { leaf.note(x, 0, 1, 3, kind: 2) }; for place in [1.0, 3, 5] { leaf.curve(126.5, leaf.y(0, place) - 2, 299, leaf.y(0, place) - 2, high: 3) } }))
            run.say("the whole chord\(name), to the end of the line: " + read(pair(base) { leaf in for x in [120.0, 300] { leaf.note(x, 0, 1, 3, kind: 2) }; for place in [1.0, 3, 5] { leaf.curve(306.5, leaf.y(0, place) - 2, 499, leaf.y(0, place) - 2, high: 3) } }))
        }
        for places in [(5, 4), (5, 12), (4, 5)] { run.say("between places \(places): " + read(pair(places: places) { $0.curve(126.5, $0.y(0, Double(places.0)) + 4, 299, $0.y(0, Double(places.1)) + 4, high: -3) })) }
        // Shapes of the curve.
        sweep(&run, "a curve as high as", steps(-4, 4, 0.5)) { high in pair { $0.curve(126.5, low, 299, low, high: high) } }
        sweep(&run, "a short curve, as long as", steps(1, 24, 1.5)) { long in var own = PrintedLines(time: nil); own.note(120, 0, 5); own.note(138, 0, 5); own.curve(132 - long / 2, low, 132 + long / 2, low, high: -3); return own }
        for (name, all) in [("a line alone", [false]), ("a line and an area", [false, true]), ("an area and its edge", [true, false]), ("two areas", [true, true])] { run.say("\(name): " + read(pair { leaf in for isFilled in all { leaf.curve(126.5, low, 299, low, high: -3, isFilled: isFilled) } })) }
        for (name, by) in [("a line near an area", 0.2), ("a line farther from it", 0.5)] { run.say("\(name): " + read(pair { $0.curve(126.5, low, 299, low, high: -3); $0.curve(126.5 + by, low + by, 299, low, high: -3, isFilled: false) })) }
        run.say("three points: " + read(pair { $0.ink.shapes.append(.init(points: [CGPoint(x: 126.5, y: low), CGPoint(x: 200, y: low + 3), CGPoint(x: 299, y: low)], isCurved: true, isFilled: true)) })); run.say("higher than wide: " + read(pair { $0.ink.shapes.append(.init(points: [CGPoint(x: 126, y: 60), CGPoint(x: 130, y: 90), CGPoint(x: 134, y: 100), CGPoint(x: 136, y: 130)], isCurved: true, isFilled: true)) }))
        // Which of two notes: the upper voice has its ties above, the lower one below.
        for isUp in [true, false] { for ups in [(true, true), (false, false), (true, false)] { run.say("a curve \(isUp ? "above" : "below"), stems \(ups): " + read(pair(places: (4, 4), ups: ups) { leaf in let y = leaf.y(0, 4) + (isUp ? -3 : 3); leaf.curve(126.5, y, 299, y, high: isUp ? 3 : -3) })) } }
        run.say("two voices a third apart: " + read({ var own = PrintedLines(); own.note(120, 1, 4, kind: 1, up: nil); for x in [120.0, 300] { own.note(x, 0, 3, kind: 2); own.note(x, 0, 5, kind: 2, up: false) }; for (place, high) in [(3.0, 3.0), (5, -3)] { own.curve(126.5, own.y(0, place) - high, 299, own.y(0, place) - high, high: high) }; return own }()))
        // A sharp goes on over the tie, over the bar line too, but not where the next note has its own sign.
        for (name, signs) in [("a sharp before the first", [1]), ("a natural before the second", [1, 0]), ("none", [])] as [(String, [Int])] {
            run.say("over the bar line, \(name): " + read(two { leaf in for x in [200.0, 420] { leaf.note(x, 0, 2, kind: 1, up: nil) }; for (number, value) in signs.enumerated() { leaf.sign(.accidental(value), number == 0 ? 112 : 322, 0, 4) }; leaf.ink.glyphs.removeAll { $0.sign == .head(1) && ($0.x == 200 || $0.x == 420) }; leaf.curve(126.5, 113, 329, 113, high: -3) }))
        }
        run.say("one tie after the other, drawn from the end: " + read(PrintedLines.made(right: 900, [(0, true, "C#5:4~ C#5:4 D5:2 | F#5:2 C#5:2~ | C#5:1~ | C#5:1"), (1, nil, "C3:1 | C3:1~ | C3:2~ C3:2 | C3:1")])))
        // From a small note to the one that follows it.
        sweep(&run, "from a small note, the curve lower by", steps(-9, 9, 0.9)) { by in pair { $0.note(108, 0, 5, size: 0.6, flags: 1); $0.curve(112, low - 4 + by, 120, low - 4 + by, high: -2) } }
        sweep(&run, "from a small note, its end lower by", steps(-1, 1, 0.1)) { by in pair { $0.note(108, 0, 5, size: 0.6, flags: 1); $0.curve(112, low, 120, low + by, high: -2) } }
        for place in [1, 3, 5, 7] { sweep(&run, "a small note at \(place) between two, the curve from", steps(282, 288, 2)) { from in pair { $0.note(286, 0, place, size: 0.6, flags: 1); $0.curve(from, $0.y(0, Double(place)) + 4, 301, low, high: -2) } } }
        run.say("a small note between, the curve over it: " + read(pair { $0.note(286, 0, 5, size: 0.6, flags: 1); $0.curve(126.5, low, 299, low, high: -3) }))
    }

    private static func slurs(_ run: inout WholeRun) {
        /// Four quarters, each of another height.
        func line(low isLow: Bool = false, _ change: (inout PrintedLines) -> Void) -> PrintedLines { var own = PrintedLines(); left(&own, isLow); for (x, place) in zip([120.0, 210, 300, 390], [5, 4, 3, 2]) { own.note(x, 0, place) }; change(&own); return own }
        /// A whole note, or quarters, so that a slur near them has a note at each end.
        func left(_ own: inout PrintedLines, _ isLow: Bool) { if isLow { for x in [120.0, 210, 300, 390] { own.note(x, 1, 4) } } else { own.note(120, 1, 4, kind: 1, up: nil) } }
        sweep(&run, "a slur that begins beside its note by", steps(-40, 60, 4)) { by in line { $0.curve(123.5 + by, 120, 393.5, 114, high: -5) } }
        sweep(&run, "a slur that ends beside its note by", steps(-60, 90, 4)) { by in line { $0.curve(123.5, 120, 393.5 + by, 114, high: -5) } }
        sweep(&run, "a slur lower by", steps(-60, 120, 7)) { by in line(low: true) { $0.curve(123.5, 120 + by, 393.5, 114 + by, high: by < 0 ? 5 : -5) } }
        for (from, to) in [(0, 1), (1, 3), (0, 0), (2, 2), (3, 1)] { run.say("from \(from) to \(to): " + read(line { let x = { (bar: Int) in 123.5 + 90 * Double(bar) }; $0.curve(x(from), 119, x(to), 119, high: -4) })) }
        // Two voices and chords: the nearer one, its stem too.
        func voices(_ change: (inout PrintedLines) -> Void) -> PrintedLines { var own = PrintedLines(); left(&own, true); for x in [120.0, 210, 300, 390] { own.note(x, 0, 1, 3); own.note(x, 0, 7, 9, up: false) }; change(&own); return own }
        sweep(&run, "two voices, a slur lower by", steps(-20, 80, 5)) { by in voices { $0.curve(123.5, 90 + by, 393.5, 92 + by, high: 4) } }
        each(&run, line { _ in }, [
            ("one in the other", { $0.curve(123.5, 120, 393.5, 114, high: -6); $0.curve(123.5, 118, 213.5, 116, high: -3) }), ("one after the other", { $0.curve(123.5, 120, 213.5, 117, high: -4); $0.curve(213.5, 119, 393.5, 114, high: -4) }),
            ("without notes", { $0.curve(430, 40, 470, 40, high: -4) }), ("far above all", { $0.curve(160, 20, 250, 20, high: -4) }), ("to the end of the line", { $0.curve(303.5, 116, 499, 116, high: -4) }), ("from the beginning of the line", { $0.curve(95, 120, 213.5, 117, high: -4) }), ("over the whole line", { $0.curve(95, 120, 499, 120, high: -4) }),
            ("from a small note", { $0.note(108, 0, 6, size: 0.6, flags: 1); $0.curve(110, 119, 122, 117, high: -2) }), ("between the hands", { $0.note(390, 1, 2); $0.curve(123.5, 120, 393.5, 158, high: 4) })
        ])
        // A curve that is hardly wider than a dot is none; the edge of an area is not a second slur.
        sweep(&run, "a level curve as wide as", steps(1, 8, 0.3)) { wide in line { $0.curve(250, 110, 250 + wide, 110, high: -0.3) } }
        sweep(&run, "a curve 3 points high, as wide as", steps(2.6, 6, 0.3)) { wide in line { $0.curve(250, 110, 250 + wide, 110, high: -3) } }
        for (name, all) in [("an area alone", [(true, 0.0)]), ("its edge alone", [(false, 0)]), ("an area and its edge", [(true, 0), (false, 0)]), ("the edge first", [(false, 0), (true, 0)]), ("an edge 0.2 beside", [(true, 0), (false, 0.2)]), ("an edge 0.5 beside", [(true, 0), (false, 0.5)]), ("two edges", [(false, 0), (false, 0)]), ("two edges, one beside the other", [(false, 0), (false, 0.2)]), ("two areas", [(true, 0), (true, 0.2)])] as [(String, [(Bool, Double)])] {
            run.say("a slur, \(name): " + read(line { leaf in for (isFilled, by) in all { leaf.curve(123.5 + by, 120, 393.5, 114, high: -5, isFilled: isFilled) } }))
            run.say("a slur, \(name), lower: " + read(line { leaf in for (isFilled, by) in all { leaf.curve(123.5, 120 + by, 393.5, 114, high: -5, isFilled: isFilled) } }))
        }
        for ups in [(true, true), (false, false)] { run.say("a slur between notes of one height, stems \(ups): " + read({ var own = PrintedLines(); own.note(120, 1, 4, kind: 1, up: nil); own.note(120, 0, 5, kind: 2, up: ups.0); own.note(300, 0, 5, kind: 2, up: ups.1); own.curve(123.5, 117, 303.5, 117, high: -4); return own }())) }
    }
}

extension PdfRunTests {
    // MARK: Fingers, marks, pedals

    private static func fingers(_ run: inout WholeRun) {
        /// A chord of three for the right hand and one of two for the left hand, held for the bar.
        func chords(_ change: (inout PrintedLines) -> Void) -> PrintedLines { var own = PrintedLines(time: "2/4"); own.note(120, 0, 1, 3, 5, kind: 2); own.note(120, 1, 3, 7, kind: 2, up: false); change(&own); return own }
        for text in ["3", "4-5", "4–5"] { sweep(&run, "the finger \(text) lower by", steps(-30, 130, 3)) { by in chords { $0.word(text, 123.5 - 2 * Double(text.count), 70 + by, size: 8) } } }
        sweep(&run, "a finger beside the note by", steps(-20, 24, 1.5)) { by in chords { $0.word("3", 121 + by, 76, size: 8) } }
        sweep(&run, "a finger as large as", steps(3, 17, 0.7)) { size in chords { $0.word("3", 121, 78, size: size) } }
        for text in ["1", "5", "6", "0", "12", "3a", "-", "4-", "4-5-4", "2‐3", "a", "1 2"] { run.say("the finger “\(text)”: " + read(chords { $0.word(text, 121, 78, size: 8) })) }
        // Above each other, as the notes are; more of them than notes.
        for count in 1...5 {
            for (name, y, way) in [("above", 78.0, -8.0), ("below", 192, 8), ("between the hands, near the upper one", 125, 6), ("between the hands, near the lower one", 156, -6)] {
                run.say("\(count) fingers \(name): " + read(chords { leaf in for number in 0..<count { leaf.word("\(number + 1)", 121, y + way * Double(number), size: 8) } }))
            }
        }
        sweep(&run, "two fingers beside each other by", steps(1, 9, 0.5)) { by in chords { $0.word("3", 121, 78, size: 8); $0.word("4", 121 + by, 78, size: 8) } }
        sweep(&run, "a word beside a finger by", steps(-50, 40, 3)) { by in chords { $0.word("3", 121, 78, size: 8); $0.word("dolce", 121 + by, 78, size: 8) } }
        sweep(&run, "a word lower than a finger by", steps(-9, 9, 0.9)) { by in chords { $0.word("3", 121, 78, size: 8); $0.word("dolce", 130, 78 + by, size: 8) } }
        sweep(&run, "a finger between the hands, the lower hand's note at", steps(-10, 8, 2)) { place in var own = PrintedLines(time: "2/4"); own.note(120, 0, 5, kind: 2); own.note(120, 1, Int(place), kind: 2); own.word("3", 121, 142, size: 8); return own }
        for ups in [(true, true), (false, true), (true, false), (false, false)] { sweep(&run, "a finger between the hands, stems \(ups), lower by", steps(0, 30, 3)) { by in var own = PrintedLines(time: "2/4"); own.note(120, 0, 7, kind: 2, up: ups.0); own.note(120, 1, 1, kind: 2, up: ups.1); own.word("3", 121, 128 + by, size: 8); return own } }
        for staff in 0...1 { run.say("a finger between the hands, notes in staff \(staff) alone: " + read({ var own = PrintedLines(time: "2/4"); own.note(120, staff, 5, kind: 2); own.sign(.rest(2), 120, 1 - staff, 4); own.word("3", 121, 142, size: 8); return own }())) }
        run.say("one staff, below it: " + read({ var own = PrintedLines([100], clefs: "G", time: "2/4"); own.note(120, 0, 5, kind: 2); own.word("3", 121, 140, size: 8); own.word("4", 121, 80, size: 8); return own }()))
        // A chord that goes over both staves has its fingers in one pile.
        for (name, y, way) in [("above", 78.0, -8.0), ("below", 192, 8)] { run.say("four fingers \(name) for both staves: " + read(chords { leaf in for number in 0..<4 { leaf.word("\(number + 1)", 121, y + way * Double(number), size: 8) } })) }
        run.say("with the digits of the font for notes: " + read(chords { $0.sign(.digit(3), 121, 0, -5, size: 0.5) })); run.say("fingers one after the other: " + read({ var leaf = PrintedLines(); for (number, x) in [120.0, 210, 300, 390].enumerated() { leaf.note(x, 0, 5); leaf.note(x, 1, 4); leaf.word("\(number + 1)", x + 1, 76, size: 8); leaf.word("\(5 - number)", x + 1, 195, size: 8) }; return leaf }()))
        run.say("a note of both voices has its finger once: " + read({ var own = PrintedLines(time: "2/4"); own.note(120, 1, 4, kind: 2); own.note(120, 0, 4, kind: 2); own.stroke(120.25, 110, 120.25, 127.5); own.word("3", 121, 78, size: 8); return own }()))
        run.say("no notes near: " + read(chords { $0.word("3", 300, 78, size: 8) }))
    }

    private static func marksAndPedals(_ run: inout WholeRun) {
        for sign in [EngravedSign.fermata(isAbove: true), .fermata(isAbove: false), .mark("staccato"), .mark("accent"), .mark("tenuto"), .mark("turn")] {
            sweep(&run, "\(sign) beside the first note by", steps(-25, 115, 5)) { by in quarters(first: true) { $0.sign(sign, 120 + by, 0, -3) } }
            sweep(&run, "\(sign) lower by", steps(-20, 130, 6)) { by in quarters(first: true) { $0.ink.glyphs.append($0.glyph(sign, 120, 80 + by)) } }
            // Two voices: the one on its side.
            for place in [-3.0, 3, 12] { run.say("\(sign) at \(Int(place)), two voices: " + read({ var own = PrintedLines(time: "2/4"); own.note(120, 1, 4, kind: 2); own.note(120, 0, 2, kind: 2); own.note(122, 0, 7, kind: 2, up: false); own.sign(sign, 121, 0, place); return own }())) }
            sweep(&run, "\(sign) between a note and a rest, at", steps(150, 186, 3)) { x in var own = PrintedLines(time: "2/4"); own.note(150, 1, 4, kind: 2); own.note(150, 0, 5); own.sign(.rest(4), 182, 0, 4); own.sign(sign, x, 0, -3); return own }
        }
        run.say("over a small note: " + read(quarters(first: true) { $0.note(108, 0, 5, size: 0.6, flags: 1); $0.sign(.mark("staccato"), 108, 0, -3) }))
        run.say("a mark without notes: " + read({ var own = PrintedLines(); own.note(120, 1, 4, kind: 1, up: nil); own.sign(.mark("staccato"), 120, 0, -3); return own }()))
        // Pedals, in two bars.
        for isDown in [true, false] {
            sweep(&run, "the pedal \(isDown ? "down" : "up") at", steps(35, 520, 10)) { x in two { $0.note(200, 0, 5, kind: 2); $0.ink.glyphs.append($0.glyph(.pedal(isDown: isDown), x, 200)) } }
            sweep(&run, "the pedal \(isDown ? "down" : "up") lower by", steps(-60, 90, 15)) { by in two { $0.ink.glyphs.append($0.glyph(.pedal(isDown: isDown), 200, 180 + by)) } }
        }
        run.say("down and up in one bar: " + read(quarters(first: true) { leaf in for (x, isDown) in [(120.0, true), (200, false), (212, true), (380, false)] { leaf.ink.glyphs.append(leaf.glyph(.pedal(isDown: isDown), x, 200)) } }))
    }

    // MARK: Several lines

    private static func linesBelowEachOther(_ run: inout WholeRun) {
        /// Two lines of two bars, 120 points between them.
        func both(_ second: PrintedLines = PrintedLines([300, 360], time: nil), _ change: (inout PrintedLines) -> Void = { _ in }) -> PrintedLines { var own = two(); change(&own); own.add(two(second)); return own }
        // What stands between them belongs to the nearer one; each thing here stands under or over a note of both.
        for (name, draw) in [
            ("a fermata", { $0.glyph(.fermata(isAbove: true), 120, $1) }), ("a dot", { $0.glyph(.mark("staccato"), 120, $1) }), ("a rest", { $0.glyph(.rest(4), 200, $1) }), ("a pedal", { $0.glyph(.pedal(isDown: true), 120, $1) }), ("a clef", { $0.glyph(.clef("C"), 280, $1) }),
            ("a flat", { $0.glyph(.accidental(-1), 112, $1) }), ("a turn", { $0.glyph(.mark("turn"), 120, $1) }), ("an unknown flat", { var own = $0.glyph(.other, 112, $1); own.text = "\u{E270}"; return own }), ("a clef with an 8", { $0.glyph(.octaveClef, 53, $1) }),
            ("the sign C", { $0.glyph(.common, 314, $1) }), ("a small digit", { var own = $0.glyph(.digit(3), 121, $1); own.size = 9; return own }), ("the sign for three", { var own = $0.glyph(.other, 150, $1); own.text = "\u{E883}"; return own })
        ] as [(String, (PrintedLines, Double) -> EngravedInk.Glyph)] { sweep(&run, "\(name) at the height", steps(176, 306, 6.5)) { y in both { $0.ink.glyphs.append(draw($0, y)) } } }
        for (name, text, x, font) in [("a finger", "3", 121.0, "Edwin-Roman"), ("a number", "3", 150, "Edwin-Italic")] { sweep(&run, "\(name) at the height", steps(176, 306, 6.5)) { y in both { $0.word(text, x, y, size: 8, font: font) } } }
        // Clear of the staves: a line of a staff is no dash.
        sweep(&run, "the sign 8 at the height", steps(195.5, 293, 6.5)) { y in both { $0.ink.glyphs.append($0.glyph(.octave(8), 180, y)); $0.stroke(190, y, 320, y) } }
        sweep(&run, "“8va” at the height", steps(195.5, 293, 6.5)) { y in both { $0.word("8va", 180, y, size: 8); $0.stroke(196, y - 2, 320, y - 2) } }
        sweep(&run, "a curve at the height", steps(176, 306, 6.5)) { y in both { $0.curve(123.5, y, 333.5, y, high: -4) } }
        sweep(&run, "a sharp between the staves at", steps(128, 160, 2)) { y in both { $0.ink.glyphs.append($0.glyph(.accidental(1), 112, y)) } }
        // Notes far from their staff, with their ledger lines.
        for staff in [1, 2] { sweep(&run, "a note between the lines, ledger lines of \(staff == 1 ? "the upper one" : "the lower one"), at", steps(9, 47, 1)) { place in both { leaf in
            let y = leaf.y(1, place)
            leaf.ink.glyphs.append(leaf.glyph(.head(1), 200, y)); leaf.ink.glyphs.append(leaf.glyph(.accidental(-1), 191.5, y))
            for line in stride(from: staff == 1 ? 10.0 : 46, through: place, by: staff == 1 ? 2 : -2) { leaf.stroke(198, leaf.y(1, line), 208, leaf.y(1, line)) }
        } } }
        sweep(&run, "the second line lower by", steps(40, 200, 10)) { by in both(PrintedLines([180 + by, 240 + by], time: nil)) }
        // What holds from the line before.
        for (name, second) in [("the same metre", PrintedLines([300, 360])), ("another metre", PrintedLines([300, 360], time: "2/2")), ("a longer one", PrintedLines([300, 360], time: "3/2")), ("other clefs", PrintedLines([300, 360], clefs: "FF", time: nil)), ("three staves", PrintedLines([300, 360, 420], clefs: "GGF", time: nil)), ("one staff", PrintedLines([300], clefs: "G", time: nil))] { run.say("the second line with \(name): " + read(both(second))) }
        for keys in [(2, 2), (2, 0), (0, -1), (2, -3)] { run.say("keys \(keys): " + read({ var own = two { $0.key(keys.0, 66) }; own.add(two(PrintedLines([300, 360], time: nil)) { $0.key(keys.1, 66) }); return own }())) }
        run.say("a clef that changed in the first line: " + read(both { $0.clef("F", 290, 0, size: 0.8) })); run.say("and is written again: " + read(both(PrintedLines([300, 360], clefs: "FF", time: nil)) { $0.clef("F", 290, 0, size: 0.8) }))
        run.say("the first line ends the piece: " + read(both { $0.free(500); $0.bar(497); $0.bar(500, width: 3) })); run.say("with a repeat: " + read(both { $0.free(500); $0.bar(497); $0.bar(500, width: 3); $0.repeats(490) }))
        // Ties over the end of the line: how far each half is on its head, and the signs before the notes.
        func over(_ out: Double?, _ comes: Double?, sign: Int? = 1, places: (Int, Int) = (4, 4), next: Int? = nil) -> PrintedLines {
            var own = two(), below = PrintedLines([300, 360], time: nil)
            own.ink.glyphs.removeAll { $0.sign == .head(1) && $0.x == 330 && $0.y < 130 }
            own.note(330, 0, places.0, kind: 1, up: nil)
            if let sign { own.sign(.accidental(sign), 322, 0, Double(places.0)) }
            below.note(120, 1, 4, kind: 1, up: nil); below.note(120, 0, places.1, kind: 1, up: nil)
            if let next { below.sign(.accidental(next), 112, 0, Double(places.1)) }
            if let out { own.curve(330 + out, own.y(0, Double(places.0)) + 4, 499, own.y(0, Double(places.0)) + 4, high: -3) }
            if let comes { below.curve(106, below.y(0, Double(places.1)) + 4, 120 + comes, below.y(0, Double(places.1)) + 4, high: -3) }
            own.add(below)
            return own
        }
        for places in [(4, 4), (4, 3)] { for next in [nil, 0] as [Int?] { for halves in [(6.5, -1.0), (6.5, nil), (nil, -1), (nil, nil), (3, 3), (nil, 4)] as [(Double?, Double?)] where places.0 != places.1 || halves.0 != 3 { run.say("a tie over the end, halves \(halves.0.map { "\($0)" } ?? "none") and \(halves.1.map { "\($0)" } ?? "none"), places \(places)\(next == nil ? "" : ", a natural before the next"): " + read(over(halves.0, halves.1, places: places, next: next))) } } }
        sweep(&run, "the second half ends on its head by", steps(-4, 9, 0.7)) { comes in over(5, comes) }
        sweep(&run, "the first half begins on its head by", steps(-3, 12, 0.7)) { out in over(out, 2) }
        run.say("a flat over two lines: " + read({ var own = over(6.5, -1, sign: -1); var third = PrintedLines([500, 560], time: nil); for staff in 0...1 { third.note(120, staff, 4, kind: 1, up: nil) }; third.curve(106, third.y(0, 4) + 4, 119, third.y(0, 4) + 4, high: -3); own.curve(126.5, 314, 499, 314, high: -3); own.add(third); return own }()))
        // A slur from the middle of one line to the middle of the next: no end of it could be a tie's.
        for ups in [(true, true), (false, false), (true, false)] { run.say("a slur over the end, above the notes \(ups): " + read({
            var own = two(), below = two(PrintedLines([300, 360], time: nil))
            own.curve(123.5, ups.0 ? 104 : 116, 499, ups.0 ? 104 : 116, high: ups.0 ? 3 : -3)
            below.curve(95, ups.1 ? 304 : 316, 333.5, ups.1 ? 304 : 316, high: ups.1 ? 3 : -3)
            own.add(below)
            return own
        }())) }
        // In the places of its page, as a doubtful piece keeps them.
        let page = EngravedPage(both().ink)
        run.say("with their places: " + EngravedPage.sheet(page.systems, keepsPlaces: true).bars.map { bar in bar.voices.map { $0.events.map { $0.spot.map { "\(figure($0.x)),\(figure($0.y))" } ?? "-" }.joined(separator: " ") }.joined(separator: " / ") }.joined(separator: " | "))
        run.say("nothing: " + InWords.sheet(EngravedPage.sheet([])))
    }

    // MARK: Whole music

    /// Music in which each kind of sign stands at least once: tunes made up for this.
    nonisolated private static let tunes: [(name: String, time: String, sharps: Int, voices: [(staff: Int, up: Bool?, bars: String)])] = [
        ("a walk", "4/4", 0, [(0, nil, "C5:4 D5:8 E5:8 F5:4. G5:8 | A5:2 G5:4 r:4 | C5+E5:4 D5+F5:4 E5+G5:2 | C5:1"), (1, nil, "C3:2 G3:2 | F3:4 A3:4 C4:2 | C3+G3:2 G2+G3:2 | C3+G3:1")]),
        ("short notes", "2/4", 2, [(0, nil, "D5:16 E5:16 F#5:16 G5:16 A5:8 F#5:8 | G5:8. F#5:16 E5:16 D5:8 C#5:16 | D5:32 E5:32 F#5:32 G5:32 A5:8 D5:4 | D5:2"), (1, nil, "D3:8 A3:8 F#3:8 A3:8 | E3:4 A3:4 | F#3:8 r:8 A3:16 r:16 A2:8 | D3:2")]),
        ("threes", "3/4", -1, [(0, nil, "A4:8t Bb4:8t C5:8t D5:4 C5:4 | Bb4:4t C5:8t D5:8t C5:8t Bb4:8t A4:4 | G4:2. | F4:2."), (1, nil, "F3:4 A3:4 C4:4 | G3:2. | C3:8t E3:8t G3:8t Bb3:4 C4:4 | F3:2.")]),
        ("six eighths", "6/8", -3, [(0, nil, "Eb5:8 F5:8 G5:8 Ab5:4. | G5:4 F5:8 Eb5:4. | r:8 D5:8 Eb5:8 F5:4 Eb5:8 | Eb5:2."), (1, nil, "Eb3:4. C3:4. | Bb2:4. Eb3:4. | Bb2:2. | Eb3:2.")]),
        ("two voices", "4/4", 1, [(0, true, "B4:4 D5:4 G5:2 | F#5:4. E5:8 D5:2~ | D5:2 C5:2 | B4:1"), (0, false, "G4:2 G4:4 B4:4 | A4:2 F#4:2 | G4:4 A4:4 F#4:2 | G4:1"), (1, true, "D4:2 D4:2 | D4:1 | E4:2 D4:2 | D4:1"), (1, false, "G3:1 | D3:2 B2:2 | C3:2 D3:2 | G2:1")]),
        ("signs", "4/4", 0, [(0, nil, "C5:4' D5:4- E5:4> F5:4^ | G5:8( A5:8 G5:8 F5:8) E5:2 | D5:8g C5:4 E5:16g F5:16g G5:4 C6:2 | C5:1^"), (1, nil, "C3:4' G3:4' C3:4> G3:4 | E3:2( F3:2) | C3:2 E3:2 | C3:1")]),
        ("far from the staff", "4/4", 0, [(0, nil, "C6:4 E6:4 G6:4 C7:4 | A3:4 G3:4 F3:2 | C4+E4+G4:2 C6+E6+G6:2"), (1, nil, "C2:4 G1:4 E1:2 | C4:4 E4:4 G4:2 | C2+G2:2 C4+E4:2")]),
        ("held over the line", "4/4", 4, [(0, true, "E5:2 G#5:2~ | G#5:4 F#5:4 E5:2 | D#5:1~"), (0, false, "B4:1~ | B4:2 C#5:2~ | C#5:2 B4:2~"), (1, nil, "E3:1 | A2:1~ | A2:2 B2:2~")]),
        ("rests", "3/4", 0, [(0, nil, "r:4 C5:4 r:4 | | r:8 D5:8 r:8 E5:8 r:4 | r:2 G5:4 | r:16 C5:16 r:8 r:4 C5:4"), (1, nil, " | C3:4 r:2 | C3:8 r:8 G3:8 r:8 C3:4 | C3:2 r:4 | C3:2.")]),
        ("sevens", "4/4", 0, [(0, nil, "C5:16s D5:16s E5:16s F5:16s E5:16s D5:16s C5:16s G4:4 C5:2 | C5:1"), (1, nil, "C3:4 E3:4 G3:2 | C3:1")])
    ]

    private static func wholeMusic(_ run: inout WholeRun) {
        for tune in tunes {
            for (name, font, right) in [("", "Leland", 1000.0), (", close", "Leland", 660), (", LilyPond", "Emmentaler-20", 1000)] {
                let own = PrintedLines.made(right: right, time: tune.time, sharps: tune.sharps, font: font, tune.voices.map { ($0.staff, $0.up, $0.bars) }, from: 65 + 5 * Double(abs(tune.sharps)) + 40)
                run.say("\(tune.name)\(name): " + compared(own, tune.voices))
            }
        }
    }

    /// What was read, and which notes are otherwise than they were drawn: staff, beginning, end and key.
    private static func compared(_ leaf: PrintedLines, _ voices: [(staff: Int, up: Bool?, bars: String)]) -> String {
        let read = EngravedPage.sheet(EngravedPage(leaf.ink).systems), drawn = sheet(voices.map { ($0.staff, $0.bars) })
        func notes(_ sheet: Sheet) -> Set<[Int]> { Set(sheet.bars.enumerated().flatMap { number, bar in bar.voices.flatMap { voice in let starts = Sheet.starts(voice.events, bar: 0); return zip(voice.events.indices, voice.events).flatMap { place, event in event.pitches.map { [number, voice.staff, starts[place], starts[place + 1], $0.key] } } } }) }
        func told(_ all: Set<[Int]>) -> String { all.sorted { $0.lexicographicallyPrecedes($1) }.map { "\($0[0] + 1)\($0[1] == 0 ? "R" : "L") \($0[2])-\($0[3]) \($0[4])" }.joined(separator: ", ") }
        let (was, now) = (notes(drawn), notes(read))
        return (was == now ? "as drawn" : "not read [\(told(was.subtracting(now)))], read instead [\(told(now.subtracting(was)))]") + "\n  " + PdfRunTests.read(leaf)
    }

    /// Numbers in an order that is the same in each run.
    private struct Rolls { var own: UInt64; mutating func next<T>(_ all: [T]) -> T { own = own &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return all[Int((own >> 33) % UInt64(all.count))] } }

    /// Bars put together from rhythms and keys in turn, each printed a little otherwise: wider and closer, the hands beside each other, numbers of triplets left out.
    private static func musicByTheDice(_ run: inout WholeRun) {
        let beats = ["4", "8 8", "8. 16", "16 16 16 16", "8t 8t 8t", "r4", "8 r8", "r8 8", "8 16 16", "16 8 16", "4t 8t"], halves = ["2", "4. 8", "8 4 8", "4 4", "r2", "4t 4t 4t"], high = ["C5", "D5", "E5", "F5", "G5", "A4", "B4", "C5+E5", "B4+D5+G5", "F#5", "Bb4", "A5"], low = ["C3", "G3", "E3", "F3", "A2", "C3+G3", "D3+A3", "Bb2", "F#3", "C4"]
        for seed in 1...70 {
            var rolls = Rolls(own: UInt64(seed) &* 7919)
            func voice(_ keys: [String], _ bars: Int, _ count: Int) -> String {
                (0..<bars).map { _ in
                    var left = count, out: [String] = []
                    while left > 0 {
                        let isHalf = left > 1 && rolls.next([true, false, false])
                        for length in rolls.next(isHalf ? halves : beats).split(separator: " ") { out.append(length.first == "r" ? "r:\(length.dropFirst())" : "\(rolls.next(keys)):\(length)") }
                        left -= isHalf ? 2 : 1
                    }
                    return out.joined(separator: " ")
                }.joined(separator: " | ")
            }
            let count = rolls.next([2, 3, 4]), isTwo = rolls.next([true, false, false]), sharps = rolls.next([0, 0, 2, -3]), shift = rolls.next([0, 0, 2, -2, 4, -4.0]), right = rolls.next([480, 620, 800.0]), numbers = rolls.next([true, true, false])
            let voices: [(staff: Int, up: Bool?, bars: String)] = [(0, isTwo ? true : nil, voice(high, 2, count))] + (isTwo ? [(0, false, voice(["E4", "G4", "F4", "D4"], 2, count))] : []) + [(1, nil, voice(low, 2, count))]
            let own = PrintedLines.made(right: right, time: "\(count)/4", sharps: sharps, voices.map { ($0.staff, $0.up, $0.bars) }, from: 120, shift: shift, numbers: numbers)
            run.say("\(seed), \(count)/4, \(sharps) sharps, \(Int(right)) wide, beside by \(shift)\(numbers ? "" : ", no numbers"): \(voices.map(\.bars).joined(separator: " / ")): " + compared(own, voices))
        }
    }
}

/// A line of music drawn sign by sign, as a program for notes places it. Places on a staff count down from its top line, one for each line and each space.
struct PrintedLines {
    var ink = EngravedInk(empty: ())
    let tops: [Double], gap: Double, left: Double, right: Double, font: String
    /// The step on the lowest line of each staff.
    let lows: [Int]

    init(_ tops: [Double] = [100, 160], gap: Double = 5, left: Double = 50, right: Double = 500, clefs: String = "GF", time: String? = "4/4", font: String = "Leland", isJoined: Bool = true) {
        (self.tops, self.gap, self.left, self.right, self.font, lows) = (tops, gap, left, right, font, tops.indices.map { $0 == 0 ? 30 : 18 })
        for staff in tops.indices { for line in 0..<5 { stroke(left, y(staff, 2 * Double(line)), right, y(staff, 2 * Double(line))) } }
        for (staff, name) in clefs.enumerated() where tops.indices.contains(staff) && name != "-" { clef(String(name), left + 0.6 * gap, staff) }
        if let time { metre(time, left + 7 * gap) }
        if isJoined, !tops.isEmpty { for x in [left, right] { bar(x) } }
    }

    func y(_ staff: Int, _ place: Double) -> Double { tops[staff] + gap / 2 * place }
    mutating func add(_ other: PrintedLines) { ink.glyphs += other.ink.glyphs; ink.strokes += other.ink.strokes; ink.shapes += other.ink.shapes }
    func scaled(_ by: Double) -> PrintedLines {
        func point(_ own: CGPoint) -> CGPoint { CGPoint(x: own.x * by, y: own.y * by) }
        var out = self
        out.ink.glyphs = ink.glyphs.map { var own = $0; (own.at, own.size, own.width) = (point(own.at), own.size * by, own.width * by); return own }
        out.ink.strokes = ink.strokes.map { .init(from: point($0.from), to: point($0.to), width: $0.width * by) }
        out.ink.shapes = ink.shapes.map { .init(points: $0.points.map(point), isCurved: $0.isCurved, isFilled: $0.isFilled) }
        return out
    }

    // MARK: Lines and areas

    mutating func stroke(_ x: Double, _ y: Double, _ toX: Double, _ toY: Double, _ width: Double = 0.5) { ink.strokes.append(.init(from: CGPoint(x: x, y: y), to: CGPoint(x: toX, y: toY), width: width)) }
    /// Through all staves.
    mutating func bar(_ x: Double, width: Double = 0.8) { stroke(x, y(0, 0), x, y(tops.count - 1, 8), width) }
    /// The line that stands there goes out.
    mutating func free(_ x: Double) { ink.strokes.removeAll { $0.from.x == x && $0.to.x == x } }
    mutating func repeats(_ x: Double) { for staff in tops.indices { for place in [3.0, 5] { sign(.dot, x, staff, place) } } }
    mutating func area(_ x: Double, _ y: Double, _ wide: Double, _ high: Double, isFilled: Bool = true, isCurved: Bool = false) { ink.shapes.append(.init(points: [(x, y), (x + wide, y), (x + wide, y + high), (x, y + high)].map { CGPoint(x: $0.0, y: $0.1) }, isCurved: isCurved, isFilled: isFilled)) }
    /// `y`: its upper edge; `thick` in spaces.
    mutating func beam(_ x: Double, _ toX: Double, _ y: Double, _ toY: Double? = nil, thick: Double = 0.5, isFilled: Bool = true, isCurved: Bool = false) {
        let end = toY ?? y
        ink.shapes.append(.init(points: [(x, y), (toX, end), (toX, end + thick * gap), (x, y + thick * gap)].map { CGPoint(x: $0.0, y: $0.1) }, isCurved: isCurved, isFilled: isFilled))
    }
    /// So many points high in its middle: up, or down below 0.
    mutating func curve(_ x: Double, _ y: Double, _ toX: Double, _ toY: Double, high: Double, isFilled: Bool = true) { let wide = toX - x; ink.shapes.append(.init(points: [(x, y), (x + wide / 4, y - high), (toX - wide / 4, toY - high), (toX, toY)].map { CGPoint(x: $0.0, y: $0.1) }, isCurved: true, isFilled: isFilled)) }

    // MARK: Signs

    private static let codes: [(sign: EngravedSign, code: UInt32)] = (0xE000...0xE9FF).compactMap { (code: UInt32) -> (sign: EngravedSign, code: UInt32)? in EngravedSign(font: "", text: String(Unicode.Scalar(code)!), name: nil).flatMap { $0 == .other ? nil : ($0, code) } }
    static func text(_ sign: EngravedSign) -> String { String(Unicode.Scalar(codes.first { $0.sign == sign }?.code ?? 0xE0B0)!) }
    func glyph(_ sign: EngravedSign?, _ x: Double, _ y: Double, size: Double = 1, text: String? = nil) -> EngravedInk.Glyph { .init(font: font, text: text ?? sign.map(Self.text) ?? "?", name: nil, code: 0, at: CGPoint(x: x, y: y), size: 4 * gap * size, width: gap * size, sign: sign) }
    mutating func sign(_ sign: EngravedSign?, _ x: Double, _ staff: Int, _ place: Double, size: Double = 1, text: String? = nil) { ink.glyphs.append(glyph(sign, x, y(staff, place), size: size, text: text)) }
    mutating func clef(_ name: String, _ x: Double, _ staff: Int, size: Double = 1) { sign(.clef(name), x, staff, name == "G" ? 6 : name == "F" ? 2 : 4, size: size) }
    /// "3/4", "C", "cut", or a digit alone.
    mutating func metre(_ text: String, _ x: Double, staves: [Int]? = nil) {
        for staff in staves ?? Array(tops.indices) {
            if ["C", "cut"].contains(text) { sign(text == "C" ? .common : .cut, x, staff, 4); continue }
            for (place, number) in zip([2.0, 6], text.split(separator: "/")) { for (at, digit) in number.enumerated() { sign(.digit(digit.wholeNumberValue!), x + 1.3 * gap * Double(at), staff, place) } }
        }
    }
    mutating func key(_ sharps: Int, _ x: Double, staves: [Int] = [0, 1]) {
        for staff in staves { for (at, place) in (sharps > 0 ? [0, 3, -1, 2, 5, 1, 4] : [4, 1, 5, 2, 6, 3, 7]).prefix(abs(sharps)).enumerated() { sign(.accidental(sharps.signum()), x + gap * Double(at), staff, Double(place + 2 * staff)) } }
    }
    /// Each letter half as wide as it is high; `y`: their foot.
    mutating func word(_ text: String, _ x: Double, _ y: Double, size: Double = 10, font: String = "Edwin-Roman") { for (place, letter) in text.enumerated() { ink.glyphs.append(.init(font: font, text: String(letter), name: nil, code: 0, at: CGPoint(x: x + 0.5 * size * Double(place), y: y), size: size, width: 0.5 * size, sign: nil)) } }

    // MARK: Notes

    mutating func ledgers(_ x: Double, _ staff: Int, _ place: Int) { for line in Array(stride(from: 10, through: place, by: 2)) + Array(stride(from: -2, through: place, by: -2)) { stroke(x - 0.4 * gap, y(staff, Double(line)), x + 1.6 * gap, y(staff, Double(line))) } }
    /// `x`: the left edge of its heads; `long` in spaces.
    mutating func note(_ x: Double, _ staff: Int, _ places: Int..., kind: Int = 4, up: Bool? = true, dots: Int = 0, size: Double = 1, long: Double = 3.5, flags: Int = 0, alter: Int? = nil) { note(x, staff, places, kind: kind, up: up, dots: dots, size: size, long: long, flags: flags, alter: alter) }
    mutating func note(_ x: Double, _ staff: Int, _ places: [Int], kind: Int = 4, up: Bool? = true, dots: Int = 0, size: Double = 1, long: Double = 3.5, flags: Int = 0, alter: Int? = nil) {
        for place in places {
            sign(.head(kind), x, staff, Double(place), size: size)
            ledgers(x, staff, place)
            if let alter { sign(.accidental(alter), x - 1.7 * gap, staff, Double(place)) }
            for dot in 0..<dots { sign(.dot, x + (1.7 + 0.7 * Double(dot)) * gap, staff, Double(place - 1 + abs(place) % 2)) }
        }
        guard let up else { return }
        let at = x + (up ? 1.18 * min(1, size) : 0.05) * gap, high = y(staff, Double(places.min()!)), low = y(staff, Double(places.max()!)), tip = up ? high - long * gap : low + long * gap
        // It begins a little beside the middle of its head.
        let beside = 0.168 * gap * min(1, size)
        stroke(at, up ? low - beside : high + beside, at, tip)
        if flags > 0 { ink.glyphs.append(glyph(.flag(flags, isUp: up), at, tip)) }
    }

    /// Bars as `sheet(…)` has them, each note at its time. `up`: the way of the stems of a voice; nothing: by the height of the notes. `shift`: so far the lower hand stands beside the upper one. `xs`: where the notes of the first bar stand, for each voice.
    static func made(right: Double = 500, time: String? = "4/4", sharps: Int = 0, font: String = "Leland", _ voices: [(Int, Bool?, String)], from: Double? = nil, beat: Int = 480, shift: Double = 0, numbers: Bool = true, _ change: (inout PrintedLines, _ xs: [[Double]]) -> Void = { _, _ in }) -> PrintedLines {
        var out = PrintedLines(right: right, time: nil, font: font)
        out.key(sharps, 66)
        if let time { out.metre(time, 70 + 5 * Double(abs(sharps))) }
        let xs = out.music(voices.map { (staff: $0.0, up: $0.1, bars: $0.2) }, from: from ?? 105, sharps: sharps, beat: beat, shift: shift, numbers: numbers)
        change(&out, xs)
        return out
    }

    private typealias Voice = (staff: Int, up: Bool?, bars: [[Sheet.Event]])
    private mutating func music(_ voices: [(staff: Int, up: Bool?, bars: String)], from: Double, sharps: Int, beat: Int, shift: Double, numbers: Bool) -> [[Double]] {
        let parts: [Voice] = voices.map { voice in (voice.staff, voice.up, voice.bars.components(separatedBy: "|").map { $0.contains(":") ? events($0) : [Sheet.Event(length: .init(type: 0))] }) }
        let count = parts.map(\.bars.count).max()!, wide = (right - from) / Double(count)
        var open: [Int: (x: Double, y: Double, isOver: Bool)] = [:], begun: [Int: (x: Double, y: Double)] = [:], first: [[Double]] = []
        for number in 0..<count {
            let edge = from + wide * Double(number), own = parts.map { $0.bars.indices.contains(number) ? $0.bars[number] : [] }, whole = max(1, own.map { Sheet.starts($0, bar: 0).last! }.max()!)
            if number > 0 { bar(edge) }
            let times = columns(own, whole, from: edge + 3 * gap, wide: wide - 6 * gap)
            let xs = own.enumerated().map { part, events -> [Double] in
                let starts = Sheet.starts(events, bar: whole)
                return events.indices.map { place in times[starts[place]]! + (parts[part].staff == 1 ? shift : 0) - 2.2 * gap * Double(events[place...].prefix { $0.isGrace }.count) }
            }
            if number == 0 { first = xs }
            signs(own, parts, xs, whole, sharps)
            for part in parts.indices { voice(own[part], parts[part], beside(own, parts, part, xs[part], whole), part, edge + wide / 2 - gap / 2, Sheet.starts(own[part], bar: whole), beat, numbers, &open, &begun) }
        }
        // What is held at the end goes on in the next line.
        for one in open.sorted(by: { $0.key < $1.key }).map(\.value) { curve(one.x, one.y, right - 1, one.y, high: one.isOver ? 0.6 * gap : -0.6 * gap) }
        return first
    }

    private func place(_ step: Int, _ staff: Int) -> Int { 8 - (step - lows[staff]) }

    /// Where each time of a bar stands: as far from the one before as that is long, but no closer than a head needs. Where that is more than there is, all are equally close.
    private func columns(_ own: [[Sheet.Event]], _ whole: Int, from: Double, wide: Double) -> [Int: Double] {
        var small: [Int: Int] = [whole: 0]
        for events in own { for (place, start) in zip(events.indices, Sheet.starts(events, bar: whole)) { small[start] = max(small[start] ?? 0, events[place...].prefix { $0.isGrace }.count) } }
        let times = small.keys.sorted(), steps = zip(times, times.dropFirst()).map { (long: Double($1 - $0), least: (1.9 + 2.2 * Double(small[$1]!)) * gap) }
        let least = steps.reduce(0) { $0 + $1.least }
        var tight: Set<Int> = [], widths = steps.map { wide * $0.least / max(1, least) }
        while least < wide {
            let open = steps.indices.filter { !tight.contains($0) }, taken = steps.indices.filter(tight.contains).reduce(0) { $0 + steps[$1].least }, long = open.reduce(0) { $0 + steps[$1].long }
            widths = steps.indices.map { tight.contains($0) ? steps[$0].least : (wide - taken) * steps[$0].long / long }
            let more = open.filter { widths[$0] < steps[$0].least }
            if more.isEmpty { break }
            tight.formUnion(more)
        }
        var out = [times[0]: from], x = from
        for (time, width) in zip(times.dropFirst(), widths) { x += width; out[time] = x }
        return out
    }

    /// Where the heads of a voice stand: those of a lower voice beside the upper one's, where both are a step apart.
    private func beside(_ own: [[Sheet.Event]], _ parts: [Voice], _ part: Int, _ xs: [Double], _ whole: Int) -> [Double] {
        guard parts[part].up == false else { return xs }
        let starts = Sheet.starts(own[part], bar: whole)
        var high: [Int: [Int]] = [:]
        for other in parts.indices where parts[other].staff == parts[part].staff && parts[other].up == true {
            for (start, event) in zip(Sheet.starts(own[other], bar: whole), own[other]) where !event.isGrace { high[start, default: []] += event.pitches.map(\.step) }
        }
        return xs.indices.map { place in
            let near = high[starts[place]] ?? [], event = own[part][place]
            return !event.isGrace && event.pitches.contains { low in near.contains { abs($0 - low.step) == 1 } } ? xs[place] + 1.18 * gap : xs[place]
        }
    }

    /// The sharps, flats and naturals of a bar: where a note is otherwise than the key or the note before it has it.
    private mutating func signs(_ own: [[Sheet.Event]], _ parts: [Voice], _ xs: [[Double]], _ whole: Int, _ sharps: Int) {
        var heads: [(at: [Int], alter: Int, x: Double)] = [], held: [[Int]: Int] = [:]
        for part in own.indices {
            let starts = Sheet.starts(own[part], bar: whole)
            for (place, event) in own[part].enumerated() { heads += event.pitches.map { ([starts[place], event.isGrace ? 0 : 1, parts[part].staff, $0.step], $0.alter, xs[part][place]) } }
        }
        let order = (sharps > 0 ? [3, 0, 4, 1, 5, 2, 6] : [6, 2, 5, 1, 4, 0, 3]).prefix(abs(sharps))
        for head in heads.sorted(by: { $0.at.lexicographicallyPrecedes($1.at) }) {
            let (staff, step) = (head.at[2], head.at[3]), usual = order.contains(step % 7) ? sharps.signum() : 0
            if head.alter != held[[staff, step]] ?? usual { sign(.accidental(head.alter), head.x - 1.6 * gap, staff, Double(place(step, staff))) }
            held[[staff, step]] = head.alter
        }
    }

    private mutating func voice(_ own: [Sheet.Event], _ part: Voice, _ xs: [Double], _ number: Int, _ middle: Double, _ starts: [Int], _ beat: Int, _ numbers: Bool, _ open: inout [Int: (x: Double, y: Double, isOver: Bool)], _ begun: inout [Int: (x: Double, y: Double)]) {
        let staff = part.staff
        var tips = [Double](repeating: y(staff, -2), count: own.count), index = 0
        while index < own.count {
            let event = own[index]
            if event.pitches.isEmpty {
                let type = event.length.type, place = part.up.map { $0 ? 1.0 : 7 } ?? 4
                sign(.rest(type == 0 ? 1 : type), type == 0 ? middle : xs[index], staff, type < 2 ? 2 : place)
                for dot in 0..<event.length.dots { sign(.dot, xs[index] + (1.4 + 0.7 * Double(dot)) * gap, staff, place - 1) }
                index += 1
                continue
            }
            // Those of one beat hang on one beam.
            var last = index
            if event.length.type >= 8, !event.isGrace { while last + 1 < own.count, own[last + 1].length.type >= 8, !own[last + 1].pitches.isEmpty, !own[last + 1].isGrace, starts[last + 1] / beat == starts[index] / beat { last += 1 } }
            let places = own[index...last].flatMap { $0.pitches.map { place($0.step, staff) } }, isUp = part.up ?? (places.reduce(0, +) >= 4 * places.count), isOver = part.up ?? !isUp
            let tip = isUp ? y(staff, Double(places.min()!)) - 3.5 * gap : y(staff, Double(places.max()!)) + 3.5 * gap
            for one in index...last {
                let event = own[one], heads = event.pitches.map { place($0.step, staff) }, x = xs[one], high = y(staff, Double(heads.min()!)), low = y(staff, Double(heads.max()!)), size = event.isGrace ? 0.6 : 1
                if event.isGrace { note(x, staff, heads, size: size, long: 2.5, flags: event.length.type == 8 ? 1 : 2) } else {
                    note(x, staff, heads, kind: min(4, event.length.type), up: nil, dots: event.length.dots)
                    if event.length.type > 1 { let at = x + (isUp ? 1.18 : 0.05) * gap; stroke(at, isUp ? low - 0.168 * gap : high + 0.168 * gap, at, tip) }
                    if index == last, event.length.type >= 8 { ink.glyphs.append(glyph(.flag(event.length.type.trailingZeroBitCount - 2, isUp: isUp), x + (isUp ? 1.18 : 0.05) * gap, tip)) }
                }
                tips[one] = isUp ? tip : high
                for pitch in event.pitches {
                    let id = 1000 * number + pitch.step, at = y(staff, Double(place(pitch.step, staff))) + (isOver ? -0.8 : 0.8) * gap
                    if let from = open.removeValue(forKey: id) { curve(from.x, from.y, x - 0.2 * gap, from.y, high: from.isOver ? 0.6 * gap : -0.6 * gap) }
                    if pitch.isTied { open[id] = (x + 1.3 * gap, at, isOver) }
                }
                let beside = isOver ? high - 1.2 * gap : low + 1.2 * gap, foot = isUp ? low : high
                if event.slurEnds > 0, let from = begun.removeValue(forKey: number) { curve(from.x, from.y, x + 0.7 * gap, beside, high: isOver ? gap : -gap) }
                if event.slurBegins > 0 { begun[number] = (x + 0.7 * gap, beside) }
                for mark in event.marks.sorted() { ink.glyphs.append(mark == "fermata" ? glyph(.fermata(isAbove: true), x, min(y(staff, -3), high - 4.5 * gap)) : glyph(.mark(mark), x, foot + (isUp ? 1.3 : -1.3) * gap)) }
            }
            if last > index {
                let at = (index...last).map { xs[$0] + (isUp ? 1.18 : 0.05) * gap }
                for level in 1...4 {
                    var one = index
                    while one <= last {
                        guard own[one].length.type >= 4 << level else { one += 1; continue }
                        var other = one
                        while other < last, own[other + 1].length.type >= 4 << level { other += 1 }
                        let from = at[one - index], to = one == other ? from + (one == index ? 1.1 : -1.1) * gap : at[other - index], down = 0.75 * gap * Double(level - 1)
                        beam(min(from, to), max(from, to), isUp ? tip + down : tip - down - 0.5 * gap)
                        one = other + 1
                    }
                }
            }
            index = last + 1
        }
        guard numbers else { return }
        var from = 0
        while from < own.count {
            guard own[from].length.isTuplet, !own[from].isGrace else { from += 1; continue }
            let actual = own[from].length.actual
            var sum = 0.0, to = from
            while to < own.count, own[to].length.actual == actual { sum += own[to].length.plain; to += 1; if to > from + 1, [960, 480, 240, 120, 60].contains(sum / Double(actual)) { break } }
            word("\(actual)", (xs[from] + xs[to - 1]) / 2 + (0.65 - 0.75 * Double("\(actual)".count)) * gap, (from..<to).map { tips[$0] }.min()! - 0.7 * gap, size: 3 * gap, font: "Edwin-Italic")
            from = to
        }
    }
}
private extension EngravedInk { init(empty: Void) {} }

/// Music in a few words: "C5 (finger)/4." with its marks, a rest "r", a silence "_", the bars apart.
private enum InWords {
    static func page(_ page: EngravedPage) -> String { page.systems.isEmpty ? "no staves" : page.systems.map(system).joined(separator: " // ") + " => " + sheet(EngravedPage.sheet(page.systems)) }

    /// What a line says beside its notes.
    private static func system(_ own: EngravedPage.System) -> String {
        func time(_ own: Sheet.Time) -> String { "\(own.beats)/\(own.unit)" }
        let doubts = own.doubts.map { "\($0.text) in bar \($0.bar + 1)" }.sorted()
        func pitched(_ own: (staff: Int, step: Int, off: Double)) -> String { "\(pitch(.init(step: own.step, alter: 0))) \(own.staff == 0 ? "R" : "L")" }
        var over = own.goesOn.map { "a tie goes on from \(pitched($0))" }
        over += own.comes.map { "a tie comes to \(pitched($0))" }
        over += own.slursOut.map { "a slur goes on \($0.isUp ? "above" : "below")" }
        over += own.slursIn.map { "a slur comes \($0.isUp ? "above" : "below")" }
        return ((["\(counted(own.staves.count, "staff")), \(counted(own.bars.count, "bar"))", own.metre.map { "goes on in \(time($0))" }, own.isLast ? "ends the piece" : nil, own.isStrange ? "not read here" : nil] + (doubts.isEmpty ? [] : ["doubts: " + doubts.joined(separator: ", ")])).compactMap { $0 } + over).joined(separator: ", ")
    }

    static func sheet(_ sheet: Sheet) -> String {
        var slurs: [Int] = []
        return sheet.bars.map { bar($0, &slurs) }.joined(separator: " | ")
    }
    static func bar(_ bar: Sheet.Bar) -> String { var slurs: [Int] = []; return self.bar(bar, &slurs) }
    static func bar(_ bars: [Sheet.Bar]) -> String { bars.map { bar($0) }.joined(separator: " | ") }

    private static func bar(_ bar: Sheet.Bar, _ slurs: inout [Int]) -> String {
        var out: [String] = []
        if let time = bar.time { out.append("\(time.beats)/\(time.unit)") }
        if let sharps = bar.sharps { out.append("\(sharps) sharps") }
        out += bar.clefs.map { "clef \($0.sign)\($0.line) for \($0.staff == 0 ? "R" : "L") at \($0.tick)" }
        if let ticks = bar.ticks { out.append("\(ticks) long") }
        if bar.opens == true { out.append("opens") }
        if let closes = bar.closes { out.append("closes \(closes)") }
        out += [bar.edge, bar.ending, bar.isRepaired ? "repaired" : nil, bar.repair].compactMap { $0 }
        out += (bar.signs ?? []).map { "\($0.name) at \($0.tick)" }
        return (out.isEmpty ? "" : "[\(out.joined(separator: ", "))] ") + bar.voices.map { voice in (voice.staff == 0 ? "R " : voice.staff == 1 ? "L " : "\(voice.staff + 1) ") + voice.events.map { event($0, &slurs) }.joined(separator: " ") }.joined(separator: " ; ")
    }

    private static func event(_ own: Sheet.Event, _ slurs: inout [Int]) -> String {
        if let gap = own.gap { return "_\(gap)" }
        let length = own.length, name = own.pitches.isEmpty ? "r" : own.pitches.map(pitch).joined(separator: "+")
        var out = (own.isGrace ? "small " : "") + name + "/" + (length.type == 0 ? "bar" : "\(length.type)") + String(repeating: ".", count: length.dots) + (length.isTuplet ? "(\(length.actual):\(length.normal))" : "")
        for slur in own.slurs ?? [] {
            if !slurs.contains(slur.id) { slurs.append(slur.id) }
            out += (slur.begins ? "{" : "}") + "\(slurs.firstIndex(of: slur.id)! + 1)"
        }
        if own.slurBegins > 0 || own.slurEnds > 0 { out += "{\(own.slurBegins)}\(own.slurEnds)" }
        return out + (own.marks.isEmpty ? "" : "<\(own.marks.sorted().joined(separator: " "))>")
    }

    static func pitch(_ own: Sheet.Pitch) -> String {
        "CDEFGAB".map(String.init)[((own.step % 7) + 7) % 7] + ([-2: "bb", -1: "b", 0: "", 1: "#", 2: "x"][own.alter] ?? "?\(own.alter)") + "\(Int((Double(own.step) / 7).rounded(.down)))" + (own.finger.map { "(\($0)\(own.isFingerBelow.map { $0 ? " below" : " above" } ?? ""))" } ?? "") + (own.isTied ? "~" : "") + (own.isAcross ? " across" : "")
    }
}

// MARK: - Files

/// A PDF written by hand: `more` are its other objects, with numbers from 10 to 99, `fonts` the words of each font's dictionary.
enum PdfFile {
    static func stream(_ text: String, _ about: String = "") -> String { "<<\(about)/Length \(text.unicodeScalars.count)>>stream\n\(text)\nendstream" }
    /// As most programs write it: deflated, with the two bytes before it and the sum behind it. `share`: so much of it is there.
    static func packed(_ text: String, _ about: String = "", share: Double = 1) -> String {
        let own = Data(text.unicodeScalars.map { UInt8($0.value) })
        var (low, high) = (UInt32(1), UInt32(0))
        for byte in own { low = (low + UInt32(byte)) % 65_521; high = (high + low) % 65_521 }
        let all = Data([0x78, 0x9C]) + ((try? (own as NSData).compressed(using: .zlib)) as Data? ?? Data()) + withUnsafeBytes(of: (high << 16 | low).bigEndian) { Data($0) }
        return stream(String(data: all.prefix(Int(Double(all.count) * share)), encoding: .isoLatin1)!, "/Filter/FlateDecode" + about)
    }
    /// `lock`: what stands in the last dictionary of a file that asks for a password.
    static func data(_ pages: [String], fonts: [String: String] = [:], more: [Int: String] = [:], resources: String = "", box: String = "0 0 600 800", page: String = "", isPacked: Bool = false, lock: String = "") -> Data {
        var all = more
        all[1] = "<</Type/Catalog/Pages 2 0 R>>"
        all[2] = "<</Type/Pages/Kids[\(pages.indices.map { "\(100 + 2 * $0) 0 R" }.joined(separator: " "))]/Count \(pages.count)>>"
        let own = fonts.sorted { $0.key < $1.key }.map { "/\($0.key) \($0.value)" }.joined(separator: " ")
        for (number, text) in pages.enumerated() {
            all[100 + 2 * number] = "<</Type/Page/Parent 2 0 R/MediaBox[\(box)]\(page)/Contents \(101 + 2 * number) 0 R/Resources<</Font<<\(own)>>\(resources)>>>>"
            all[101 + 2 * number] = isPacked ? packed(text) : stream(text)
        }
        var out = "%PDF-1.4\n", places: [(Int, Int)] = []
        for (number, text) in all.sorted(by: { $0.key < $1.key }) { places.append((number, out.unicodeScalars.count)); out += "\(number) 0 obj\n\(text)\nendobj\n" }
        let start = out.unicodeScalars.count
        out += "xref\n0 1\n0000000000 65535 f \n" + places.map { "\($0.0) 1\n\(String(format: "%010d", $0.1)) 00000 n \n" }.joined() + "trailer<</Size \(places.last!.0 + 1)/Root 1 0 R\(lock)>>\nstartxref\n\(start)\n%%EOF\n"
        return out.data(using: .isoLatin1)!
    }
    static func document(_ data: Data) -> CGPDFDocument? { CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init) }

    /// What is drawn, as commands: each font as one with codes of two bytes, which are those of its letters.
    static func data(_ pages: [EngravedInk], isPacked: Bool = false, lock: String = "") -> Data {
        let names = Set(pages.flatMap { $0.glyphs.map(\.font) }).sorted()
        func place(_ point: CGPoint) -> String { String(format: "%.3f %.3f", point.x, 800 - point.y) }
        let texts = pages.map { ink in
            (ink.strokes.map { "\(String(format: "%.3f", $0.width)) w \(place($0.from)) m \(place($0.to)) l S" }
                + ink.shapes.map { shape in
                    let all = shape.points.map(place)
                    return "0.1 w \(all[0]) m " + (shape.isCurved ? "\(all[1...].joined(separator: " ")) c" : all[1...].map { "\($0) l" }.joined(separator: " ")) + (shape.isFilled ? " f" : " S")
                }
                + ink.glyphs.map { "BT /F\(names.firstIndex(of: $0.font)!) \(String(format: "%.3f", $0.size)) Tf 1 0 0 1 \(place($0.at)) Tm <\($0.text.unicodeScalars.map { String(format: "%04X", $0.value) }.joined())> Tj ET" }).joined(separator: "\n")
        }
        let table = stream("1 begincodespacerange <0000> <FFFF> endcodespacerange 2 beginbfrange <0020> <00FF> <0020> <E000> <E9FF> <E000> endbfrange")
        return data(texts, fonts: Dictionary(uniqueKeysWithValues: names.enumerated().map { number, name in
            ("F\(number)", "<</Type/Font/Subtype/Type0/BaseFont/ABCDEF+\(name)/Encoding/Identity-H/ToUnicode 10 0 R/DescendantFonts[<</Type/Font/Subtype/CIDFontType2/BaseFont/\(name)/DW \(name.hasPrefix("Edwin") ? 500 : 250)>>]>>")
        }), more: [10: table], box: "0 0 1700 800", isPacked: isPacked, lock: lock)
    }
}

extension PdfRunTests {
    /// Each sign, line and area of a page.
    private static func told(_ data: Data, page: Int = 1) -> String {
        guard let own = PdfFile.document(data)?.page(at: page) else { return "no page" }
        let ink = EngravedInk(own)
        func at(_ point: CGPoint) -> String { "\(figure(point.x)),\(figure(point.y))" }
        func letters(_ text: String) -> String { text.unicodeScalars.map { (0x20...0x7E).contains($0.value) ? String($0) : "<\(String($0.value, radix: 16))>" }.joined() }
        return (["\(figure(ink.size.width)) by \(figure(ink.size.height))"]
            + ink.glyphs.map { "“\(letters($0.text))” \($0.code)\($0.name.map { " " + $0 } ?? "") in \($0.font) at \(at($0.at)) size \(figure($0.size)) wide \(figure($0.width))\($0.sign.map { " = \($0)" } ?? "")" }
            + ink.strokes.map { "line \(at($0.from)) to \(at($0.to)) thick \(figure($0.width))" }
            + ink.shapes.map { "\($0.isFilled ? "area" : "edge")\($0.isCurved ? " with a curve" : "") \($0.points.map(at).joined(separator: " "))" }
            + ink.pictures.map { "picture \(at($0.origin)) \(figure($0.width)) by \(figure($0.height))" }).joined(separator: "; ")
    }

    private static func signsOfTheFonts(_ run: inout WholeRun) {
        func table(_ name: String, _ codes: [Int], _ sign: (Int) -> EngravedSign?) {
            var rows: [(from: Int, to: Int, text: String)] = []
            for code in codes { let text = sign(code).map { "\($0)" } ?? "none"; if rows.last?.text == text, rows.last?.to == code - 1 { rows[rows.count - 1].to = code } else { rows.append((code, code, text)) } }
            run.say("\(name): " + rows.map { "\(String($0.from, radix: 16))\($0.from == $0.to ? "" : "-" + String($0.to, radix: 16)) \($0.text)" }.joined(separator: ", "))
        }
        func text(_ code: Int) -> String { Unicode.Scalar(UInt32(code)).map { String($0) } ?? "" }
        table("SMuFL", Array(0xDFF0...0xE9FF) + Array(0xEFF0...0xF010)) { EngravedSign(font: "Bravura", text: text($0), name: nil) }
        for font in ["Opus", "OpusText", "Maestro", "Maestro-Text", "Times-Roman", "Emmentaler-20", "Feta"] { table(font, Array(0x20...0x17F)) { EngravedSign(font: font, text: text($0), name: nil) } }
        table("Opus on a Mac", Array(0x2000...0x2270)) { EngravedSign(font: "Opus", text: text($0), name: nil) }
        table("Opus in a place of its own", Array(0xF000...0xF110)) { EngravedSign(font: "Opus", text: text($0), name: nil) }
        for font in ["opus", "maestro", "petrucci", "sonata", "helsinki", "inkpen2", "reprise", "engraver", "broadwaycopyist", "jazz", "norfolk", "pori", "ash", "golden age", "goldenage", "susato", "chaconne", "leipzig", "november", "MyOpus", "OpusChords", "OpusMetronome", "OpusFiguredBass", "OpusFunctionSymbols", "JazzText"] { run.say("a head in \(font): \(EngravedSign(font: font, text: "\u{153}", name: nil).map { "\($0)" } ?? "none"), two letters \(EngravedSign(font: font, text: "&x", name: nil).map { "\($0)" } ?? "none"), none \(EngravedSign(font: font, text: "", name: nil).map { "\($0)" } ?? "none")") }
        for name in ["noteheads.s0", "noteheads.sM1", "noteheads.s1", "noteheads.s2", "noteheads.s2cross", "rests.0", "rests.3", "rests.4", "rests.M1", "rests.2classical", "flags.u3", "flags.d4", "flags.u", "flags.ugrace", "accidentals.sharp", "accidentals.flat", "accidentals.natural", "accidentals.doublesharp", "accidentals.flatflat", "accidentals.2", "accidentals.M2", "accidentals.0", "accidentals.4", "accidentals.M4", "accidentals.M1", "accidentals.leftparen",
                     "clefs.G", "clefs.F_change", "clefs.C", "clefs.percussion", "timesig.C44", "timesig.C22", "timesig.neomensural", "dots.dot", "scripts.ufermata", "scripts.dfermata", "scripts.staccato", "scripts.tenuto", "scripts.sforzato", "scripts.trill", "scripts.turn", "scripts.prall", "scripts.mordent", "scripts.upbow", "pedal.Ped", "zero", "five", "nine", "ten", "plus"] {
            run.say("\(name): \(EngravedSign(font: "Emmentaler-20", text: "x", name: name).map { "\($0)" } ?? "none"), in letters \(EngravedSign(font: "Times", text: "x", name: name).map { "\($0)" } ?? "none")")
        }
        // Which ones are ornaments, and which make a bar doubtful.
        for (sign, text, name) in [(.mark("turn"), "x", nil), (.mark("trill-mark"), "x", nil), (.mark("mordent"), "x", nil), (.mark("inverted-mordent"), "x", nil), (.mark("accent"), "x", nil), (nil, "x", nil), (.other, "\u{E264}", nil), (.other, "\u{E265}", nil), (.other, "\u{E26A}", nil), (.other, "\u{E26D}", nil), (.other, "\u{E2FF}", nil), (.other, "\u{E300}", nil), (.other, "", nil), (.accidental(1), "\u{E270}", nil), (.other, "x", "accidentals.M1"), (.other, "x", "accidentals.rightparen"), (.other, "x", "scripts.M1"), (.other, "\u{E270}", "scripts.M1")] as [(EngravedSign?, String, String?)] {
            let own = EngravedInk.Glyph(font: "x", text: text, name: name, code: 0, at: .zero, size: 1, width: 1, sign: sign)
            run.say("\(sign.map { "\($0)" } ?? "no sign") \(text.unicodeScalars.map { String($0.value, radix: 16) }.joined()) \(name ?? ""): \(own.isOrnament ? "an ornament" : "no ornament"), \(own.isUnknownAccidental ? "not known" : "known")")
        }
    }

    private static func commands(_ run: inout WholeRun) {
        let fonts = ["F1": "<</Type/Font/Subtype/Type1/BaseFont/Helvetica/FirstChar 65/Widths[700 600 500]>>", "F2": "<</Type/Font/Subtype/Type1/BaseFont/Times-Roman>>", "F3": "<</Type/Font/Subtype/Type0/BaseFont/Wide/DescendantFonts[<</DW 800>>]>>"], image = "<</Type/XObject/Subtype/Image/Width 1/Height 1/ColorSpace/DeviceGray/BitsPerComponent 8/Length 1>>stream\nA\nendstream"
        let forms: [Int: String] = [
            20: PdfFile.stream("0 0 m 50 0 l S BT /F1 10 Tf (A) Tj ET 5 w", "/Type/XObject/Subtype/Form/BBox[0 0 600 800]/Matrix[2 0 0 1 100 200]/Resources<</Font<</F1 \(fonts["F1"]!)>>>>"), 21: PdfFile.stream("0 0 m 50 0 l S", "/Type/XObject/Subtype/Form/BBox[0 0 600 800]"), 22: image,
            23: PdfFile.stream("0 0 m 10 0 l S 1 0 0 1 0 10 cm /Self Do", "/Type/XObject/Subtype/Form/BBox[0 0 600 800]/Resources<</XObject<</Self 23 0 R>>>>"), 24: PdfFile.stream("BT /F1 10 Tf (A) Tj ET", "/Type/XObject/Subtype/Form/BBox[0 0 600 800]/Resources<</Font<</F1 \(fonts["F2"]!)>>>>"),
            25: PdfFile.stream("0 0 m 50 0 l S", "/Type/XObject/Subtype/Form/BBox[0 0 600 800]/Matrix[1 0 0 1 (x) 200]"), 26: PdfFile.stream("0 0 m 50 0 l S", "/Type/XObject/Subtype/Other"), 27: PdfFile.stream("0 0 m 50 0 l S", "/Type/XObject")
        ]
        let objects = "/XObject<</Form 20 0 R/Plain 21 0 R/Image 22 0 R/Self 23 0 R/Other 24 0 R/Torn 25 0 R/Strange 26 0 R/Bare 27 0 R/Word (no stream)>>"
        func say(_ text: String, page: String = "", box: String = "0 0 600 800") { run.say("\(text): " + told(PdfFile.data([text], fonts: fonts, more: forms, resources: objects, box: box, page: page))) }
        for text in [
            // Lines and areas.
            "2 w 10 20 m 110 20 l S", "10 20 m 110 20 l 110 70 l s", "10 20 m 110 20 l 110 70 l S", "10 20 m 110 20 l 110 70 l h S", "10 20 100 50 re S", "10 20 100 50 re f", "10 20 100 50 re F", "10 20 100 50 re f*", "10 20 100 50 re B", "10 20 m 60 90 l 110 20 l B*", "10 20 m 60 90 l 110 20 l b", "10 20 m 60 90 l 110 20 l b*", "10 20 100 50 re n 5 5 m 50 5 l S",
            "10 20 m 30 60 70 60 90 20 c S", "10 20 m 30 60 70 60 90 20 c f", "10 20 m 70 60 90 20 v f", "10 20 m 30 60 90 20 y S", "10 20 m 30 60 70 60 90 20 c 90 10 l h B", "10 20 m 50 20 l 60 30 m 90 30 l S", "10 20 m S", "10 20 l S", "h S", "50 20 l 10 20 m 60 20 l S", "10 20 m 60 20 l S S",
            // The matrix and what is kept of it.
            "q 2 0 0 3 10 20 cm 1 w 0 0 m 50 0 l S Q 0 0 m 50 0 l S", "q 2 0 0 2 0 0 cm q 1 0 0 1 5 5 cm 0 0 m 50 0 l S Q 0 0 m 40 0 l S Q Q Q 0 0 m 30 0 l S", "0 1 -1 0 300 100 cm 0 0 m 50 0 l S BT /F1 10 Tf (A) Tj ET", "3 w q 5 w Q 0 0 m 50 0 l S", "1\(String(repeating: "0", count: 30)) 0 0 1 0 0 cm 1 1 m 50 1 l S 0 0 1 1 re f", "1000000 w 1 1 m 50 1 l S", "200000 1 m 50 1 l S 1 1 m 50 1 l S", "1 200000 m 1 50 l S",
            // Letters.
            "BT /F1 20 Tf 100 700 Td (AB) Tj ET", "BT /F1 20 Tf 1 0 0 1 100 700 Tm (A) Tj (B) Tj 0 -30 Td (C) Tj ET", "BT /F1 20 Tf 100 700 Td 15 TL (A) Tj T* (B) Tj (C) ' 3 2 (A B) \" ET", "BT /F1 20 Tf 100 700 TD (A) Tj 0 -18 TD (B) Tj T* (C) Tj ET", "BT /F1 20 Tf 100 700 Td 5 Tc (AB) Tj 0 Tc 7 Tw (A B) Tj ET", "BT /F1 20 Tf 100 700 Td 50 Tz (AB) Tj 100 Tz 4 Ts (C) Tj ET",
            "BT /F1 20 Tf 100 700 Td [(A) -500 (B) 200 (C)] TJ ET", "BT /F1 20 Tf 100 700 Td [(A) /Name (B)] TJ ET", "BT /F1 20 Tf 100 700 Td 3 Tr (A) Tj 2 Tr (B) Tj 0.5 Tr (C) Tj ET", "BT /F1 20 Tf 100 700 Td (A) Tj ET BT /F1 20 Tf 100 700 Td (A) Tj ET", "BT /F1 20 Tf 100 700 Td (A) Tj ET BT /F1 20 Tf 100.04 700 Td (A) Tj ET BT /F1 20 Tf 100 700.1 Td (A) Tj ET", "BT /F1 20 Tf 100 700 Td (A) Tj ET BT (B) Tj ET",
            "BT /F1 20 Tf 2 0 0 2 100 700 Tm (A) Tj ET", "BT /F1 20 Tf 0 1 -1 0 100 700 Tm (AB) Tj ET", "BT /F2 20 Tf 100 700 Td (A) Tj /F1 10 Tf (A) Tj ET", "BT /F3 20 Tf 100 700 Td <00410042> Tj 7 Tw <0020> Tj <004143> Tj ET", "BT /F1 20 Tf 300000 700 Td (A) Tj ET", "BT /F1 1\(String(repeating: "0", count: 30)) Tf 100 700 Td (A) Tj ET", "q BT /F1 20 Tf 100 700 Td (A) Tj ET Q BT 100 650 Td (B) Tj ET",
            // What is missing or of another kind.
            "BT 100 700 Td (A) Tj ET", "BT /F9 20 Tf 100 700 Td (A) Tj ET", "BT /F1 20 Tf 100 700 Td Tj ET", "BT /F1 20 Tf 100 700 Td 5 Tj ET", "BT /F1 20 Tf 100 700 Td (A) TJ ET", "BT /F1 20 Tf 100 700 Td 5 \" (A) Tj ET", "BT 20 Tf 100 700 Td (A) Tj ET", "BT /F1 Tf 100 700 Td (A) Tj ET", "w 1 1 m 50 1 l S", "5 m 50 1 l S", "(x) 5 m 50 1 l S", "1 0 0 1 cm 1 1 m 50 1 l S", "Q Q 1 1 m 50 1 l S", "1 1 m 50 1 l S (never closed", "", "no command at all",
            // Forms and pictures.
            "/Form Do 0 0 m 50 0 l S BT (A) Tj ET", "0 10 m /Plain Do 50 10 l S", "q 300 0 0 400 50 60 cm /Image Do Q", "q 1000000 0 0 1 0 0 cm /Image Do Q", "q 1 0 0 1000000 0 0 cm /Image Do Q", "/Self Do", String(repeating: "/Plain Do 1 0 0 1 0 10 cm ", count: 12), "/Other Do", "/Torn Do", "/Strange Do", "/Bare Do", "/Word Do", "/Nothing Do", "Do"
        ] { say(text) }
        // The page itself: turned, cut, not beginning at 0.
        for (page, box) in [("/Rotate 90", "0 0 600 800"), ("/Rotate 180", "0 0 600 800"), ("/Rotate 270", "0 0 600 800"), ("/CropBox[100 100 400 600]", "0 0 600 800"), ("", "50 60 650 860"), ("/Rotate 90/CropBox[100 100 400 600]", "0 0 600 800")] { run.say("\(page) \(box): " + told(PdfFile.data(["1 w 110 120 m 210 120 l S BT /F1 20 Tf 150 300 Td (A) Tj ET"], fonts: fonts, box: box, page: page))) }
        // Boxes that are lines, and those that are none.
        func box(_ name: String, _ values: [Double], _ draw: (Double) -> String) { sweep(&run, name, values, tell: { value in let text = told(PdfFile.data([draw(value)])); return text.contains("line") == text.contains("area") ? text : text.contains("line") ? "a line" : "an area" }) }
        box("a box as high as 50, as wide as", steps(0.15, 2, 0.15)) { "100 100 \($0) 50 re f" }; box("a box as wide as 50, as high as", steps(0.15, 2, 0.15)) { "100 100 50 \($0) re f" }; box("a box as wide as 1, as high as", steps(0.5, 5, 0.35)) { "100 100 1 \($0) re f" }; box("a box as high as 1, as wide as", steps(0.5, 5, 0.35)) { "100 100 \($0) 1 re f" }
        box("a thin box that leans by", steps(0, 0.06, 0.01)) { "100 100 m 101 100 l \(101 + $0) 150 l \(100 + $0) 150 l f" }; box("a thin box with a corner higher by", steps(0, 0.06, 0.01)) { "100 100 m 150 100 l 150 101 l 100 \(101 + $0) l f" }
        for text in ["100 100 m 101 100 l 101 150 l f", "100 100 m 101 100 l 101 150 l 100 150 l 100 100 l f", "100 100 m 101 100 l 101 150 l 100 150 l 100.5 100 l f", "100 100 m 101 100 l 101 150 l 100 150 l 100 120 l 100 100 l f", "100 100 m 101 100 101 150 100 150 c f"] { say(text) }
        // Lines drawn twice, as an area and its edges.
        for (name, draw) in [("upright lines", { (by: Double, width: Double, more: Double) in "\(width) w 100 100 m 100 200 l S \(100 + by) 100 m \(100 + by) \(200 + more) l S" }), ("level lines", { "\($1) w 100 100 m 200 100 l S 100 \(100 + $0) m \(200 + $2) \(100 + $0) l S" })] as [(String, (Double, Double, Double) -> String)] {
            func lines(_ text: String) -> String { let text = told(PdfFile.data([text])); return "\(text.components(separatedBy: "line").count - 1) lines" + (text.contains("; line") ? ", the first " + text.components(separatedBy: "; ")[1].components(separatedBy: " ").suffix(2).joined(separator: " ") : "") }
            for width in [0.3, 1, 2.4] { sweep(&run, "\(name) as thick as \(width), beside each other by", steps(0.02, 2.6, 0.13), tell: { let own = lines(draw($0, width, 0)); return own.hasPrefix("1") ? "one line" : own }) }
            sweep(&run, "\(name), the second longer by", steps(-0.6, 0.6, 0.1), tell: { lines(draw(0.5, 1, $0)) })
            run.say("\(name), four of them: " + told(PdfFile.data([draw(0.4, 1, 0) + " " + draw(0.8, 1, 50) + " " + draw(30, 1, 0)])))
        }
        say("0.5 w 100 100 1 50 re B 100 200 50 1 re B 100 300 m 150 320 l S")
    }

    private static func fonts(_ run: inout WholeRun) {
        func say(_ name: String, _ font: String, _ text: String, _ more: [Int: String] = [:]) { run.say("\(name): " + told(PdfFile.data(["BT /F1 20 Tf 100 700 Td \(text) Tj ET"], fonts: ["F1": font], more: more))) }
        let plain = "/Type/Font/Subtype/Type1", wide = "/Type/Font/Subtype/Type0"
        for (name, font, text) in [
            ("no widths", "<<\(plain)/BaseFont/ABCDEF+Opus>>", "(&?Bw\\372\\317)"), ("widths", "<<\(plain)/BaseFont/Helvetica/FirstChar 65/Widths[100 200 300]>>", "(ABCD)"), ("a width that is no number", "<<\(plain)/BaseFont/Helvetica/FirstChar 65/Widths[100 /x 300]>>", "(ABC)"), ("no first letter", "<<\(plain)/BaseFont/Helvetica/Widths[100 200 300]>>", "(ABC)"),
            ("a first letter below 0", "<<\(plain)/BaseFont/Helvetica/FirstChar -1/Widths[100 200 300]>>", "(ABC)"), ("a first letter too high", "<<\(plain)/BaseFont/Helvetica/FirstChar 70000/Widths[100 200 300]>>", "(ABC)"), ("no name", "<<\(plain)>>", "(AB)"), ("no kind", "<</BaseFont/Helvetica>>", "(AB)"),
            ("the letters of a Mac", "<<\(plain)/BaseFont/Opus/Encoding/MacRomanEncoding>>", "(\\317\\372\\305w)"), ("the letters of Windows", "<<\(plain)/BaseFont/Opus/Encoding/WinAnsiEncoding>>", "(\\317\\372\\305w)"), ("a letter that Windows does not have", "<<\(plain)/BaseFont/Helvetica>>", "(\\201A)"),
            ("names of its own", "<<\(plain)/BaseFont/Emmentaler-20/Encoding<</Differences[65/noteheads.s2/clefs.G 70/three/rests.2]>>>>", "(ABFGC)"), ("names after a Mac's letters", "<<\(plain)/BaseFont/Opus/Encoding<</BaseEncoding/MacRomanEncoding/Differences[65/oe]>>>>", "(A\\317)"), ("names of letters", "<<\(plain)/BaseFont/Opus/Encoding<</Differences[65/dotaccent/integral/oe/ampersand/period/Zcaron]>>>>", "(ABCDEF)"), ("names with a text between them", "<<\(plain)/BaseFont/Opus/Encoding<</Differences[65/oe(x)/ampersand]>>>>", "(AB)"), ("names without their list", "<<\(plain)/BaseFont/Opus/Encoding<</BaseEncoding/WinAnsiEncoding>>>>", "(\\317)"),
            ("wide without its parts", "<<\(wide)/BaseFont/Opus>>", "<00260041>"), ("wide", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</DW 400/W[65[100 200]70 72 300 80[150]]>>]>>", "<0041004200430046004800490050>"), ("wide without a usual width", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[65[100 /x 200]]>>]>>", "<00410042004300440045>"),
            ("wide, its table torn", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[65[100]70 72]>>]>>", "<00410046>"), ("wide, backwards", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[72 70 300 65[100]]>>]>>", "<00410046>"), ("wide, far too many", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[0 65536 300 65[100]]>>]>>", "<00410046>"), ("wide, a word in its table", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[/x 65[100]]>>]>>", "<0041>"), ("wide, numbers that are too large", "<<\(wide)/BaseFont/Opus/DescendantFonts[<</W[99999999999 65[100]]>>]>>", "<0041>"), ("wide, its part no dictionary", "<<\(wide)/BaseFont/Opus/DescendantFonts[5]>>", "<0041>")
        ] { say(name, font, text) }
        for (name, table) in [
            ("letter by letter", "2 beginbfchar <41> <E0A4> <42> <00660069> endbfchar"), ("in a row", "1 beginbfrange <41> <43> <E240> endbfrange"), ("a row of its own letters", "1 beginbfrange <41> <43> [<E050> <E062> <E0A4>] endbfrange 1 beginbfchar <44> <E4E5> endbfchar"), ("a row, then another", "3 beginbfrange <41> <41> [<E050>] <42> <42> <E062> <43> <44> <E0A3> endbfrange"),
            ("the last letter of several goes on", "1 beginbfrange <41> <43> <00780041> endbfrange"), ("backwards", "1 beginbfrange <43> <41> <E240> endbfrange"), ("far too many", "1 beginbfrange <0> <10000> <E240> endbfrange"), ("cut off", "2 beginbfchar <41> <E0A4> <42>"), ("a row cut off", "1 beginbfrange <41> <43>"), ("its own letters cut off", "1 beginbfrange <41> <43> [<E050>"), ("no number", "1 beginbfchar <XY> <E0A4> <41> <E050> endbfchar 1 beginbfrange <XY> <41> <E0A4> endbfrange"), ("into letters that are none", "1 beginbfrange <41> <43> <D7FF> endbfrange"), ("without a letter", "1 beginbfchar <41> <> <42> <E050> endbfchar 1 beginbfrange <43> <44> <41> endbfrange"), ("nothing", "")
        ] {
            say("the table, \(name)", "<<\(plain)/BaseFont/Helvetica/ToUnicode 30 0 R>>", "(ABCDE)", [30: PdfFile.stream(table)]); say("the table, \(name), beside names", "<<\(plain)/BaseFont/Emmentaler/Encoding<</Differences[65/oe/clefs.G/ampersand]>>/ToUnicode 30 0 R>>", "(ABCDE)", [30: PdfFile.stream(table)])
            say("the table, \(name), wide", "<<\(wide)/BaseFont/Leland/ToUnicode 30 0 R>>", "<00410042004300440045>", [30: PdfFile.stream(table)])
        }
        run.say("two fonts with one name: " + told(PdfFile.data(["BT /F1 20 Tf 100 700 Td (A) Tj /F2 20 Tf (A) Tj /F1 20 Tf (A) Tj ET"], fonts: ["F1": "<<\(plain)/BaseFont/One/FirstChar 65/Widths[100]>>", "F2": "<<\(plain)/BaseFont/One/FirstChar 65/Widths[900]>>"])))
    }

    // MARK: The pieces of a file

    private static func pieces(_ data: Data, _ pages: [Int]) -> String {
        guard let document = PdfFile.document(data) else { return "no file" }
        let all = EngravedPiece.all(document, pages)
        return all.isEmpty ? "no notes" : all.map { own in
            "\(own.name) (\(own.id)), \(own.about)\(own.sheet.isMinor ? ", minor" : "")\(own.doubts.isEmpty ? "" : ", doubtful: \(own.doubts.map { "\($0 + 1)" }.joined(separator: " "))"), on the pages \(own.pages.map { "\($0 + 1)" }.joined(separator: " ")), \(own.sheet.bars.contains { $0.voices.contains { $0.events.contains { $0.spot != nil } } } ? "with" : "without") places: \(InWords.sheet(own.sheet))"
        }.joined(separator: " // ")
    }
    /// A line of music with so many quarters in each bar, for both hands. `ends`: with a thick line.
    private static func line(_ top: Double, _ bars: [Int], _ time: String? = nil, ends: Bool = false, sharps: Int = 0, last: String = "C3") -> PrintedLines {
        func voice(_ key: String, _ end: String) -> String { bars.enumerated().map { number, count in Array(repeating: key, count: count - 1).map { $0 + ":4" }.joined(separator: " ") + " \(number == bars.count - 1 ? end : key):4" }.joined(separator: " | ") }
        var own = PrintedLines.made(right: 1600, time: time, sharps: sharps, [(0, nil, voice("C5", "C5")), (1, nil, voice("E3", last))], from: 160)
        if ends { own.free(1600); own.bar(1596.5); own.bar(1600, width: 3) }
        return own.lower(top - 100)
    }

    private static func piecesOfAFile(_ run: inout WholeRun) {
        func page(_ lines: [PrintedLines]) -> EngravedInk { var own = lines[0]; for line in lines.dropFirst() { own.add(line) }; return own.ink }
        func say(_ name: String, _ all: [EngravedInk], _ pages: [Int]? = nil) { run.say("\(name): " + pieces(PdfFile.data(all), pages ?? Array(all.indices))) }
        let four = [4, 4, 4], words = { () -> EngravedInk in var own = PrintedLines([]); own.word("Words alone", 100, 100); return own.ink }()
        say("one line", [page([line(100, four, "4/4", ends: true)])])
        for ends in [true, false] { for time in [nil, "4/4", "2/2"] as [String?] {
            say("two lines, the first \(ends ? "ends" : "goes on"), the second with \(time ?? "no metre")", [page([line(100, four, "4/4", ends: ends), line(300, four, time, ends: true)])])
            say("the same on two pages", [page([line(100, four, "4/4", ends: ends)]), page([line(100, four, time, ends: true)])])
        } }
        say("lines without a metre, the first ends", [page([line(100, four, ends: true), line(300, [3, 5, 2])])]); say("without a metre, it goes on", [page([line(100, four), line(300, [3, 5, 2])])]); say("its metre comes later", [page([line(100, four), line(300, four, "4/4"), line(500, four, "4/4")])])
        say("a page of words between", [page([line(100, four, "4/4")]), words, page([line(100, four)])]); say("words alone", [words]); say("the first page left out", [page([line(100, four, "4/4")]), page([line(100, four)])], [1]); say("pages that are not there", [page([line(100, four, "4/4")])], [0, 1, 7]); say("no pages", [page([line(100, four, "4/4")])], []); say("the second page alone, then the first", [page([line(100, four, "4/4", ends: true)]), page([line(100, [3, 3], "3/4", ends: true)])], [1, 0])
        for (sharps, last) in [(0, "C3"), (0, "A2"), (3, "A2"), (3, "F#3"), (-2, "G2"), (-2, "D3")] { say("\(sharps) sharps, the last note \(last)", [page([line(100, four, "4/4", ends: true, sharps: sharps, last: last)])]) }
        say("with fingers", [{ var own = line(100, four, "4/4", ends: true); own.word("3", 176, 78, size: 8); return own.ink }()]); say("with chords", [{ var own = PrintedLines.made(right: 1600, time: "4/4", [(0, nil, "C5+G5:4 C5+E5+G5:4 C5+G5:4 C5:4 | C5+G5:2 B4+D5:2"), (1, nil, "E3:4 C3+G3:4 E3:4 E3:4 | C3+G3:1")], from: 160); own.free(1600); own.bar(1596.5); own.bar(1600, width: 3); return own.ink }()])
        say("one bar", [page([line(100, [4], "4/4", ends: true)])]); say("one page with a note alone", [page([PrintedLines()])])
        // What is not read, and too much that is doubtful.
        func strange(_ change: (inout PrintedLines) -> Void) -> EngravedInk { var own = line(100, four, "4/4", ends: true); change(&own); return own.ink }
        say("a clef with an 8", [strange { $0.sign(.octaveClef, 53, 0, 6) }]); say("a clef with an 8 on the second page", [page([line(100, four, "4/4", ends: true)]), strange { $0.sign(.octaveClef, 53, 0, 6) }])
        say("one staff, then two", [{ var own = two(PrintedLines([100], clefs: "G")); own.add(two(PrintedLines([300, 360], time: nil))); return own.ink }()]); say("one staff", [two(PrintedLines([100], clefs: "G")).ink])
        for (name, bars) in [("one of nine", 9), ("one of ten", 10), ("one of eleven", 11)] { say("bars that are too long, \(name)", [page([line(100, [4, 5] + Array(repeating: 4, count: bars - 2), "4/4", ends: true)])]) }
        say("doubts that change no note", [strange { $0.curve(1000, 40, 1100, 40, high: 4); for number in 0...2 { $0.word("\(number + 1)", 176, 78 - 8 * Double(number), size: 8) } }])
        say("a sign that no note has, of ten bars", [{ var own = line(100, Array(repeating: 4, count: 10), "4/4", ends: true); own.sign(.accidental(-1), 1000, 0, 1); return own.ink }()])
        // The whole tunes once more, through a file.
        for tune in tunes { let own = PrintedLines.made(right: 1000, time: tune.time, sharps: tune.sharps, tune.voices.map { ($0.staff, $0.up, $0.bars) }, from: 105 + 5 * Double(abs(tune.sharps))); let (ink, file) = (read(own), PdfFile.document(PdfFile.data([own.ink]))?.page(at: 1).map { InWords.page(EngravedPage($0)) }); run.say("\(tune.name) from a file: \(ink == file ? "as it was drawn" : file ?? "no page")") }
    }

    private static func barsOfAWrongLength(_ run: inout WholeRun) {
        let whole = Array(repeating: 4, count: 10)
        for bars in [[1] + whole, [1] + whole + [3], whole + [2], [4, 1, 3] + whole, [4, 1, 2] + whole, [4, 1, 4, 3] + whole, [4, 5] + whole, [5] + whole, whole + [5], [1, 3] + whole, [2, 2, 2] + whole, whole + [1, 3], whole + [1, 2], whole + [1, 1, 2], [4, 3] + whole + [1], [4, 1, 5] + whole, whole + [3, 5]] {
            run.say("\(bars.map(String.init).joined(separator: " ")) quarters in 4/4: " + pieces(PdfFile.data([line(100, bars, "4/4", ends: true).ink]), [0]))
        }
        run.say("no metre: " + pieces(PdfFile.data([line(100, [3, 5, 2, 4], ends: true).ink]), [0]))
        // A bar in two parts, one at the end of a line and one at the beginning of the next.
        for (first, second) in [(whole + [1], [3] + whole), (whole + [1], [4] + whole), ([1] + whole, whole)] { run.say("over two lines \(first) \(second): " + pieces(PdfFile.data([{ var own = line(100, first, "4/4"); own.add(line(300, second, ends: true)); return own.ink }()]), [0])) }
        run.say("another metre in the line: " + pieces(PdfFile.data([{ var own = line(100, whole, "4/4"); own.add(line(300, Array(repeating: 3, count: 10), "3/4", ends: true)); return own.ink }()]), [0]))
    }

    private static func packedAndLocked(_ run: inout WholeRun) {
        let font = "<</Type/Font/Subtype/Type1/BaseFont/Helvetica/FirstChar 65/Widths[700 600 500]", fonts = ["F1": font + ">>"], words = "2 w 10 20 m 110 20 l S 10 40 100 50 re f BT /F1 20 Tf 100 700 Td (AB) Tj ET"
        for isPacked in [false, true] { run.say("the commands \(isPacked ? "packed" : "as they are"): " + told(PdfFile.data([words], fonts: fonts, isPacked: isPacked))) }
        func say(_ name: String, _ form: String) { run.say("a form, \(name): " + told(PdfFile.data(["/Form Do 0 0 m 30 0 l S"], more: [20: form], resources: "/XObject<</Form 20 0 R>>"))) }
        let own = "/Type/XObject/Subtype/Form/BBox[0 0 600 800]/Resources<</Font<</F1 \(font)>>>>>>", hex = words.utf8.map { String(format: "%02X", $0) }.joined() + ">"
        say("as it is", PdfFile.stream(words, own)); say("packed", PdfFile.packed(words, own)); say("packed, half of it there", PdfFile.packed(words, own, share: 0.5)); say("packed, none of it there", PdfFile.packed(words, own, share: 0)); say("said to be packed", PdfFile.stream(words, "/Filter/FlateDecode" + own))
        say("in hexadecimal figures", PdfFile.stream(hex, "/Filter/ASCIIHexDecode" + own)); say("packed in a way that is none", PdfFile.stream(words, "/Filter/Strange" + own))
        let table = "2 beginbfchar <41> <E0A4> <42> <E050> endbfchar"
        for (name, own) in [("as it is", PdfFile.stream(table)), ("packed", PdfFile.packed(table)), ("packed, half of it there", PdfFile.packed(table, share: 0.5))] { run.say("the table of letters, \(name): " + told(PdfFile.data(["BT /F1 20 Tf 100 700 Td (AB) Tj ET"], fonts: ["F1": font + "/ToUnicode 30 0 R>>"], more: [30: own]))) }
        // A whole piece; and with a password that nobody gave.
        let ink = line(100, [4, 4], "4/4", ends: true).ink, plain = pieces(PdfFile.data([ink]), [0]), packed = pieces(PdfFile.data([ink], isPacked: true), [0])
        run.say("a piece: \(plain)"); run.say("the same packed: \(packed == plain ? "the same" : packed)")
        for (name, way) in [("a password", "Standard"), ("a lock of another kind", "Strange")] {
            let id = "<00112233445566778899AABBCCDDEEFF>", data = PdfFile.data([ink], lock: "/ID[\(id)\(id)]/Encrypt<</Filter/\(way)/V 1/R 2/P -4/O<\(String(repeating: "5A", count: 32))>/U<\(String(repeating: "A5", count: 32))>>>")
            run.say("with \(name): \(PdfFile.document(data).map { $0.isUnlocked ? "open" : "locked" } ?? "no file"), \(pieces(data, [0]))")
        }
    }

    private static func damagedFiles(_ run: inout WholeRun) {
        let good = PdfFile.data([line(100, [4, 4], "4/4", ends: true).ink])
        for share in [0, 0.02, 0.3, 0.6, 0.9, 0.99] { let own = good.prefix(Int(Double(good.count) * share)); run.say("cut off at \(Int(share * 100)) of 100: " + pieces(Data(own), [0])) }
        for (name, old, new) in [("no page", "/Type/Page/", "/Type/Pege/"), ("no commands", "/Contents", "/Cantents"), ("no fonts", "/Font<<", "/Fant<<"), ("no table of letters", "/ToUnicode", "/TaUnicode"), ("no sheets", "/Kids", "/Kods"), ("no root", "/Root", "/Raat"), ("a command that is none", " Tm <", " Xm <"), ("numbers of another kind", "0.500 w", "(0.5) w")] {
            run.say("\(name): " + pieces(Data(String(decoding: good, as: UTF8.self).replacingOccurrences(of: old, with: new).utf8), [0]))
        }
        run.say("no file at all: " + pieces(Data("This is a letter.".utf8), [0]))
    }
}
private extension PrintedLines {
    func lower(_ by: Double) -> PrintedLines {
        var out = self
        for index in ink.glyphs.indices { out.ink.glyphs[index].at.y += by }
        for index in ink.strokes.indices { out.ink.strokes[index].from.y += by; out.ink.strokes[index].to.y += by }
        for index in ink.shapes.indices { out.ink.shapes[index].points = ink.shapes[index].points.map { CGPoint(x: $0.x, y: $0.y + by) } }
        return out
    }
}

// MARK: - Beside the known piece

extension PdfRunTests {
    /// Eight bars, none like another.
    private static let bars = [("C5:4 D5:4 E5:4 F5:4", "C3:1"), ("G5:4 F5:4 E5:4 D5:4", "G3:1"), ("E5:8 F5:8 G5:4 A5:2", "C3:2 E3:2"), ("B4:2 C5+E5:2", "F3:2 G3:2"), ("A4:4. B4:8 C5:2", "A2:1"), ("D5:4 r:4 F#5:2", "D3:4 A3:4 D3:2"), ("G5:1", "G2:1"), ("C5:4 G4:4 E4:4 C4:4", "C3:4 E3:4 G3:4 C4:4")]
    private static func piece(_ order: [Int], sharps: Int = 0) -> Sheet { order.isEmpty ? Sheet() : sheet([(0, order.map { bars[$0].0 }.joined(separator: " | ")), (1, order.map { bars[$0].1 }.joined(separator: " | "))], sharps: sharps) }
    private static func put(_ sheet: inout Sheet, _ bar: Int, _ voice: Int, _ text: String) { sheet.bars[bar].voices[voice].events = text.isEmpty ? [Sheet.Event(length: .init(type: 0))] : events(text) }

    private static func told(_ found: (changes: [ScanRepair.Change], doubts: [ScanRepair.Change])) -> String {
        func each(_ own: ScanRepair.Change) -> String { "\(own.id) \(own.kind), bars \(own.bars.lowerBound + 1) to \(own.bars.upperBound + 1), \(own.staff == 0 ? "right" : "left"): \(own.text) Was \(own.swap.map { InWords.bar($0.was) } ?? "-"), is \(own.swap.map { InWords.bar($0.now) } ?? "-")" }
        return found.changes.isEmpty && found.doubts.isEmpty ? "nothing" : (found.changes.map { "changed " + each($0) } + found.doubts.map { "marked " + each($0) }).joined(separator: "; ")
    }

    private static func knownBars(_ run: inout WholeRun) {
        func say(_ name: String, _ read: Sheet, _ known: Sheet) {
            let (pairs, agreement) = KnownPiece.bars(read, known)
            run.say("\(name): \(pairs.sorted { $0.key < $1.key }.map { "\($0.key + 1)=\($0.value + 1)" }.joined(separator: " ")), \(figure(agreement)) the same")
        }
        let all = Array(0..<8)
        for (read, known) in [(all, all), (Array(2..<5), all), (all, Array(2..<5)), ([0, 1, 3, 4], all), ([0, 1, 2, 2, 3], all), ([7, 0, 1, 2], all), ([0, 1, 2, 7], [0, 1, 2, 3]), ([2], all), ([7, 7, 7], [0, 1]), ([], all), (all, []), ([], []), ([0, 1, 0, 1], [0, 1, 2, 0, 1, 3]), ([3, 2, 1, 0], [0, 1, 2, 3]), ([5, 6], [6, 5]), ([0, 1, 2, 3, 4, 5, 6, 7, 0], all)] { say("bars \(read.map { $0 + 1 }) of \(known.map { $0 + 1 })", piece(read), piece(known)) }
        for (name, change) in [
            ("a wrong note", { put(&$0, 1, 0, "G5:4 F5:4 E5:4 C5:4") }), ("a bar of rests", { put(&$0, 3, 0, ""); put(&$0, 3, 1, "") }), ("two bars of rests", { for bar in 3...4 { put(&$0, bar, 0, ""); put(&$0, bar, 1, "") } }), ("the hands changed", { let own = $0.bars[2].voices; put(&$0, 2, 0, "C3:2 E3:2"); $0.bars[2].voices[1].events = own[0].events }),
            ("small notes", { put(&$0, 0, 0, "B4:8g C5:4 D5:4 E5:4 F5:4") }), ("a note on the other staff", { $0.bars[0].voices[1].events[0].pitches[0].isAcross = true }), ("one key twice in a bar", { put(&$0, 0, 0, "C5:4 C5:4 C5:4 C5:4") }), ("many more notes", { put(&$0, 2, 0, "E5:16 F5:16 E5:16 F5:16 E5:16 F5:16 E5:16 F5:16 G5:4 A5:4") })
        ] as [(String, (inout Sheet) -> Void)] { var own = piece(all); change(&own); say(name, own, piece(all)); say("\(name), the other way round", piece(all), own) }
        for bar in 0..<8 { for hand in 0...1 { run.say("keys of bar \(bar + 1), \(hand == 0 ? "right" : "left"): \(KnownPiece.keys(piece(all), bar, hand))") } }
    }

    /// The notes of a sheet as a recording has them.
    private static func heard(_ sheet: Sheet, apart: Double = 0) -> [Identifier.Note] {
        sheet.bars.indices.flatMap { bar in sheet.bars[bar].voices.flatMap { voice -> [Identifier.Note] in
            let starts = Sheet.starts(voice.events, bar: sheet.ticks(of: bar))
            return zip(voice.events, starts).flatMap { event, start in event.pitches.enumerated().map { .init(time: Double(sheet.begins[bar] + start) / 960 + apart * Double($0.offset), key: $0.element.key, length: 0.4) } }
        } }
    }

    private static func knownNotes(_ run: inout WholeRun) {
        func say(_ name: String, _ read: Sheet, _ notes: [Identifier.Note]) {
            let found = KnownPiece.bars(read, notes: notes)
            run.say("\(name): \(found.places.map { [$0.x, $0.y] }.sorted { $0.lexicographicallyPrecedes($1) }.map { "\($0[0] + 1)@\($0[1])" }.joined(separator: " ")): \(found.sheet == read ? "as read" : InWords.sheet(found.sheet))")
        }
        let all = piece([0, 1, 2, 3, 7])
        say("the same", all, heard(all)); say("no notes", all, []); say("nothing read", piece([]), heard(all)); say("rests alone", sheet([(0, "r:1")]), heard(all)); say("the same, its chords broken", all, heard(all, apart: 0.02))
        say("from the middle on", piece([2, 3]), heard(piece(Array(0..<8)))); say("more than the piece has", piece(Array(0..<8)), heard(piece([2, 3]))); say("another piece", piece([0, 1]), heard(sheet([(0, "Ab3:4 Bb3:4 Db4:4 Ab3:4 | Gb3:1")])))
        for (name, change) in [
            ("a half step up", { put(&$0, 1, 0, "G5:4 F#5:4 E5:4 D5:4") }), ("a half step down", { put(&$0, 1, 0, "G5:4 F5:4 Eb5:4 D5:4") }), ("a step up", { put(&$0, 1, 0, "G5:4 G5:4 E5:4 D5:4") }), ("a third up", { put(&$0, 1, 0, "G5:4 A5:4 E5:4 D5:4") }), ("a double sharp", { put(&$0, 0, 0, "C5:4 D5:4 E5:4 G5:4") }), ("a note more in a chord", { put(&$0, 3, 0, "B4:2 C5+E5+G5:2") }), ("a note fewer in a chord", { put(&$0, 3, 0, "B4:2 C5:2") }),
            ("both notes of a chord otherwise", { put(&$0, 3, 0, "B4:2 D5+F5:2") }), ("a note more in the left hand", { put(&$0, 2, 1, "C3+G3:2 E3:2") }), ("one struck twice", { put(&$0, 1, 0, "G5:4 F5:8 F5:8 E5:4 D5:4") }), ("one fewer", { put(&$0, 1, 0, "G5:4 F5:4 E5:2") }), ("a bar fewer", { $0.bars.remove(at: 2) }), ("a bar more", { $0.bars.insert($0.bars[3], at: 1) }), ("all of a chord otherwise", { put(&$0, 1, 0, "Ab4:4 F5:4 E5:4 D5:4"); put(&$0, 1, 1, "Bb2:1") })
        ] as [(String, (inout Sheet) -> Void)] {
            var known = all
            change(&known)
            say("the piece has \(name)", all, heard(known)); say("read with \(name)", known, heard(all))
            var signed = known; signed.bars[0].sharps = 3
            say("read with \(name), in three sharps", signed, heard(all))
        }
        var across = all
        across.bars[1].voices[1] = Sheet.Voice(staff: 1, events: events("G4:2 G3:2")); across.bars[1].voices[1].events[0].pitches[0].isAcross = true
        var more = across; more.bars[1].voices[1].events[0].pitches.append(pitch("B4")); more.bars[1].voices[1].events[0].pitches[0].step += 1
        say("a note on the other staff", across, heard(more))
        var small = all; put(&small, 1, 0, "A5:8g G5:4 F5:4 E5:4 D5:4"); say("a small note", small, heard(all))
        for alter in [-2, -1, 1, 2] { for up in [-2, -1, 1, 2] { var read = all; read.bars[0].voices[0].events[1].pitches[0].alter = alter; var known = read; known.bars[0].voices[0].events[1].pitches[0].alter = alter + up; say("read \(alter), the piece \(up) from it", read, heard(known)) } }
    }

    private static func knownAndRead(_ run: inout WholeRun) {
        let all = piece([0, 1, 2, 3, 4, 7])
        for (name, change) in [
            ("nothing otherwise", { _, _ in }), ("a short note for a long one", { read, _ in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4") }), ("a long one for a short one", { read, _ in put(&read, 2, 0, "E5:4 F5:8 G5:4 A5:2") }), ("a note left out", { read, _ in put(&read, 1, 0, "G5:4 F5:4 D5:4") }), ("a note too many", { read, _ in put(&read, 1, 0, "G5:4 F5:4 E5:4 E5:8 D5:4") }), ("a rest for a note", { read, _ in put(&read, 1, 0, "G5:4 r:4 E5:4 D5:4") }), ("a rest of the wrong length", { read, _ in put(&read, 1, 0, "G5:4 r:8 E5:4 D5:4") }),
            ("a wrong note", { read, _ in put(&read, 1, 0, "G5:4 A5:4 E5:4 D5:4") }), ("the octave above", { read, _ in put(&read, 1, 0, "G5:4 F6:4 E5:4 D5:4") }), ("the octave below", { read, _ in put(&read, 1, 0, "G5:4 F4:4 E5:4 D5:4") }), ("a sharp too many", { read, _ in put(&read, 1, 0, "G5:4 F#5:4 E5:4 D5:4") }), ("a sharp too few", { _, known in put(&known, 1, 0, "G5:4 F#5:4 E5:4 D5:4") }), ("a flat for a sharp", { read, known in put(&read, 1, 0, "G5:4 Fb5:4 E5:4 D5:4"); put(&known, 1, 0, "G5:4 F#5:4 E5:4 D5:4") }), ("a sharp that holds", { read, known in put(&read, 1, 0, "F#5:4 F5:4 E5:4 D5:4"); put(&known, 1, 0, "F#5:4 F#5:4 E5:4 D5:4") }),
            ("one of a chord left out", { read, _ in put(&read, 3, 0, "B4:2 C5:2") }), ("one too many in a chord", { read, _ in put(&read, 3, 0, "B4:2 C5+E5+A5:2") }), ("the other hand has it", { read, _ in put(&read, 2, 1, "C3+G5:2 E3:2"); put(&read, 2, 0, "E5:8 F5:8 r:4 A5:2") }), ("a wrong note in each hand", { read, _ in put(&read, 1, 0, "G5:4 A5:4 E5:4 D5:4"); put(&read, 1, 1, "A3:1") }), ("four wrong notes", { read, _ in put(&read, 1, 0, "A5:4 G5:4 F5:4 C5:4") }), ("both hands too short", { read, _ in put(&read, 2, 0, "E5:8 F5:8 G5:4 A5:4"); put(&read, 2, 1, "C3:4 E3:2") }),
            ("the left hand alone too long", { read, _ in put(&read, 2, 1, "C3:2 E3:2.") }), ("a bar that was mended", { read, _ in read.bars[1].isRepaired = true; put(&read, 1, 0, "G5:4. F5:8 E5:4 D5:4") }), ("a bar that was mended and is right", { read, _ in read.bars[1].isRepaired = true }), ("a metre that was read there", { read, _ in read.bars[1].time = Sheet.Time(beats: 3, unit: 4); put(&read, 1, 0, "G5:4 F5:4 E5:4"); put(&read, 1, 1, "G3:2."); read.bars[2].time = Sheet.Time() }), ("the piece changes its metre", { read, known in known.bars[1].time = Sheet.Time(beats: 3, unit: 4); put(&known, 1, 0, "G5:4 F5:4 E5:4"); put(&known, 1, 1, "G3:2."); known.bars[2].time = Sheet.Time(); put(&read, 1, 0, "G5:4 F5:4 E5:4") }),
            ("a bar with its own length", { read, _ in read.bars[1].ticks = 1440; put(&read, 1, 0, "G5:4 F5:4 E5:4"); put(&read, 1, 1, "G3:2.") }), ("a length in both", { read, known in for (number, _) in [0, 1].enumerated() { if number == 0 { read.bars[1].ticks = 960 } else { known.bars[1].ticks = 1440 } }; put(&read, 1, 0, "G5:4 F5:4"); put(&read, 1, 1, "G3:2"); put(&known, 1, 0, "G5:4 F5:4 E5:4"); put(&known, 1, 1, "G3:2.") }),
            ("the lengths otherwise, all full", { read, _ in put(&read, 1, 0, "G5:4. F5:8 E5:4 D5:4") }), ("only a rest is missing", { read, known in put(&read, 1, 0, "G5:4 F5:4 E5:4"); put(&known, 1, 0, "G5:4 F5:4 E5:4 r:4") }), ("the piece is not full there", { read, known in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4"); put(&known, 1, 0, "G5:4 F5:4 E5:4") }),
            ("two voices in the piece", { read, known in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4"); known.bars[1].voices.insert(Sheet.Voice(staff: 0, events: events("B4:1")), at: 1); read.bars[1].voices.insert(Sheet.Voice(staff: 0, events: events("B4:1")), at: 1) }), ("two voices read, one in the piece", { read, _ in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4"); read.bars[1].voices.append(Sheet.Voice(staff: 0, events: events("G4:2 G4:4"))) }), ("the second voice alone is otherwise", { read, known in for one in [0, 1] { let voice = Sheet.Voice(staff: 0, events: events(one == 0 ? "B4:2 G4:2" : "B4:2 A4:2")); if one == 0 { read.bars[1].voices.append(voice) } else { known.bars[1].voices.append(voice) } } }),
            ("a voice through both hands", { read, known in put(&read, 1, 1, "G4:4 G3:4 B3:4"); put(&known, 1, 1, "G4:4 G3:4 B3:4 D4:4"); read.bars[1].voices[1].events[0].pitches[0].isAcross = true; known.bars[1].voices[1].events[0].pitches[0].isAcross = true }), ("one note of a chord on the other staff", { read, known in put(&known, 1, 1, "G3+B4:1"); known.bars[1].voices[1].events[0].pitches[1].isAcross = true }),
            ("small notes in both", { read, known in put(&read, 1, 0, "A5:8g G5:4 F5:8 E5:4 D5:4"); put(&known, 1, 0, "B5:8g G5:4 F5:4 E5:4 D5:4") }), ("small notes in the piece alone", { read, known in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4"); put(&known, 1, 0, "A5:8g G5:4 F5:4 E5:4 D5:4") }), ("a small note with a sharp", { read, known in put(&read, 1, 0, "A#5:8g G5:4 F5:4 E5:4 D5:4"); put(&known, 1, 0, "A5:8g G5:4 F5:4 E5:4 D5:4") }), ("a sharp after a small note", { read, known in put(&read, 1, 0, "F#5:8g F5:4 F5:4 E5:4 D5:4"); put(&known, 1, 0, "F#5:8g F#5:4 F5:4 E5:4 D5:4") }),
            ("fingers and signs that were read", { read, _ in put(&read, 1, 0, "G5:4' F5:8> E5:4( D5:4)"); read.bars[1].voices[0].events[2].pitches[0].finger = "3"; read.bars[1].voices[0].events[0].pitches[0].finger = "5" }), ("ties in the piece", { read, known in put(&read, 1, 0, "G5:4 G5:8 E5:4 D5:4"); put(&known, 1, 0, "G5:4~ G5:4 E5:4 D5:4") }), ("two notes of the piece where one was read", { read, known in put(&read, 1, 0, "G5:4' E5:4 D5:4"); put(&known, 1, 0, "G5:4 G5:4 E5:4 D5:4") }), ("a silence", { read, known in put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4"); for one in [0, 1] { var voice = Sheet.Voice(staff: 0, events: events("B4:2")); var gap = Sheet.Event(); gap.gap = 960; voice.events.insert(gap, at: 0); if one == 0 { read.bars[1].voices.append(voice) } else { known.bars[1].voices.append(voice) } } }),
            ("an octave line", { read, _ in read.bars[1].octaves = [.init(staff: 0, from: 0, to: 960, up: 1)]; put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4") }), ("double signs", { read, known in read.bars[1].voices[0].events[1].pitches[0].alter = 2; known.bars[1].voices[0].events[1].pitches[0].alter = -2 }), ("a bar that the piece has not", { read, _ in read.bars.insert(read.bars[0], at: 3); read.bars[3].time = nil }), ("empty bars", { read, known in for hand in 0...1 { put(&read, 1, hand, ""); put(&known, 1, hand, "") } }), ("notes for a rest of the bar", { read, known in put(&known, 1, 1, ""); put(&read, 1, 0, "G5:4 F5:8 E5:4 D5:4") })
        ] as [(String, (inout Sheet, inout Sheet) -> Void)] {
            var read = all, known = all
            change(&read, &known)
            Log.on = true
            run.say("\(name): " + told(KnownPiece.compared(read, with: known, [], first: 10)))
            Log.on = false
            run.say("\(name), notes alone: " + told(KnownPiece.compared(read, with: known, [], first: 10, hasLengths: false)))
            // Another score, and a recording, that have it as the page does, and as the piece does.
            for (who, sheet) in [("the page", read), ("the piece", known)] { for isTyped in [true, false] where read.bars.count == known.bars.count {
                let places = Set(sheet.bars.indices.flatMap { bar in (0..<4).map { SIMD2(bar, 480 * $0) } })
                run.say("\(name), \(isTyped ? "a score" : "a recording") beside \(who): " + told(KnownPiece.compared(read, with: known, [], first: 10, others: [.init(sheet: sheet, places: places, isTyped: isTyped)])))
            } }
            for bar in read.bars.indices where KnownPiece.isOdd(read, bar) { run.say("bar \(bar + 1) is odd") }
        }
        let read = { () -> Sheet in var own = all; put(&own, 1, 0, "G5:4 A5:4 E5:4 D5:4"); return own }()
        for (name, places) in [("there", [SIMD2(1, 480)]), ("elsewhere", [SIMD2(1, 0)]), ("nowhere", [])] { run.say("a recording that says something \(name): " + told(KnownPiece.compared(read, with: all, [], first: 0, others: [.init(sheet: read, places: Set(places), isTyped: false)]))) }
        // Sheets of every kind, one note of a bar too short or left out.
        for made in MadeSheets.all { for (name, change) in [("nothing otherwise", { _ in }), ("half as long", { $0.length.type = $0.length.type == 0 ? 2 : 2 * $0.length.type }), ("twice as long", { $0.length.type = max(1, $0.length.type / 2) }), ("no note", { $0.pitches = [] })] as [(String, (inout Sheet.Event) -> Void)] {
            let whole = made.make(); var read = whole
            for bar in read.bars.indices.prefix(3) { if let voice = read.bars[bar].voices.indices.first(where: { read.bars[bar].voices[$0].events.contains { !$0.pitches.isEmpty && !$0.isGrace } }), let event = read.bars[bar].voices[voice].events.firstIndex(where: { !$0.pitches.isEmpty && !$0.isGrace }) { change(&read.bars[bar].voices[voice].events[event]) } }
            let found = KnownPiece.compared(read, with: whole, [], first: 0)
            run.say("\(made.name), \(name): " + (found.changes.isEmpty && found.doubts.isEmpty ? "nothing" : (found.changes + found.doubts).map { "\($0.text) \($0.swap.map { InWords.bar($0.now) } ?? "")" }.joined(separator: "; ")))
        } }
        // How much may be otherwise.
        for count in 0...6 { var own = all; for number in 0..<count { own.bars[number % 6].voices[0].events[0].pitches[0].step += 9 }; run.say("\(count) notes otherwise: " + told(KnownPiece.compared(own, with: all, [], first: 0))) }
    }

    // MARK: The picture beside it

    /// Figures of a picture by tenths: what is drawn differs a little from one version of the system to the next.
    private static func tenth(_ value: Double?) -> String { value.map { String(format: "%.1f", $0 + 0) } ?? "-" }
    private static func eye(_ page: PrintedPage, _ top: Double = 0) -> KnownPiece.Eye? { KnownPiece.Eye(page.picture(), top: top) }

    private static func knownSigns(_ run: inout WholeRun) {
        Log.on = false
        let u = PrintedPage.u
        for (drawn, code) in [("nothing", nil), ("a flat", 0xE260), ("a natural", 0xE261), ("a sharp", 0xE262), ("a double sharp", 0xE263), ("a double flat", 0xE264)] as [(String, UInt16?)] {
            let page = PrintedPage()
            if let code { page.sign(code, PrintedPage.x(0, 480) - 1.75 * u, PrintedPage.y(0, 0, 6)) }
            guard let eye = eye(page), let rows = eye.rows(page.sheet, 0, 0) else { run.say("\(drawn): no staves"); continue }
            for step in 34...38 { run.say("\(drawn) before \(step): " + eye.signs(step, near: PrintedPage.x(0, 480), rows).sorted { $0.key < $1.key }.map { "\($0.key) \(tenth($0.value))" }.joined(separator: ", ")) }
            for isOdd in [false, true] { for was in -2...2 { for now in -2...2 where was != now {
                var read = page.sheet, known = read
                read.bars[0].voices[0].events[1].pitches[0].alter = was; read.bars[0].isRepaired = isOdd
                known.bars[0].voices[0].events[1].pitches[0].alter = now
                let found = KnownPiece.compared(read, with: known, [eye], first: 0)
                run.say("\(drawn) drawn, \(was) read, \(now) in the piece\(isOdd ? ", the bar mended" : ""): \(found.changes.map(\.text) + found.doubts.map(\.text))")
            } } }
            for alter in -1...2 { var own = page.sheet; own.bars[0].voices[0].events[1].pitches[0].alter = alter; run.say("\(drawn) drawn, \(alter) in both: " + KnownPiece.agreed(own, 0, own, 0, 0, eye).map { "\($0.alter): " + $0.signs.sorted { $0.key < $1.key }.map { "\($0.key) \(tenth($0.value))" }.joined(separator: ", ") }.joined(separator: "; ")) }
        }
        // The sign may stand nearer and farther, higher and lower.
        sweep(&run, "a sharp before the head by", steps(0.2, 6.2, 0.5), tell: { by in
            let page = PrintedPage()
            page.sign(0xE262, PrintedPage.x(0, 480) - by * u, PrintedPage.y(0, 0, 6))
            guard let eye = eye(page), let rows = eye.rows(page.sheet, 0, 0) else { return "no staves" }
            return tenth(eye.signs(36, near: PrintedPage.x(0, 480), rows)[1])
        })
    }

    private static func knownHeads(_ run: inout WholeRun) {
        Log.on = false
        for drawn in [[6], [9], [4, 8], [Int]()] {
            let page = PrintedPage(right: [[5, nil, 7, 6], [7, 6, 5, 6]])
            let event = page.note(0, 0, 480, drawn.isEmpty ? [20] : drawn), low = Sheet.Clef.treble.low
            page.change { $0.bars[0].voices[0].events.insert(event, at: 1) }
            guard let eye = eye(page) else { run.say("no staves"); continue }
            func sheet(_ heights: [Int]?) -> Sheet {
                var own = page.sheet
                guard let heights else { var gap = Sheet.Event(); gap.gap = 480; own.bars[0].voices[0].events[1] = gap; return own }
                own.bars[0].voices[0].events[1].pitches = heights.map { .init(step: low + $0, alter: 0) }
                own.bars[0].voices[0].events[1].spot = CGPoint(x: PrintedPage.x(0, 480), y: PrintedPage.y(0, 0, heights.first ?? 4))
                return own
            }
            for isOdd in [false, true] { for was in [[6], [5], [9], [4, 8], [4], [], nil] as [[Int]?] { for now in [[6], [5], [9], [4, 8], [4], []] where was != now {
                var read = sheet(was)
                read.bars[0].isRepaired = isOdd
                let found = KnownPiece.compared(read, with: sheet(now), [eye], first: 0)
                run.say("drawn \(drawn), read \(was.map { $0.isEmpty ? "a rest" : "\($0)" } ?? "nothing"), in the piece \(now)\(isOdd ? ", the bar mended" : ""): \((found.changes + found.doubts).map { "\($0.text) \($0.swap.map { InWords.bar($0.now) } ?? "")" })")
            } } }
        }
        // A rest was read where a head stands; the other voice has that key, at the same head or farther on.
        for by in [0.0, 6, 40] {
            let page = PrintedPage(), at = CGPoint(x: PrintedPage.x(0, 480), y: PrintedPage.y(0, 0, 6))
            guard let eye = eye(page) else { run.say("no staves"); continue }
            var known = page.sheet
            known.bars[0].voices.append(Sheet.Voice(staff: 0, events: events("r:4 r:16 D5:16 r:8 r:2")))
            known.bars[0].voices[2].events[2].spot = CGPoint(x: at.x + by, y: at.y)
            var read = known
            read.bars[0].voices[0].events[1].pitches = []
            run.say("a rest for a note, the same key in the other voice \(Int(by)) beside it: " + told(KnownPiece.compared(read, with: known, [eye], first: 0)))
        }
        // All that is otherwise, one by one.
        let page = PrintedPage(), other = { () -> Sheet in var own = page.sheet; own.bars[0].voices[0].events[1].pitches[0].step += 2; own.bars[0].voices[0].events[2].pitches.append(.init(step: 39, alter: 0)); own.bars[0].voices[1].events[0].pitches[0].alter = 1; own.bars[1].voices[0].events[3].pitches = []; return own }()
        for (name, read, known) in [("read", page.sheet, other), ("the other way round", other, page.sheet)] { for bar in 0...1 { for hand in 0...1 { for eye in [eye(page), nil] {
            run.say("\(name), bar \(bar + 1), \(hand == 0 ? "right" : "left")\(eye == nil ? ", no picture" : ""): " + KnownPiece.differences(read, bar, known, bar, hand, eye).map { own in
                "\(own.kind) at \(own.tick), read \(own.read.map(InWords.pitch) ?? "-") \(tenth(own.atRead)), known \(own.known.map(InWords.pitch) ?? "-") \(tenth(own.atKnown))\(own.isRest ? ", a rest" : "")\(own.isSmall ? ", small" : "")\(own.isThere ? ", it is there" : "")\(own.readNeeds ? ", read needs a sign" : "")\(own.knownNeeds ? ", known needs a sign" : ""), signs \(own.signs.sorted { $0.key < $1.key }.map { "\($0.key) \(tenth($0.value))" }.joined(separator: " ")), event \(own.event.map { "\($0.voice).\($0.event).\($0.pitch.map(String.init) ?? "-")" } ?? "-")"
            }.joined(separator: "; "))
        } } } }
    }

    private static func placesInThePicture(_ run: inout WholeRun) {
        Log.on = false
        let page = PrintedPage(right: [[5, 6, 7, 6], [7, 6, 5, 6], [5, 9, 7, 3], [1, 2, 3, 4]], left: [[2, 3, 2, 1], [1, 2, 3, 2], [5, 6, 7, 8], [2, 3, 2, 1]])
        guard let eye = eye(page) else { return run.say("no staves") }
        func rows(_ sheet: Sheet, _ bar: Int, _ hand: Int, _ eye: KnownPiece.Eye) -> String { eye.rows(sheet, bar, hand).map { own in "step 30 at \(Int((own.y(30, 200) / 3).rounded()) * 3) and \(Int((own.y(30, 900) / 3).rounded()) * 3)" } ?? "not found" }
        for bar in 0..<4 { for hand in 0...1 { run.say("bar \(bar + 1), \(hand == 0 ? "right" : "left"): " + rows(page.sheet, bar, hand, eye)) } }
        // How much a head stands on each step at each beat.
        for hand in 0...1 { if let own = eye.rows(page.sheet, 0, hand) { for beat in 0..<4 { run.say("heads at beat \(beat + 1), \(hand == 0 ? "right" : "left"): " + ((hand == 0 ? 29 : 17)...(hand == 0 ? 41 : 29)).map { "\($0) \(tenth(eye.head($0, near: PrintedPage.x(0, 480 * beat), own)))" }.joined(separator: ", ")) } } }
        // Notes that stand elsewhere than they were read, all of them or one.
        func moved(_ by: Double, bars: [Int] = [0, 1, 2, 3], _ change: (inout Sheet) -> Void = { _ in }) -> Sheet {
            var own = page.sheet
            for bar in bars { for voice in own.bars[bar].voices.indices { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot!.y += by } } }
            change(&own)
            return own
        }
        for hand in 0...1 { sweep(&run, "all \(hand == 0 ? "right" : "left") lower by", steps(-60, 60, 5), tell: { rows(moved($0), 1, hand, eye) }) }
        sweep(&run, "one bar lower by", steps(-60, 60, 5), tell: { rows(moved($0, bars: [1]), 1, 0, eye) })
        for (name, change) in [
            ("no places", { for bar in 0..<4 { for voice in 0...1 { for event in 0..<4 { $0.bars[bar].voices[voice].events[event].spot = nil } } } }), ("one place in each bar", { for bar in 0..<4 { for voice in 0...1 { for event in 1..<4 { $0.bars[bar].voices[voice].events[event].spot = nil } } } }), ("another clef in the bar", { $0.bars[1].clefs = [Sheet.Clef(staff: 0, tick: 960, sign: "F", line: 4)] }), ("another clef for the other hand", { $0.bars[1].clefs = [Sheet.Clef(staff: 1, tick: 960, sign: "G", line: 2)] }),
            ("another clef from the bar on", { $0.bars[1].clefs = [Sheet.Clef(staff: 0, sign: "F", line: 4)] }), ("another clef in the bar before", { $0.bars[0].clefs = [Sheet.Clef(staff: 0, tick: 960, sign: "F", line: 4)]; $0.bars[1].clefs = [Sheet.Clef(staff: 0)] }), ("all notes wrong", { for event in 0..<4 { $0.bars[1].voices[0].events[event].pitches[0].step += 1 } }), ("one wrong", { $0.bars[1].voices[0].events[1].pitches[0].step += 3 }),
            ("chords", { for event in 0..<4 { $0.bars[1].voices[0].events[event].pitches.append(.init(step: 44, alter: 0)) } }), ("an octave line", { $0.bars[1].octaves = [.init(staff: 0, from: 0, to: 1920, up: 1)]; for event in 0..<4 { $0.bars[1].voices[0].events[event].pitches[0].step += 7 } }), ("no notes in the bar", { for voice in 0...1 { $0.bars[1].voices[voice].events = [Sheet.Event(length: .init(type: 0))] } }), ("none for this hand", { $0.bars[1].voices[0].events = [Sheet.Event(length: .init(type: 0))] })
        ] as [(String, (inout Sheet) -> Void)] { for by in [0.0, 30] { let own = moved(by, change); run.say("\(name)\(by == 0 ? "" : ", all lower"): " + (0...1).map { rows(own, 1, $0, eye) }.joined(separator: "; ")) } }
        if let low = KnownPiece.Eye(page.picture(), top: 500) { run.say("the second page: " + rows(moved(500), 1, 0, low) + ", as if on the first: " + rows(moved(0), 1, 0, low)) }
        let white = CGContext(data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!.makeImage()!
        run.say("a picture without staves: \(KnownPiece.Eye(white) == nil ? "none" : "one")")
        // Two pages: each bar looks into its own.
        var both = page.sheet, known = both
        known.bars[2].voices[0].events[1].pitches[0].step -= 1
        both.bars[2].voices[0].events[1].pitches[0].step -= 3
        run.say("two pages: " + told(KnownPiece.compared(both, with: known, [eye, KnownPiece.Eye(page.picture(), top: 900)].compactMap { $0 }, first: 0))); run.say("the page below alone: " + told(KnownPiece.compared(both, with: known, [KnownPiece.Eye(page.picture(), top: 900)].compactMap { $0 }, first: 0)))
    }

    /// A page as it lies before a camera; the places of its notes go with it.
    @MainActor private struct Photo {
        let picture: CGImage
        private(set) var sheet: Sheet
        /// Where a point of the page is on it.
        let at: (Double, Double) -> CGPoint

        /// `turned`: to the left, by so many degrees. `worn`: in these rows the lines of the staves are gone. `shade`: so much darker in the lower right corner. `shadow`: so much darker in the right half. `cut`: only these rows are on it.
        init(_ page: PrintedPage, turned: Double = 0, worn: Range<Int> = 0..<0, shade: Double = 0, shadow: Double = 0, cut: Range<Int>? = nil) {
            let flat = page.picture(), wide = flat.width, high = flat.height, whole = CGRect(x: 0, y: 0, width: wide, height: high)
            func sheet() -> CGContext { CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)! }
            let clean = sheet(), out = sheet()
            clean.draw(flat, in: whole)
            // A line is thin from above to below, a head is not.
            let points = clean.data!.assumingMemoryBound(to: UInt8.self), row = clean.bytesPerRow
            for x in 0..<wide {
                var y = worn.lowerBound
                while y < worn.upperBound {
                    var end = y
                    while end < high, points[end * row + x] < 250 { end += 1 }
                    if end - y <= 4 { for line in y..<end { points[line * row + x] = 255 } }
                    y = end + 1
                }
            }
            out.setFillColor(gray: 1, alpha: 1)
            out.fill(whole)
            out.interpolationQuality = .high
            out.saveGState()
            out.translateBy(x: whole.midX, y: whole.midY)
            out.rotate(by: turned * .pi / 180)
            out.draw(clean.makeImage()!, in: whole.offsetBy(dx: -whole.midX, dy: -whole.midY))
            out.restoreGState()
            out.setBlendMode(.multiply)
            if shade > 0, let light = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1 - shade, alpha: 1)] as CFArray, locations: nil) { out.drawLinearGradient(light, start: CGPoint(x: 0, y: high), end: CGPoint(x: wide, y: 0), options: []) }
            if shadow > 0 { out.setFillColor(gray: 1 - shadow, alpha: 1); out.fill(CGRect(x: wide / 2, y: 0, width: wide - wide / 2, height: high)) }
            let all = out.makeImage()!, above = Double(cut?.lowerBound ?? 0), (sine, cosine) = (sin(turned * .pi / 180), cos(turned * .pi / 180)), middle = (x: Double(wide) / 2, y: Double(high) / 2)
            picture = cut.flatMap { all.cropping(to: CGRect(x: 0, y: $0.lowerBound, width: wide, height: $0.count)) } ?? all
            at = { x, y in
                let (a, b) = (x - middle.x, middle.y - y)
                return CGPoint(x: middle.x + a * cosine - b * sine, y: middle.y - a * sine - b * cosine - above)
            }
            self.sheet = page.sheet
            for bar in page.sheet.bars.indices { for voice in page.sheet.bars[bar].voices.indices { for event in page.sheet.bars[bar].voices[voice].events.indices {
                let spot = page.sheet.bars[bar].voices[voice].events[event].spot.map { at($0.x, $0.y) }
                self.sheet.bars[bar].voices[voice].events[event].spot = spot.flatMap { $0.y > 0 && $0.y < Double(picture.height) ? $0 : nil }
            } } }
        }
        /// The height of the lowest line of a staff there.
        func low(_ bar: Int, _ staff: Int, _ x: Double) -> Double {
            let from = at(PrintedPage.left, PrintedPage.y(bar, staff, 0)), to = at(PrintedPage.right, PrintedPage.y(bar, staff, 0))
            return from.y + (to.y - from.y) * (x - from.x) / (to.x - from.x)
        }
    }

    /// How far beside a staff its lowest line is looked for at both ends, by quarters of a space; how much of a head stands at each of its notes.
    private static func seen(_ photo: Photo, _ sheet: Sheet, _ eye: KnownPiece.Eye, bars: [Int]) -> String {
        bars.flatMap { bar in (0...1).map { hand -> String in
            let name = "\(bar + 1)\(hand == 0 ? "R" : "L")"
            guard let rows = eye.rows(sheet, bar, hand) else { return "\(name) not found" }
            let low = (hand == 0 ? Sheet.Clef.treble : .bass).low, off = [200.0, 900].map { "\(Int(((rows.y(low, $0) - photo.low(bar, hand, $0)) / 3).rounded()) * 3)" }
            let heads = sheet.bars[bar].voices[hand].events.flatMap { event in event.pitches.map { pitch in event.spot.map { tenth(eye.head(pitch.step, near: $0.x, rows)) } ?? "-" } }
            return "\(name) beside by \(off.joined(separator: " and ")), heads \(heads.joined(separator: " "))"
        } }.joined(separator: "; ")
    }

    private static func knownInAPhoto(_ run: inout WholeRun) {
        Log.on = false
        let page = PrintedPage()
        for (bar, sign) in [(0, 0xE262), (1, 0xE260)] as [(Int, UInt16)] { page.sign(sign, PrintedPage.x(bar, 480) - 1.75 * PrintedPage.u, PrintedPage.y(bar, 0, 6)) }
        func look(_ name: String, _ photo: Photo) {
            guard let eye = KnownPiece.Eye(photo.picture) else { return run.say("\(name): no staves") }
            run.say("\(name): " + seen(photo, photo.sheet, eye, bars: [0, 1]))
            for bar in 0...1 { if let rows = eye.rows(photo.sheet, bar, 0), let spot = photo.sheet.bars[bar].voices[0].events[1].spot { run.say("\(name), signs before the second note of bar \(bar + 1): " + eye.signs(36, near: spot.x, rows).sorted { $0.key < $1.key }.map { "\($0.key) \(tenth($0.value))" }.joined(separator: ", ")) } }
            // The first note was read a step too high, the flat of the second bar not at all.
            var known = photo.sheet
            known.bars[0].voices[0].events[1].pitches[0].alter = 1
            var read = known
            known.bars[1].voices[0].events[1].pitches[0].alter = -1
            read.bars[0].voices[0].events[0].pitches[0].step += 1
            run.say("\(name), read with two faults: " + told(KnownPiece.compared(read, with: known, [eye], first: 0)))
        }
        for turned in [-3, -2, -1, -0.6, -0.3, 0, 0.3, 0.6, 1, 2, 3] { look("turned by \(turned)", Photo(page, turned: turned)) }
        for shade in [0.3, 0.6, 0.85] { look("darker to one corner by \(shade)", Photo(page, shade: shade)) }
        for shadow in [0.3, 0.6, 0.85] { look("a shadow of \(shadow)", Photo(page, shadow: shadow)) }
        look("turned and darker", Photo(page, turned: 1, shade: 0.5))
    }

    private static func knownHollowHeads(_ run: inout WholeRun) {
        Log.on = false
        for (type, heights) in [(2, [[4], [7]]), (2, [[2, 6], [1, 3]]), (1, [[4]]), (1, [[5]]), (1, [[2, 7]])] as [(Int, [[Int]])] {
            let page = PrintedPage(right: [[nil, nil, nil, nil], [7, 6, 5, 6]])
            let drawn = heights.enumerated().map { number, heights -> Sheet.Event in
                if type == 2 { return page.note(0, 0, 960 * number, heights, length: .init(type: 2)) }
                for height in heights { page.sign(0xE0A2, PrintedPage.x(0, 0) - 0.84 * PrintedPage.u, PrintedPage.y(0, 0, height)) }
                var event = Sheet.Event(pitches: heights.map { .init(step: Sheet.Clef.treble.low + $0, alter: 0) }, length: .init(type: 1))
                event.spot = CGPoint(x: PrintedPage.x(0, 0), y: PrintedPage.y(0, 0, heights[0]))
                return event
            }
            page.change { $0.bars[0].voices[0].events = drawn }
            let name = "\(type == 2 ? "halves" : "a whole note") \(heights)"
            guard let eye = eye(page), let rows = eye.rows(page.sheet, 0, 0) else { run.say("\(name): not found"); continue }
            for (number, event) in drawn.enumerated() { run.say("\(name), heads at the \(number == 0 ? "first" : "second"): " + (29...41).map { "\($0) \(tenth(eye.head($0, near: event.spot!.x, rows)))" }.joined(separator: ", ")) }
            for (fault, change) in [("a step too high", { $0.pitches[0].step += 1 }), ("a step too low", { $0.pitches[0].step -= 1 }), ("an octave too high", { $0.pitches[0].step += 7 }), ("as a rest", { $0.pitches = [] }), ("with a note more", { $0.pitches.append(.init(step: 41, alter: 0)) }), ("without its highest note", { $0.pitches.removeLast() }), ("with a sharp", { $0.pitches[0].alter = 1 })] as [(String, (inout Sheet.Event) -> Void)] {
                for isOdd in [false, true] {
                    var read = page.sheet
                    change(&read.bars[0].voices[0].events[0]); read.bars[0].isRepaired = isOdd
                    run.say("\(name), read \(fault)\(isOdd ? ", the bar mended" : ""): " + told(KnownPiece.compared(read, with: page.sheet, [eye], first: 0)))
                }
            }
        }
    }

    /// Where the picture has no lines of a staff, the notes that were read say where its steps are.
    private static func knownWithoutStaves(_ run: inout WholeRun) {
        Log.on = false
        func page(eighths: Bool = false) -> PrintedPage {
            let own = PrintedPage(right: [[5, 6, 7, 6], [7, 6, 5, 6], eighths ? [nil, nil, nil, nil] : [5, 9, 7, 3], eighths ? [nil, nil, nil, nil] : [1, 2, 3, 4]], left: [[2, 3, 2, 1], [1, 2, 3, 2], [5, 6, 7, 8], [2, 3, 2, 1]])
            if eighths { let notes = [5, 9, 7, 3].enumerated().map { own.note(2, 0, 240 * $0, [$1], length: .init(type: 8)) }; own.change { $0.bars[2].voices[0].events = notes } }
            return own
        }
        let lines = 430..<850
        func look(_ name: String, _ photo: Photo, bars: [Int] = [2, 3], _ changes: [(String, (inout Sheet) -> Void)] = [("", { _ in })]) {
            guard let eye = KnownPiece.Eye(photo.picture) else { return run.say("\(name): no staves") }
            for (what, change) in changes { var own = photo.sheet; change(&own); run.say("\(name)\(what.isEmpty ? "" : ", \(what)"): " + seen(photo, own, eye, bars: bars)) }
        }
        /// Only these notes of a bar have their places.
        func keep(_ sheet: inout Sheet, _ bar: Int, _ count: Int) { for voice in 0...1 { for event in count..<4 { sheet.bars[bar].voices[voice].events[event].spot = nil } } }
        look("the second line worn", Photo(page(), worn: lines), bars: [0, 1, 2, 3], [
            ("", { _ in }), ("two places in its first bar", { keep(&$0, 2, 2) }), ("one place in each bar", { keep(&$0, 2, 1); keep(&$0, 3, 1) }), ("two in the one and two in the other", { keep(&$0, 2, 2); keep(&$0, 3, 2) }), ("one in the one and two in the other", { keep(&$0, 2, 1); keep(&$0, 3, 2) }),
            ("chords alone", { for event in 0..<4 { $0.bars[2].voices[0].events[event].pitches.append(.init(step: 50, alter: 0)) }; for event in 0..<4 { $0.bars[3].voices[0].events[event].pitches.append(.init(step: 50, alter: 0)) } }), ("one chord among them", { $0.bars[2].voices[0].events[1].pitches.append(.init(step: 50, alter: 0)) }),
            ("another clef in the next bar", { keep(&$0, 2, 2); $0.bars[3].clefs = [Sheet.Clef(staff: 0, sign: "F", line: 4)] }), ("another clef within the next bar", { keep(&$0, 2, 2); $0.bars[3].clefs = [Sheet.Clef(staff: 0, tick: 960, sign: "F", line: 4)] }), ("the same clef again in the next bar", { keep(&$0, 2, 2); $0.bars[3].clefs = [Sheet.Clef(staff: 0)] }),
            ("one note read three steps too high", { $0.bars[2].voices[0].events[1].pitches[0].step += 3 }), ("all read a step too high", { for event in 0..<4 { $0.bars[2].voices[0].events[event].pitches[0].step += 1; $0.bars[3].voices[0].events[event].pitches[0].step += 1 } })
        ])
        for turned in [-2.0, -1, 1, 2] { look("the second line worn, turned by \(Int(turned))", Photo(page(), turned: turned, worn: lines)) }
        // Four notes close to each other do not say how the line leans.
        for turned in [0.0, 2] { look("four eighths and no lines, turned by \(Int(turned))", Photo(page(eighths: true), turned: turned, worn: lines), bars: [2]) }
        // A staff without the other one: the photo begins or ends between the two.
        look("the upper staff cut off", Photo(page(), cut: 270..<850), bars: [0, 1, 2, 3]); look("the lowest staff cut off", Photo(page(), cut: 0..<600), bars: [0, 1, 2, 3])
    }

    // MARK: Names

    /// Composers and works that do not exist.
    private static let list = made(composers: [["name": "Weidenbruck", "given": "Ottokar Emil"], ["name": "Lindenqvist", "given": "Klara"], ["name": "Amselhof"], ["name": "Ruh", "given": "Jan"], ["name": "Tann", "given": "Eva"]], works: [
        ["id": "weidenbruck-op12", "c": 0, "t": "Three Harbour Pieces", "n": "Op. 12", "era": 2], ["id": "weidenbruck-op12-m1", "c": 0, "t": "Lantern Song", "era": 2], ["id": "weidenbruck-op12-m2", "c": 0, "t": "Anchor Dance", "era": 2], ["id": "weidenbruck-op9-2", "c": 0, "t": "Evening Bells", "n": "Op. 9 No. 2", "era": 2],
        ["id": "lindenqvist-k7", "c": 1, "t": "Prelude and Fugue of the Mill", "era": 0], ["id": "lindenqvist-k7-prelude", "c": 1, "t": "Prelude", "era": 0], ["id": "lindenqvist-k7-fugue", "c": 1, "t": "Fugue", "era": 0], ["id": "lindenqvist-k8", "c": 1, "t": "Water Wheel Turning", "era": 0], ["id": "amselhof-mill", "c": 2, "t": "Old Mill", "era": 1], ["id": "amselhof-mill2", "c": 2, "t": "Old Mill Wheel", "era": 0], ["id": "ruh-night", "c": 3, "t": "Night Ferry", "era": 1]
    ])
    private static func lines(_ texts: [String], first: Double = 0.03) -> [KnownPiece.Line] { texts.enumerated().map { .init(text: $0.element, x: 0.4, y: 0.05 + 0.04 * Double($0.offset), height: $0.offset == 0 ? first : 0.012) } }
    private static func told(_ names: [KnownPiece.Name]) -> String { names.map { "\($0.title) by \($0.composer.isEmpty ? "nobody" : $0.composer)" }.joined(separator: ", ") }

    private static func names(_ run: inout WholeRun) {
        func part(_ id: String?, _ title: String = "", _ composer: String = "", _ source: Identifier.Piece.Source = .checked, weight: Double = 10) -> KnownPiece.Part { .init(bars: 0..<4, piece: .init(id: id, composer: composer, title: title, source: source), index: 0, item: nil, weight: weight) }
        let parts: [(String, [KnownPiece.Part])] = [
            ("nothing found", []), ("a work", [part("weidenbruck-op9-2")]), ("a movement", [part("weidenbruck-op12-m1")]), ("two movements", [part("weidenbruck-op12-m1"), part("weidenbruck-op12-m2")]), ("a prelude and its fugue", [part("lindenqvist-k7-prelude"), part("lindenqvist-k7-fugue")]), ("the fugue alone", [part("lindenqvist-k7-fugue")]), ("one movement twice", [part("weidenbruck-op12-m1"), part("weidenbruck-op12-m1")]),
            ("two works", [part("amselhof-mill", weight: 5), part("weidenbruck-op9-2", weight: 9)]), ("two alike", [part("amselhof-mill"), part("weidenbruck-op9-2")]), ("a number that the list does not have", [part("nobody-1", "Unlisted", "Somebody")]), ("an uploader's name", [part(nil, "My Own Song", "Somebody", .uploader)]), ("an uploader's file name", [part(nil, "weidenbruck op 9 no 2 final", "", .uploader)]),
            ("composer and title", [part(nil, "Lindenqvist Water Wheel Turning", "", .uploader)]), ("the longer one of two titles", [part(nil, "Amselhof old mill wheel", "", .unsure)]), ("a title of one word", [part(nil, "Ruh Night", "", .uploader)]), ("its composer alone", [part(nil, "Tann something", "", .uploader)]), ("not checked, but in the list", [part("ruh-night", "x", "y", .unsure)]),
            ("two that are not checked", [part(nil, "First", "A", .uploader, weight: 3), part(nil, "Second", "B", .unsure, weight: 8)]), ("no title", [part(nil, "", "Somebody", .uploader)]), ("one checked, one not", [part(nil, "Extra", "A", .uploader, weight: 30), part("amselhof-mill", weight: 2)])
        ]
        let words: [(String, [String])] = [("no heading", []), ("a title", ["Lantern over the Harbour"]), ("a title and its composer", ["Evening Bells", "O. Weidenbruck"]), ("a number of the list", ["Bells", "Op. 9 No. 2", "Ottokar Weidenbruck"]), ("the uploader's words", ["My own songs", "Allegro"])]
        for (name, own) in parts { for (heading, texts) in words { run.say("\(name), \(heading): " + told(KnownPiece.names(own, lines(texts), list))) } }
        // Only what stands in the upper part of the page, from its top down.
        sweep(&run, "a title lower by", steps(0.05, 0.9, 0.1), tell: { told(KnownPiece.names([], [.init(text: "Lantern over the Harbour", x: 0.3, y: $0, height: 0.03)], list)) })
        run.say("lines in another order: " + told(KnownPiece.names([], lines(["Evening Bells", "Op. 9", "No. 2", "Weidenbruck"]).reversed(), list)))
    }

    private static func titles(_ run: inout WholeRun) {
        for texts in [
            ["Evening Song", "Ottokar Weidenbruck"], ["Evening Song", "O. E. Weidenbruck"], ["Evening Song", "von O. Weidenbruck"], ["Evening Song", "Weidenbruck"], ["Evening Song", "Weidenbrucl"], ["Evening Song", "O. Weidenbrxcl"], ["Evening Song", "Otokar Weidenbruck"], ["Evening Song", "Peter Weidenbruck"], ["Evening Song", "Frau Weidenbruck"], ["Evening Song", "Peter Paul Weidenbruck"], ["Evening Song", "Eva Tann"], ["Evening Song", "Peter Tann"], ["Evening Song", "Jan Ruh"], ["Evening Song", "Amselhof 1811"],
            ["Evening Song", "music by Klara Lindenqvist"], ["Evening Song", "a b c d e f g Weidenbruck"], ["Ottokar Weidenbruck", "Evening Song"], ["Ottokar Weidenbruck"], ["EVENING SONG"], ["EVENING Song"], ["Allegro moderato", "Evening Song"], ["No. 5", "Song"], ["abc", "Evening"], ["1234 5678 9 12 Evening", "Morning"], [""], [], ["Evening Song", "(in G)"], ["Evening Song", "(in G"], ["Evening Song", "in G)"]
        ] { run.say("\(texts): " + (KnownPiece.heading(lines(texts), list).map { told([$0]) } ?? "no title")) }
        sweep(&run, "“(in G)” under the title by", steps(-0.05, 0.15, 0.02), tell: { by in KnownPiece.heading([.init(text: "Evening Song", x: 0.3, y: 0.1, height: 0.03), .init(text: "(in G)", x: 0.3, y: 0.1 + by, height: 0.01)], list)?.title ?? "none" })
        run.say("the larger line: " + told([KnownPiece.heading([.init(text: "Small Title", x: 0, y: 0.1, height: 0.01), .init(text: "Large Title", x: 0, y: 0.2, height: 0.03)], list)].compactMap { $0 }))
        for text in ["Allegro", "Allegro moderato", "1dagio cautabile", "Allegzo", "Lento x", "Presto e leg", "Presto e le", "Presto lege", "Evening Song", "Evening", "Song without haste", "Slowly and with much feeling", "Slowly, as in a dream of far away", "Andante con moto quasi una barcarole", "Quasi dreaming under far trees", "Gewidmet an E. T.", "For my friend, dedicated", "Dédiée à E.", "Sämtliche Werke", "Œuvres", "Collected Works", "Works for winter", "12", "a 1 2", "", "Mäßig", "mit Ausdruck", "Lebhaft!", "TEMPO DI MARCIA", "Tempo de Xyzzy", "Ped."] { run.say("“\(text)” is \(KnownPiece.isNoTitle(text) ? "no title" : "a title")") }
    }

    // MARK: Small notes, and all of it

    private static func strokes(_ run: inout WholeRun) {
        func music(_ slashed: [Int]) -> Sheet {
            var own = sheet([(0, "B5:8g C5:4 D5:4 E5:4 F5:4 | G5:4 A5:8g F5:4 E5:4 D5:4 | E5:16g F5:16g G5:4 A5:4 B5:2 | C5:2. D5:4 E5:8g"), (1, "C3:1 | G3:1 | D3:8g C3:1 | C3:1")])
            for (number, place) in [(0, [0, 0, 0]), (1, [1, 0, 1]), (2, [2, 1, 0]), (3, [3, 0, 2])] where slashed.contains(number) { own.bars[place[0]].voices[place[1]].events[place[2]].marks.insert("slash") }
            for bar in own.bars.indices { for voice in own.bars[bar].voices.indices { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot = CGPoint(x: 100 + 50 * event, y: 400 * bar) } } }
            return own
        }
        func at(_ bar: Int, _ voice: Int, _ event: Int) -> Sheet.Place { .init(bar: bar, voice: voice, event: event) }
        let all = [at(0, 0, 0), at(1, 0, 1), at(2, 1, 0), at(3, 0, 2)], nobody = Sheet()
        func say(_ name: String, _ read: Sheet, _ unclear: [Sheet.Place], known: Sheet, tops: [Double] = [0], isBaroque: Bool = false) {
            let out = KnownPiece.strokes(read, unclear, known: known, tops: tops, isBaroque: isBaroque).sheet
            run.say("\(name): " + out.bars.enumerated().flatMap { bar, own in own.voices.enumerated().flatMap { voice, own in own.events.enumerated().compactMap { event, own in own.isGrace ? "\(bar + 1).\(voice).\(event) \(own.marks.contains("slash") ? "with" : "without")" : nil } } }.joined(separator: ", "))
        }
        for isBaroque in [false, true] {
            for slashed in [[], [0, 1, 2, 3]] { say("read \(slashed), all unclear\(isBaroque ? ", Baroque" : "")", music(slashed), all, known: nobody, isBaroque: isBaroque); say("read \(slashed), the first one clear\(isBaroque ? ", Baroque" : "")", music(slashed), Array(all.dropFirst()), known: nobody, isBaroque: isBaroque) }
            say("the clear one on another page\(isBaroque ? ", Baroque" : "")", music([0]), Array(all.dropFirst()), known: nobody, tops: [0, 700], isBaroque: isBaroque)
            for slashed in [[], [0], [0, 1, 2, 3]] { say("the piece has \(slashed)\(isBaroque ? ", Baroque" : "")", music([1]), all, known: music(slashed), isBaroque: isBaroque) }
        }
        var other = music([0, 1, 2, 3]); other.bars[1].voices[0].events[1].pitches[0].step += 1; other.bars[2].voices[1].events.removeFirst()
        say("the piece has other small notes", music([]), all, known: other); say("another piece", music([]), all, known: piece([3, 4, 5]))
        say("nothing unclear", music([1]), [], known: music([0])); say("places that are not there", music([1]), [at(9, 0, 0), at(0, 7, 0), at(0, 0, 99)], known: nobody); say("no pages", music([1]), all, known: nobody, tops: [])
    }

    private static func piecesOnAPage(_ run: inout WholeRun) {
        func sheet(_ keys: [Int]) -> Sheet { var own = PieceSearch.sheet(keys); own.title = ""; return own }
        let first = Searched.tune(11, 120), second = Searched.tune(12, 120), third = Searched.tune(13, 120)
        /// The first `typed` of them are scores, the others recordings.
        func collection(_ typed: Int) -> Identifier? {
            let file = Searched.file([Searched(id: "weidenbruck-op9-2", composer: "Weidenbruck", title: "Bells", keys: first), Searched(id: "amselhof-mill", composer: "Amselhof", title: "Mill", keys: second), Searched(composer: "Somebody", title: "A Song", source: 1, keys: third), Searched(id: "weidenbruck-op9-2", composer: "Weidenbruck", title: "Bells", keys: first.map { $0 == 60 ? 61 : $0 })])
            guard var data = try? Data(contentsOf: file) else { return nil }
            data.replaceSubrange(12..<16, with: withUnsafeBytes(of: UInt32(typed).littleEndian) { Data($0) })
            try? data.write(to: file)
            return Identifier(file, cores: 1)
        }
        guard let scores = collection(4), let mixed = collection(1), let recordings = collection(0) else { return run.say("no collection") }
        let pages: [(String, [Int])] = [("one piece", first), ("a part of it", Array(first[20..<70])), ("two pieces", first + second), ("three", first + second + third), ("a piece and a few notes", first + Array(second[0..<8])), ("a few notes alone", Array(first[0..<12])), ("none of them", Searched.tune(14, 120)), ("one of them, then another tune", first + Searched.tune(15, 100)), ("one key again and again", Array(repeating: 60, count: 90)), ("nothing", []), ("the same piece twice", first + first)]
        for (name, keys) in pages { run.say("\(name): " + KnownPiece.parts(sheet(keys), scores, cores: 1).map { "bars \($0.bars.lowerBound + 1) to \($0.bars.upperBound) \($0.piece.title), score \($0.item.map(String.init) ?? "none"), weight \(figure($0.weight))" }.joined(separator: ", ")) }
        run.say("in a collection of recordings: " + KnownPiece.parts(sheet(first), recordings, cores: 1).map { "\($0.piece.title), score \($0.item.map(String.init) ?? "none")" }.joined(separator: ", "))
        // Keys that no piano has, and small notes.
        run.say("keys that are none: " + KnownPiece.parts({ var own = sheet(first); own.bars[3].voices[0].events[0].pitches[0].step = -30; own.bars[4].voices[0].events[0].pitches[0].step = 90; return own }(), scores, cores: 1).map(\.piece.title).joined()); run.say("small notes among them: " + KnownPiece.parts({ var own = sheet(first); for bar in 3...6 { own.bars[bar].voices[0].events.insert(events("C6:8g")[0], at: 1) }; return own }(), scores, cores: 1).map { "\($0.piece.title) \(figure($0.weight))" }.joined())

        func look(_ name: String, _ read: Sheet, words: [String] = [], unclear: [Sheet.Place] = [], pictures: [(image: CGImage, top: Double)] = [], _ identifier: Identifier?, scores: [String: Sheet] = [:], fixes: ScanFixes = ScanFixes()) {
            let found = KnownPiece.look(read, fixes, unclear, words: lines(words), pictures: pictures, identifier: identifier, list: list, cores: 1) { scores[$0] }
            run.say("\(name): “\(found.sheet.title)” by “\(found.sheet.composer)”, names \(told(found.names)); \(found.sheet.bars == read.bars ? "the notes as read" : "the notes " + InWords.sheet(found.sheet)); " + found.fixes.items.map { "\($0.id) \($0.isMade ? "made" : "not made")\($0.isDoubt ? ", a doubt" : ""): \($0.change.text)" }.joined(separator: "; "))
        }
        let plain = sheet(first), wrong = { () -> Sheet in var own = plain; own.bars[2].voices[0].events[1].pitches[0].step += 2; own.bars[5].voices[0].events[2].length.type = 8; return own }()
        look("no collection", plain, nil); look("no collection, a heading", plain, words: ["Evening Song", "Eva Tann"], nil); look("a title that was there", { var own = plain; own.title = "Mine"; own.composer = "Me"; return own }(), scores)
        for (name, identifier) in [("scores", scores), ("a score and recordings", mixed), ("recordings", recordings)] { look("read with faults, \(name)", wrong, identifier); look("read with faults, \(name), and a typed score", wrong, identifier, scores: ["weidenbruck-op9-2": plain]) }
        look("two pieces, one typed score", sheet(first + second), scores, scores: ["weidenbruck-op9-2": plain]); look("the same piece twice, with its score", sheet(first + first), scores, scores: ["weidenbruck-op9-2": plain]); look("none of them", sheet(Searched.tune(14, 120)), words: ["Evening Song"], scores)
        var before = ScanFixes(); before.add(doubts: [.init(id: 4, kind: .bar, bars: 0...0, staff: 0, text: "Look at @.", notes: [])]); look("with what was there before", wrong, scores, scores: ["weidenbruck-op9-2": plain], fixes: before)
        // Thirty scores of one piece, the fourth another version of it: the first 24 are asked. One of them has the note as the page does.
        let misread = { () -> Sheet in var own = plain; own.bars[2].voices[0].events[1].pitches[0].step += 2; return own }(), misreadKeys = misread.bars.flatMap { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } }
        for place in [10, 27] {
            let file = Searched.file((0..<30).map { Searched(id: "weidenbruck-op9-2", composer: "Weidenbruck", title: "Bells", keys: $0 == place ? misreadKeys : $0 == 3 ? first.enumerated().map { $0 % 3 == 0 ? $1 + 1 : $1 } : first) })
            guard var data = try? Data(contentsOf: file) else { run.say("no collection"); continue }
            // Each of them belongs to the first piece.
            let names = data[4..<8].reversed().reduce(0) { $0 << 8 | Int($1) }
            for item in 0..<30 { data.replaceSubrange((20 + names + 20 * item)..<(24 + names + 20 * item), with: Data(count: 4)) }
            try? data.write(to: file)
            look("thirty scores, number \(place + 1) as the page", misread, Identifier(file, cores: 1))
        }
        // Small notes at which the stroke is not clear: as is usual in the time of its composer.
        for words in [["Evening Song", "Ottokar Weidenbruck"], ["Evening Song", "Klara Lindenqvist"], ["Evening Song", "Amselhof"], ["Evening Song"]] { var own = plain; own.bars[0].voices[0].events.insert(events("C6:8g")[0], at: 0); look("a small note under \(words)", own, words: words, unclear: [.init(bar: 0, voice: 0, event: 0)], nil) }
        // With its picture: words in the music are no title, and the heads tell.
        Log.on = false
        var rolls = Rolls(own: 77)
        let page = PrintedPage(right: (0..<12).map { _ in (0..<4).map { _ in rolls.next(Array(0...10)) } }, left: Array(repeating: [nil, nil, nil, nil], count: 12))
        page.change { for bar in $0.bars.indices { $0.bars[bar].voices[1].events = [Sheet.Event(length: .init(type: 0))] } }
        let keys = page.sheet.bars.flatMap { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } }, own = Identifier(Searched.file([Searched(id: "weidenbruck-op9-2", composer: "Weidenbruck", title: "Bells", keys: keys), Searched(id: "amselhof-mill", composer: "Amselhof", title: "Mill", keys: second)]), cores: 1)
        for (name, height) in [("over the music", 0.05), ("in the music", 0.5)] {
            var read = page.sheet; read.title = ""; read.bars[1].voices[0].events[2].pitches[0].step += 2
            let found = KnownPiece.look(read, ScanFixes(), words: [.init(text: "Evening Song", x: 0.3, y: height, height: 0.03)], pictures: [(page.picture(), 0)], identifier: own, list: list, cores: 1) { _ in nil }
            run.say("a page with its picture, words \(name): “\(found.sheet.title)”, names \(told(found.names)); \(found.fixes.items.map { "\($0.isMade ? "made" : "not made"): \($0.change.text)" }.joined(separator: "; "))")
        }
    }
}
