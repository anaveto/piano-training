import CoreGraphics
import CoreText
import Foundation
import Testing

/// Whole pages as a reader of pictures meets them, drawn here sign by sign, with everything that is found in them written down: the heads, slurs, hairpins, fingers, words and ornaments of the ink, what is corrected,
/// what stays in doubt, which lengths are changed, what is said of it. It is compared with RuleTests/Runs/ (RunTests.swift says how that is written anew).
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct ScanRunTests {
    typealias P = PrintedPage
    nonisolated private static let u = 12.0

    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    private func same(_ name: String, _ tell: (inout WholeRun) throws -> Void) throws {
        var run = WholeRun()
        try tell(&run)
        try run.compare("scan " + name)
    }
    @Test func headsUnderManyClefs() throws { try same("heads under many clefs") { try Self.heads(&$0) } }
    @Test func headsThatStandElsewhere() throws { try same("heads that stand elsewhere") { try Self.strayHeads(&$0) } }
    @Test func notesLeftOut() throws { try same("notes left out") { try Self.leftOut(&$0) } }
    @Test func notesLeftOutInSmallBars() throws { try same("notes left out in small bars") { try Self.leftOutSmall(&$0) } }
    @Test func slurs() throws { try same("slurs") { try Self.slurs(&$0) } }
    @Test func slursFromLineToLine() throws { try same("slurs from line to line") { try Self.slursOverLines(&$0) } }
    @Test func linesThatAreNoSlurs() throws { try same("lines that are no slurs") { try Self.noSlurs(&$0) } }
    @Test func slursThatTheReaderSaw() throws { try same("slurs that the reader saw") { try Self.slursRead(&$0) } }
    @Test func slursOfSmallNotes() throws { try same("slurs of small notes") { try Self.slursOfSmallNotes(&$0) } }
    @Test func hairpins() throws { try same("hairpins") { try Self.hairpins(&$0) } }
    @Test func linesThatAreNoHairpins() throws { try same("lines that are no hairpins") { try Self.noHairpins(&$0) } }
    @Test func hairpinsAndSlursTogether() throws { try same("hairpins and slurs together") { try Self.both(&$0) } }
    @Test func fingers() throws { try same("fingers") { try Self.fingers(&$0) } }
    @Test func fingersOfChords() throws { try same("fingers of chords") { try Self.fingersOfChords(&$0) } }
    @Test func fingersThatTouchSomething() throws { try same("fingers that touch something") { try Self.fingersTouched(&$0) } }
    @Test func figuresReadAsSigns() throws { try same("figures read as signs") { try Self.figuresAsSigns(&$0) } }
    @Test func smallNotes() throws { try same("small notes") { try Self.smallNotes(&$0) } }
    @Test func smallNotesThatAreNotClear() throws { try same("small notes that are not clear") { try Self.smallNotesUnclear(&$0) } }
    @Test func ornaments() throws { try same("ornaments") { try Self.ornaments(&$0) } }
    @Test func ornamentsThatTouchAStaff() throws { try same("ornaments that touch a staff") { try Self.ornamentsTouching(&$0) } }
    @Test func words() throws { try same("words") { try Self.words(&$0) } }
    @Test func wordsOfOtherKinds() throws { try same("words of other kinds") { try Self.otherWords(&$0) } }
    @Test func wordsAtOtherPlaces() throws { try same("words at other places") { try Self.wordsElsewhere(&$0) } }
    @Test func aFullPageLargeAndSmall() throws { try same("a full page large and small") { try Self.sizes(&$0) } }
    @Test func aFullPageWornAndBlurred() throws { try same("a full page worn and blurred") { try Self.worn(&$0) } }
    @Test func aPaleAndBlurredPage() throws { try same("a pale and blurred page") { try Self.pale(&$0) } }
    @Test func aPageThatLeans() throws { try same("a page that leans") { try Self.leaning(&$0) } }
    @Test func aPageInAShadow() throws { try same("a page in a shadow") { try Self.read(&$0, "it leans to the left, in a shadow", Self.full(), .init(lean: -0.02, isDark: true)) } }
    @Test func aPageWithSpecks() throws { try same("a page with specks") { try Self.read(&$0, "with specks", Self.full(), .init(specks: 900)) } }
    @Test func aPageCutOff() throws { try same("a page cut off") { try Self.read(&$0, "cut off at the left and below", Self.full(), .init(cut: CGRect(x: 110, y: 0, width: 990, height: 640))) } }
    @Test func picturesWithoutMusic() throws { try same("pictures without music") { try Self.nothing(&$0) } }
    @Test func stavesInTheInk() throws { try same("staves in the ink") { try Self.staves(&$0) } }
    @Test func stavesThatAreDamaged() throws { try same("staves that are damaged") { try Self.damaged(&$0) } }
    @Test func howAPictureLies() throws { try same("how a picture lies") { try Self.turns(&$0) } }
    @Test func octaveLines() throws { try same("octave lines") { try Self.octaveLines(&$0) } }
    @Test func rowsThatAreNoOctaveLines() throws { try same("rows that are no octave lines") { try Self.noOctaveLines(&$0) } }
    @Test func clefsThatWereMissed() throws { try same("clefs that were missed") { try Self.clefs(&$0) } }
    @Test func clefsThatAreWornAway() throws { try same("clefs that are worn away") { try Self.wornClefs(&$0) } }
    @Test func doubleSharpsAndFlats() throws { try same("double sharps and flats") { try Self.doubles(&$0) } }
    @Test func turnsInTheInk() throws { try same("turns in the ink") { try Self.turnsOfNotes(&$0) } }
    @Test func correctionsTakenBack() throws { try same("corrections taken back") { try Self.fixes(&$0) } }
    @Test func lengthsMisread() throws { try same("lengths misread") { Self.lengths(&$0) } }
    @Test func lengthsWithTwoVoices() throws { try same("lengths with two voices") { Self.voices(&$0) } }
    @Test func metresMisread() throws { try same("metres misread") { Self.metres(&$0) } }
    @Test func barsMadeToFit() throws { try same("bars made to fit") { Self.fits(&$0) } }
    @Test func signsOfMusicXML() throws { try same("signs of MusicXML") { try Self.signs(&$0) } }
    @Test func marksOfMusicXML() throws { try same("marks of MusicXML") { try Self.marks(&$0) } }
    @Test func chordSymbols() throws { try same("chord symbols") { try Self.harmonies(&$0) } }
    @Test func movementsAndJumps() throws { try same("movements and jumps") { Self.movements(&$0) } }
    @Test func endsOfSlurs() throws { try same("ends of slurs") { try Self.slurEnds(&$0) } }

    // MARK: What is written down

    private static func read(_ run: inout WholeRun, _ name: String, _ page: P, _ look: P.Look = .init()) throws {
        let (picture, sheet) = try page.taken(look)
        run.say("page: \(name)")
        guard let ink = ScanInk(picture) else { return run.say("  no staff is seen") }
        tell(&run, ScanSigns.added(to: sheet, ink: ink, picture: picture))
    }
    private static func tell(_ run: inout WholeRun, _ own: (sheet: Sheet, said: [String], unclear: [Sheet.Place], doubts: [ScanRepair.Change])) {
        own.said.forEach { run.say("  " + $0) }
        own.sheet.told.forEach { run.say("  " + $0) }
        if !own.unclear.isEmpty { run.say("  asked about the small notes " + own.unclear.map { "\($0.bar + 1)/\($0.voice)/\($0.event)" }.joined(separator: " ")) }
        own.doubts.forEach { run.say("  doubt: \($0.words)") }
    }
    /// The whole way of a picture, as PhotoReader goes it, with what the reader wrote; then all corrections taken back.
    private static func take(_ run: inout WholeRun, _ name: String, _ page: P, _ reader: P.Reader = .init(), _ look: P.Look = .init()) throws {
        let (picture, drawn) = try page.taken(look), file = Data(P.file(drawn, reader, look.size).utf8)
        run.say("page: \(name)")
        var sheet = try Sheet(file: file)
        sheet.repairRhythm()
        guard let ink = ScanInk(picture) else { return run.say("  no staff is seen") }
        let own = ScanRepair.plain(sheet, file: file, picture: picture, ink: ink)
        var fixes = ScanFixes(own.changes, own.doubts, in: &sheet)
        for item in fixes.items { run.say("  \(item.isDoubt ? "doubt" : "change") \(item.id): \(item.change.words) " + told(item.change)) }
        tell(&run, ScanSigns.added(to: sheet, ink: ink, picture: picture))
        let made = sheet.told
        fixes.set(false, in: &sheet)
        run.say("  taken back:")
        for (old, new) in zip(made, sheet.told) where old != new { run.say("    " + new) }
    }
    private static func told(_ own: ScanRepair.Change) -> String {
        "[\(own.kind.rawValue)] " + own.notes.map { "\($0.bar + 1)/\($0.voice)/\($0.rank) by \($0.steps), \($0.was) to \($0.now)" }.joined(separator: "; ") + (own.clef.map { " clef \($0.sign)\($0.line) at \($0.tick)" } ?? "") + (own.mark.was ?? own.mark.now).map { _ in " \(own.mark.was ?? "nothing") becomes \(own.mark.now ?? "nothing")" }.orEmpty
    }

    // MARK: Heads

    /// Clefs that change within a bar, octave lines, a note on the other staff, chords, a second voice, rests, a note without a place.
    private static func heads(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        page.put(4, 1, 480, [6], at: nil)
        page.change { sheet in
            sheet.bars[2].octaves = [.init(staff: 0, from: 480, to: 1440, up: 1)]
            for event in 1...2 { sheet.bars[2].voices[0].events[event].pitches[0].step += 7 }
            sheet.bars[3].octaves = [.init(staff: 1, from: 0, to: nil, up: -1)]
            for event in 0..<4 { sheet.bars[3].voices[1].events[event].pitches[0].step -= 7 }
            // Written on the staff of the left hand.
            sheet.bars[4].voices[0].events[1].pitches = [Sheet.Pitch(step: Sheet.Clef.bass.low + 6, alter: 0, isAcross: true)]
            sheet.bars[4].voices[0].events[1].spot = CGPoint(x: P.x(4, 480), y: P.y(4, 1, 6))
            sheet.bars[6].voices[0].events[2].pitches = []
            sheet.bars[6].voices[1].events[0].spot = nil
            sheet.bars[7].voices = [0, 1].map { staff in .init(staff: staff, events: [.init(length: .init(type: 0), spot: CGPoint(x: 700, y: P.top(3, staff)))]) }
        }
        page.voice(5, 0, [(0, [0], .init(type: 2)), (960, [-1, 1], .init(type: 2))])
        page.clef(0, 0, 2, "F")
        page.clef(0, 1, 1, "G")
        page.clef(1, 0, 2, "G")
        page.clef(1, 1, 3, "F")
        for bar in 0..<7 { page.slur(0, (bar, 0), (bar, 1)); page.slur(1, (bar, 2), (bar, 3)) }
        try read(&run, "clefs, octaves and voices", page)

        // Halves and whole notes, and chords of both.
        let long = P(right: [[nil, nil, nil, nil], [nil, nil, nil, nil]], left: [[2, nil, 3, nil], [nil, nil, nil, nil]])
        long.put(0, 0, 0, [5, 7], .init(type: 2), at: 0)
        long.put(0, 0, 960, [4, 6, 8], .init(type: 2, dots: 1), at: 1)
        for (staff, heights) in [(0, [5, 7]), (1, [2])] {
            for height in heights { long.sign(0xE0A2, P.x(1, 0) - 0.84 * u, P.y(1, staff, height)) }
            var own = Sheet.Event(pitches: heights.map { Sheet.Pitch(step: (staff == 0 ? Sheet.Clef.treble : .bass).low + $0, alter: 0) }, length: .init(type: 1))
            own.spot = CGPoint(x: P.x(1, 0) + 20, y: P.y(1, staff, heights[0]))
            long.change { $0.bars[1].voices[staff].events = [own] }
        }
        long.slur((P.x(0, 0), P.over(0, 0.8)), (P.x(1, 0), P.over(0, 0.8)), high: 2)
        try read(&run, "halves and whole notes", long)
    }

    /// The reader gives a place that is some spaces off, much too far, on another staff, or a clef that is wrong.
    private static func strayHeads(_ run: inout WholeRun) throws {
        func moved(_ page: P, _ bar: Int, _ x: Double, _ y: Double, steps: Int = 0) {
            page.change { sheet in for voice in 0...1 { for event in sheet.bars[bar].voices[voice].events.indices {
                sheet.bars[bar].voices[voice].events[event].spot!.x += x
                sheet.bars[bar].voices[voice].events[event].spot!.y += y
                for pitch in sheet.bars[bar].voices[voice].events[event].pitches.indices { sheet.bars[bar].voices[voice].events[event].pitches[pitch].step += steps }
            } } }
        }
        let page = P.tune(8)
        for bar in 0..<8 { page.slur(0, (bar, 0), (bar, 2)) }
        moved(page, 1, 3 * u, 0)
        moved(page, 3, 0, -330)
        moved(page, 4, 0, 0, steps: 16)
        moved(page, 5, 9 * u, 0)
        moved(page, 6, -4 * u, 10)
        moved(page, 7, 0, 3000)
        try read(&run, "bars that stand elsewhere", page)
        // All of them: nothing can be looked for.
        let gone = P.tune(2)
        for bar in 0..<2 { moved(gone, bar, 0, 4000) }
        try read(&run, "no bar at a staff", gone)
        // Two heads for one note, and one head for two.
        let close = P(right: [[5, 6, 7, 6], [7, nil, 5, 6]], left: [[2, 3, 2, 1], [1, 2, 3, 2]])
        close.put(0, 0, 200, [5])
        close.put(1, 0, 90, [6], .init(type: 8), at: 1)
        close.change { $0.bars[1].voices[0].events[2].spot!.x = P.x(1, 90); $0.bars[1].voices[0].events[1].spot!.x = P.x(1, 1000) }
        try read(&run, "heads close together", close)
    }

    /// In bars that did not add up a head stands where no note was read: put in, or not, each time for another reason.
    private static func leftOut(_ run: inout WholeRun) throws {
        let none: [Int?] = [nil, nil, nil, nil], left: [Int?] = [2, 3, 2, 1], half = Sheet.Length(type: 2), quarter = Sheet.Length(), page = P(right: Array(repeating: none, count: 8), left: Array(repeating: left, count: 8))
        // Each: what was read, with the place where it is drawn, and the heads that were not.
        let bars: [(read: [(tick: Int, height: Int, length: Sheet.Length)], missed: [(tick: Int, height: Int)])] = [
            ([(0, 5, half), (960, 7, quarter), (1440, 6, quarter)], [(480, 8)]),
            ([(0, 6, half), (960, 5, quarter), (1440, 7, quarter)], [(480, 6)]),
            ([(0, 5, .init(type: 2, dots: 1)), (1440, 6, quarter)], [(720, 7)]),
            ([(0, 5, .init(type: 2, actual: 3, normal: 2)), (640, 6, .init(type: 4, actual: 3, normal: 2)), (960, 7, .init(type: 4, actual: 3, normal: 2)), (1280, 6, .init(type: 2, actual: 3, normal: 2))], [(320, 8)]),
            ([(0, 5, quarter), (960, 7, quarter), (1440, 6, quarter)], [(480, 6)]),
            ([(0, 5, .init(type: 16)), (480, 7, .init(type: 32)), (600, 6, .init(type: 32)), (720, 5, .init(type: 16))], [(240, 8)]),
            ([(0, 5, half), (480, 7, quarter), (960, 6, quarter), (1440, 7, quarter)], [(240, 8)]),
            ([(0, 5, half), (960, 7, half)], [(480, 6)])]
        for (bar, own) in bars.enumerated() {
            for (place, note) in own.read.enumerated() { page.put(bar, 0, note.tick, [note.height], note.length, at: place) }
            for note in own.missed { page.put(bar, 0, note.tick, [note.height]) }
        }
        page.change { sheet in
            sheet.bars[0].sharps = 2
            sheet.bars[1].voices[0].events[0].pitches[0].alter = -1
            sheet.bars[4].voices[0].events.insert(.init(), at: 1)
            for bar in 0..<8 { sheet.bars[bar].isRepaired = true }
        }
        try read(&run, "in two sharps", page)
    }

    private static func leftOutSmall(_ run: inout WholeRun) throws {
        let none: [Int?] = [nil, nil, nil, nil], full: [Int?] = [5, 6, 7, 6], half = Sheet.Length(type: 2)
        let page = P(right: [none, full, full, none, none, full], left: [[2, 3, 2, 1], none, none, [1, 2, 3, 2], [2, 3, 2, 1], none])
        for (place, tick, length) in [(0, 0, half), (1, 177, .init()), (2, 278, .init())] { page.put(0, 0, tick, [5 + place], length, at: place) }
        page.put(0, 0, 86, [8])
        // The left hand, in the clef that came before; twice in one bar; a head that two voices share.
        for (place, tick) in [(0, 0), (1, 960), (2, 1440)] { page.put(1, 1, tick, [2 + place], tick == 0 ? half : .init(), at: place) }
        page.put(1, 1, 480, [6])
        for (place, tick) in [(0, 0), (1, 960), (2, 1440)] { page.put(2, 1, tick, [3], tick == 0 ? half : .init(), at: place) }
        page.put(2, 1, 480, [1])
        page.clef(2, 1, 0, "G")
        for (place, tick) in [(0, 0), (1, 960), (2, 1440)] { page.put(3, 0, tick, [5 + place], tick == 0 ? half : .init(), at: place) }
        page.put(3, 0, 480, [8])
        page.voice(3, 0, [(0, [5], .init(type: 1))])
        for (place, tick) in [(0, 0), (1, 640), (2, 1280), (3, 1600)] { page.put(4, 0, tick, [5 + place], place < 2 ? half : .init(), at: place) }
        for tick in [320, 960] { page.put(4, 0, tick, [4]) }
        page.change { sheet in
            sheet.bars[0].sharps = -3
            for (place, tick) in [0, 960, 1440].enumerated() {
                var own = Sheet.Event(pitches: [.init(step: Sheet.Clef.treble.low + 3 + place, alter: 0)], length: place == 0 ? half : .init())
                own.spot = CGPoint(x: P.x(5, tick), y: P.y(5, 1, 3 + place))
                sheet.bars[5].voices[1].events.append(own)
            }
            for bar in [0, 2, 3, 4, 5] { sheet.bars[bar].isRepaired = true }
        }
        // Of the last bar only the heads that were not read are there.
        page.put(5, 1, 480, [5])
        try read(&run, "in three flats", page)
    }

    // MARK: Slurs

    private static func slurs(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        page.slur(0, (0, 0), (0, 3))
        page.slur(1, (0, 1), (0, 2))
        // Its ends stand among the lines of the staff.
        page.slur((P.x(1, 0) + 3, P.y(1, 0, 6)), (P.x(1, 1440) - 3, P.y(1, 0, 8)), high: 4)
        page.slur((P.x(1, 0), P.y(1, 1, 7)), (P.x(1, 960), P.y(1, 1, 7)), high: 3)
        // One over the other, and one after the other.
        page.slur((P.x(2, 0), P.over(2, 1)), (P.x(2, 1440), P.over(2, 1)), high: 4)
        page.slur((P.x(2, 0) + 4, P.over(2, 0.5)), (P.x(2, 480), P.over(2, 0.5)), high: 1)
        for beat in 0..<3 { page.slur(0, (3, beat), (3, beat + 1), high: 2.6) }
        // Under the right hand, and over the left one.
        page.slur((P.x(2, 480), P.top(1, 0) + 6 * u), (P.x(3, 480), P.top(1, 0) + 6 * u), high: -1.5)
        page.slur((P.x(4, 0), P.top(2, 1) - 1.2 * u), (P.x(4, 1440), P.top(2, 1) - 1.2 * u), high: 1.6)
        // A little before its note, a little after it, and far above.
        page.slur((P.x(4, 480) - 9, P.over(4, 1)), (P.x(5, 480) + 9, P.over(4, 1)), high: 2)
        page.slur((P.x(5, 960) + 16, P.over(4, 2)), (P.x(5, 1440) - 20, P.over(4, 2)), high: 1)
        page.slur((P.x(6, 0), P.over(6, 7)), (P.x(6, 1440), P.over(6, 7)), high: 1.2)
        page.slur((P.x(6, 0), P.under(6, 6)), (P.x(7, 480), P.under(6, 6)), high: -1.2)
        // Steep, and nearly as flat as a line.
        page.slur((P.x(7, 0), P.over(6, 0.6)), (P.x(7, 1440), P.over(6, 4)), high: 1.6)
        page.slur((P.x(7, 480), P.under(6, 1)), (P.x(7, 1440), P.under(6, 1)), high: -0.45)
        try read(&run, "over and under", page)

        // Two voices in a hand, a chord with two slurs, one that is broken by stems and by a worn place.
        let voices = P.tune(6)
        for bar in [0, 2] { voices.voice(bar, 0, [(0, [1], .init(type: 2)), (960, [0], .init(type: 2))]) }
        voices.slur((P.x(0, 0), P.over(0, 1)), (P.x(0, 1440), P.over(0, 1)), high: 2)
        voices.slur((P.x(0, 0), P.top(0, 0) + 5.4 * u), (P.x(0, 960), P.top(0, 0) + 5.4 * u), high: -1.2)
        voices.slur((P.x(2, 0), P.top(1, 0) + 5.4 * u), (P.x(3, 0), P.top(1, 0) + 5.4 * u), high: -1.6)
        voices.arc((P.x(1, 0), P.over(0, 1)), (P.x(1, 1440), P.over(0, 1)), 2.5, without: [0.45...0.49])
        voices.arc((P.x(3, 0), P.over(2, 1)), (P.x(3, 1440), P.over(2, 1)), 2.5, without: [0.3...0.34, 0.6...0.63])
        voices.arc((P.x(4, 0), P.over(4, 1)), (P.x(4, 1440), P.over(4, 1)), 2.5, without: [0.35...0.5])
        // Drawn as two fine lines.
        for more in [0.0, 5] { voices.arc((P.x(5, 0), P.over(4, 1) - more), (P.x(5, 1440), P.over(4, 1) - more), 2, width: 1.2) }
        voices.slur((P.x(4, 0), P.under(4, 0.8)), (P.x(4, 480), P.under(4, 0.8)), high: -0.8)
        voices.stroke([(P.x(4, 240), P.under(4, 0)), (P.x(4, 240), P.under(4, 4))], 3)
        try read(&run, "two voices and broken lines", voices)
    }

    private static func slursOverLines(_ run: inout WholeRun) throws {
        let page = P.tune(12), end = P.right + 6
        func open(_ bar: Int, _ beat: Int, staff: Int = 0) { let y = staff == 0 ? P.over(bar, 0.6) : P.under(bar, 0.6), up = staff == 0 ? -0.8 * u : 0.8 * u; page.slur((P.x(bar, 480 * beat), y), (end, y + up), high: staff == 0 ? 0.9 : -0.9) }
        func rest(_ bar: Int, _ beat: Int, staff: Int = 0, from: Double = 4) { let y = staff == 0 ? P.over(bar, 0.6) : P.under(bar, 0.6), up = staff == 0 ? -0.6 * u : 0.6 * u; page.slur((P.x(bar, 0) - from * u, y + up), (P.x(bar, 480 * beat), y), high: staff == 0 ? 0.9 : -0.9) }
        open(1, 2); rest(2, 1)
        open(1, 1, staff: 1); rest(2, 2, staff: 1)
        open(3, 3)                                   // nothing is seen of it in the next line
        open(5, 1); rest(6, 1, staff: 1)             // what goes on there is the other hand's
        rest(8, 2)                                   // the line before has none
        open(7, 2, staff: 1); rest(8, 0, staff: 1, from: 2)
        open(9, 2)                                   // a double bar line stands at its end
        open(11, 2)                                  // the last line
        page.change { sheet in
            sheet.bars[9].edge = "light-light"
            // The line after begins with a small note: the slur ends with the large one.
            var small = Sheet.Event(pitches: [.init(step: 39, alter: 0)], length: .init(type: 8), isGrace: true)
            small.spot = CGPoint(x: P.x(4, 0) - 30, y: P.y(4, 0, 9))
            sheet.bars[4].voices[0].events.insert(small, at: 0)
        }
        try read(&run, "six lines", page)
    }

    private static func noSlurs(_ run: inout WholeRun) throws {
        let page = P.tune(6), straight = { (bar: Int, from: Int, to: Int, y: Double) in page.stroke([(P.x(bar, from), y), (P.x(bar, to), y)], 2) }
        straight(0, 0, 1440, P.over(0, 2))
        straight(0, 0, 240, P.under(0, 2))
        // The bracket of an ending, a wave, a line that rises, a beam, a frame, a very thick curve and a tiny one.
        page.stroke([(P.x(1, 0), P.over(0, 1)), (P.x(1, 0), P.over(0, 3)), (P.x(1, 1440), P.over(0, 3)), (P.x(1, 1440), P.over(0, 1))], 2)
        page.stroke((0...120).map { k in (P.x(2, 0) + 2.4 * Double(k), P.over(2, 2) - 14 * sin(Double(k) / 120 * 2 * .pi)) }, 2)
        page.stroke((0...40).map { k in (P.x(3, 0) + 1.2 * Double(k), P.over(2, 2) - 8 * sin(Double(k) / 40 * 2 * .pi)) }, 2)
        page.stroke([(P.x(3, 960), P.over(2, 1)), (P.x(3, 1440), P.over(2, 4))], 2)
        page.stroke([(P.x(4, 0), P.over(4, 2)), (P.x(4, 960), P.over(4, 2.5))], 6)
        page.stroke([(P.x(5, 0), P.over(4, 3)), (P.x(5, 480), P.over(4, 3)), (P.x(5, 480), P.over(4, 1)), (P.x(5, 0), P.over(4, 1)), (P.x(5, 0), P.over(4, 3))], 2)
        page.arc((P.x(5, 960), P.over(4, 1)), (P.x(5, 1440), P.over(4, 1)), 1.5, width: 7)
        page.slur((P.x(2, 480) - 5, P.under(2, 1)), (P.x(2, 480) + 5, P.under(2, 1)), high: -0.5)
        page.slur((P.x(3, 480) - 9, P.under(2, 1)), (P.x(3, 480) + 9, P.under(2, 1)), high: -0.5)
        // Under the page and over it, where no staff is near.
        page.slur((P.x(4, 0), P.under(4, 14.5)), (P.x(4, 1440), P.under(4, 14.5)), high: -1)
        page.slur((P.x(0, 0), P.over(0, 11)), (P.x(0, 1440), P.over(0, 11)), high: 0.9)
        try read(&run, "straight lines and waves", page)
    }

    /// What the reader had seen itself, beside what the ink shows.
    private static func slursRead(_ run: inout WholeRun) throws {
        func slur(_ bar: Int, _ from: Int, _ to: Int, voice: Int = 0, bars: Int = 0) -> Sheet.Slur { .init(from: .init(bar: bar, voice: voice, event: from), to: .init(bar: bar + bars, voice: voice, event: to)) }
        let page = P.tune(8)
        page.slur(0, (0, 0), (0, 3))
        page.slur(0, (1, 0), (1, 2))
        page.slur(0, (2, 1), (2, 3))
        page.slur(1, (3, 0), (3, 2))
        page.slur(0, (5, 2), (5, 3))
        page.slur(0, (6, 0), (6, 1)); page.slur(0, (6, 1), (6, 3))
        page.change { sheet in
            sheet.set(slurs: [slur(0, 0, 2), slur(1, 1, 2), slur(2, 0, 2), slur(3, 0, 3), slur(3, 1, 3, voice: 1), slur(4, 0, 3), slur(4, 1, 2, voice: 1), slur(5, 0, 2), slur(6, 0, 1), slur(6, 1, 3), slur(6, 3, 0, bars: 1), slur(7, 1, 0, voice: 1)])
            // Dots over a key that is struck twice; held without them; at the end of a bar; with a slur that is there.
            func tied(_ bar: Int, _ event: Int, _ marks: Set<String>) { sheet.bars[bar].voices[1].events[event].pitches[0].isTied = true; sheet.bars[bar].voices[1].events[event].marks = marks }
            tied(0, 0, ["staccato"]); tied(1, 1, ["tenuto"]); tied(2, 3, ["staccato"]); tied(3, 0, ["staccato"]); tied(3, 1, ["staccato", "accent"])
            sheet.bars[5].voices[1].events[2].marks = ["staccato"]
        }
        try read(&run, "both see slurs", page)
    }

    private static func slursOfSmallNotes(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        func small(_ bar: Int, _ tick: Int, _ height: Int, _ place: Int, before: Double = 2.4) { page.small(bar, tick, height, 0xE562, before: before, at: place) }
        func under(_ bar: Int, _ tick: Int, _ height: Int, from: Double = 2.4) { let y = P.y(bar, 0, height) + 0.9 * u; page.slur((P.x(bar, tick) - from * u, y), (P.x(bar, tick), y), high: -0.7) }
        small(0, 480, 9, 1); under(0, 480, 9)
        // A slur that ends at the large note behind a small one: a long one, and one from the note before.
        small(1, 1440, 9, 3); page.slur((P.x(1, 0), P.over(0, 3.4)), (P.x(1, 1440), P.over(0, 3.4)), high: 1.5)
        small(2, 960, 9, 2); page.slur((P.x(2, 480), P.over(2, 3)), (P.x(2, 960), P.over(2, 3)), high: 2.4)
        // From the small one on to a later note.
        small(3, 480, 9, 1); page.slur((P.x(3, 480) - 2.4 * u, P.over(2, 3.2)), (P.x(3, 1440), P.over(2, 3.2)), high: 1.6)
        // Two small ones, and a slur from the first to the large note.
        small(4, 960, 9, 2, before: 4.2); small(4, 960, 8, 3, before: 2.2); page.slur((P.x(4, 960) - 4.2 * u, P.over(4, 3.2)), (P.x(4, 960), P.over(4, 3.2)), high: 1)
        // The reader had the short one itself.
        small(5, 480, 9, 1); small(6, 480, 9, 1)
        page.slur((P.x(6, 0), P.over(6, 3.2)), (P.x(6, 1440), P.over(6, 3.2)), high: 1.5)
        page.slur(1, (7, 0), (7, 2))
        page.change { sheet in
            sheet.set(slurs: [.init(from: .init(bar: 5, voice: 0, event: 1), to: .init(bar: 5, voice: 0, event: 2)), .init(from: .init(bar: 6, voice: 0, event: 1), to: .init(bar: 6, voice: 0, event: 2))])
        }
        try read(&run, "small notes with curves", page)
    }

    // MARK: Hairpins

    private static func hairpins(_ run: inout WholeRun) throws {
        let page = P.tune(12), middle = { (bar: Int) in P.top(bar / 2, 0) + 7.5 * u }, first = { (bar: Int) in P.x(bar, 0) }
        page.hairpin(P.x(0, 0), P.x(0, 480), middle(0), open: 0, close: 1.2); page.hairpin(P.x(0, 960), P.x(0, 1440), middle(0), open: 1.2, close: 0)
        // It goes on in the next line.
        page.hairpin(P.x(1, 480), P.right - 6, middle(1), open: 0, close: 1.4); page.hairpin(first(2) - 10, P.x(2, 960), middle(2), open: 0.8, close: 1.8)
        page.hairpin(P.x(3, 0), P.right - 6, middle(3), open: 1.8, close: 0.8); page.hairpin(first(4) - 10, P.x(4, 960), middle(4), open: 1.2, close: 0)
        // It does not: the new one begins at nothing, falls where the old one grew, or the old one ended before.
        page.hairpin(P.x(5, 960), P.right - 6, middle(5), open: 0, close: 1.2); page.hairpin(first(6), P.x(6, 960), middle(6), open: 0, close: 1.2)
        page.hairpin(P.x(7, 960), P.right - 6, middle(7), open: 0, close: 1.2); page.hairpin(first(8) - 10, P.x(8, 960), middle(8), open: 1.2, close: 0)
        page.hairpin(P.x(9, 0), P.x(9, 960), middle(9), open: 0, close: 1.2); page.hairpin(first(10) - 10, P.x(10, 960), middle(10), open: 0.8, close: 1.8)
        // Over both bars of a line, under the left hand and over the right one.
        page.hairpin(P.x(2, 0), P.x(3, 480), P.under(2, 3), open: 0, close: 2.2)
        page.hairpin(P.x(4, 480), P.x(5, 0), P.over(4, 3), open: 1.4, close: 0)
        // Its two halves with a gap, as a bar line leaves them, and two that only stand side by side.
        page.hairpin(P.x(6, 0), P.x(6, 960), P.under(6, 3), open: 0, close: 0.8); page.hairpin(P.x(6, 960) + 32, P.x(7, 480), P.under(6, 3), open: 0.95, close: 1.7)
        page.hairpin(P.x(8, 0), P.x(8, 960), P.under(8, 3), open: 0, close: 1.2); page.hairpin(P.x(8, 960) + 32, P.x(9, 960), P.under(8, 3), open: 0, close: 1.2)
        page.hairpin(P.x(10, 0), P.x(10, 960), P.under(10, 2.4), open: 0, close: 0.8); page.hairpin(P.x(10, 960) + 32, P.x(11, 480), P.under(10, 4.2), open: 0.95, close: 1.7)
        page.change { $0.bars[3].signs = [.init(name: "crescendo", staff: 0, tick: 0), .init(name: "stop", staff: 0, tick: 960), .init(name: "f", staff: 0, tick: 0)] }
        try read(&run, "six lines", page)

        // Swelling and falling in one, one over the other, between notes far apart, and as short as one note.
        let far: [Int?] = [5, nil, nil, 6], wide = P(right: [far, far, [5, 6, 7, 6], [7, 6, 5, 6]], left: [[2, nil, nil, 1], [1, nil, nil, 2], [2, 3, 2, 1], [1, 2, 3, 2]]), y = P.top(0, 0) + 7.5 * u
        wide.change { sheet in for bar in 0...1 { for voice in 0...1 { sheet.bars[bar].voices[voice].events[0].length = .init(type: 2, dots: 1) } } }
        wide.hairpin(P.x(0, 720), P.x(0, 1440), y, open: 0, close: 1.2)
        wide.hairpin(P.x(1, 0), P.x(1, 700), y, open: 1.2, close: 0)
        for side in [-1.0, 1] { wide.stroke([(P.x(2, 0), P.top(1, 0) + 7.5 * u), (P.x(2, 800), P.top(1, 0) + (7.5 + 0.55 * side) * u), (P.x(3, 240), P.top(1, 0) + 7.5 * u)], 1.6) }
        for side in [-1.0, 1] { wide.stroke([(P.x(2, 0), P.under(2, 4 + 0.33 * side)), (P.x(2, 800), P.under(2, 4)), (P.x(3, 240), P.under(2, 4 + 0.33 * side))], 1.6) }
        wide.hairpin(P.x(3, 480), P.x(3, 1440), P.over(2, 2), open: 0, close: 1); wide.hairpin(P.x(3, 480), P.x(3, 1200), P.over(2, 3.7), open: 0, close: 1)
        wide.hairpin(P.x(0, 0) - 18, P.x(0, 0) + 20, P.under(0, 3), open: 1.2, close: 0)
        try read(&run, "notes far apart", wide)
    }

    private static func noHairpins(_ run: inout WholeRun) throws {
        let page = P.tune(6), line = { (from: (Double, Double), to: (Double, Double)) in page.stroke([from, to], 1.8) }
        // Left and right of the lines, high above and deep below.
        page.hairpin(8, 50, P.top(0, 0) + 7.5 * u, open: 0, close: 1)
        page.hairpin(1058, 1096, P.top(0, 0) + 7.5 * u, open: 0, close: 1)
        page.hairpin(P.x(0, 0), P.x(0, 960), P.over(0, 8), open: 0, close: 1)
        page.hairpin(P.x(4, 0), P.x(4, 960), P.under(4, 7), open: 0, close: 1)
        page.hairpin(P.x(5, 0), P.x(5, 960), P.under(4, 12), open: 0, close: 1)
        // Parallel; too far apart; hardly closing; wide open at both ends; only a part beside each other.
        let y = P.top(0, 0) + 7.5 * u, a = P.x(0, 0), b = P.x(1, 0), c = P.top(1, 0) + 7.5 * u
        line((a, y - 4), (a + 200, y - 4)); line((a, y + 4), (a + 200, y + 4))
        line((b, y - 2), (b + 250, y - 18)); line((b, y + 2), (b + 250, y + 18))
        line((a, c - 6), (a + 200, c - 7)); line((a, c + 6), (a + 200, c + 7))
        line((b, c - 8), (b + 250, c - 12)); line((b, c + 8), (b + 250, c + 12))
        line((a, P.under(2, 3)), (a + 200, P.under(2, 2.6))); line((a + 150, P.under(2, 3.2)), (a + 350, P.under(2, 4)))
        // One of the two is bent.
        for (x, isOver) in [(b, true), (b + 260, false)] {
            let y = P.under(2, 4)
            line((x, y), (x + 200, y + (isOver ? 12 : -12)))
            page.stroke((0...40).map { k in (x + 5 * Double(k), y - (isOver ? 1 : -1) * (8 * Double(k) / 40 + 3.2 * sin(Double(k) / 40 * .pi))) }, 1.8)
        }
        // Steep.
        line((a, P.over(4, 7)), (a + 190, P.over(4, 7) + 72)); line((a, P.over(4, 7)), (a + 190, P.over(4, 7) + 54))
        // Accents over notes, and a wedge that stems cross.
        for beat in 0..<4 { let x = P.x(5, 480 * beat); page.hairpin(x - 9, x + 10, P.over(4, 1.6), open: 1, close: 0) }
        page.hairpin(P.x(5, 0), P.x(5, 1440), P.top(2, 0) + 7.5 * u, open: 0, close: 1.4)
        for beat in 0..<9 { page.stroke([(P.x(5, 160 * beat) + 12, P.top(2, 0) + 5 * u), (P.x(5, 160 * beat) + 12, P.top(2, 0) + 10 * u)], 3) }
        try read(&run, "lines of many kinds", page)
        // At the rim of the picture.
        let edge = P.tune(2), low = P.under(0, 3)
        edge.hairpin(P.x(0, 0), P.x(0, 960), low, open: 0, close: 1.4)
        edge.hairpin(P.x(1, 960), 1098, low, open: 0, close: 1.4)
        try read(&run, "cut at the rim", edge, .init(cut: CGRect(x: 0, y: 100, width: 1100, height: low - 100 + 6)))
    }

    private static func both(_ run: inout WholeRun) throws {
        let page = P.tune(6), middle = { (bar: Int) in P.top(bar / 2, 0) + 7.5 * u }
        // A slur close to a hairpin, one that crosses it, a short swell that looks like a slur, one far from it, and one much longer than a slur.
        page.hairpin(P.x(0, 0), P.x(0, 1440), P.under(0, 3.6), open: 0, close: 1.2); page.slur(1, (0, 0), (0, 3))
        page.hairpin(P.x(1, 480), P.x(1, 960), middle(1), open: 0, close: 1); page.slur((P.x(1, 0), middle(1) - 0.7 * u), (P.x(1, 1440), middle(1) - 0.7 * u), high: -1.5)
        page.hairpin(P.x(2, 0), P.x(2, 360), P.over(2, 2), open: 0, close: 1.2); page.hairpin(P.x(2, 440), P.x(2, 800), P.over(2, 2), open: 1.2, close: 0)
        page.hairpin(P.x(3, 0), P.x(3, 960), P.over(2, 6), open: 0, close: 1); page.slur(0, (3, 0), (3, 2))
        page.hairpin(P.x(4, 0), P.x(5, 960), P.under(4, 4), open: 1.4, close: 0); page.slur(1, (4, 0), (4, 3)); page.slur(1, (5, 0), (5, 2))
        // Two arcs, as of a ring.
        page.slur((P.x(5, 480), P.over(4, 2)), (P.x(5, 960), P.over(4, 2)), high: 0.8); page.slur((P.x(5, 480), P.over(4, 2)), (P.x(5, 960), P.over(4, 2)), high: -0.8)
        // A curved stroke close under a word.
        page.text("espressivo", P.x(4, 0), P.over(4, 2), font: italic, size: 26); page.slur((P.x(4, 0) - 4, P.over(4, 0.45)), (P.x(4, 480), P.over(4, 0.45)), high: 1.2)
        try read(&run, "close to each other", page)
    }

    // MARK: Fingers

    private static func fingers(_ run: inout WholeRun) throws {
        for (name, font) in [("bold letters", "TimesNewRomanPS-BoldMT"), ("plain letters", "Helvetica"), ("the font of the signs", "")] {
            let page = P.tune(4)
            page.digits(0, 0, [1, 2, 3, 4], font: font); page.digits(1, 0, [5, 4, 3, 1], font: font); page.digits(0, 1, [5, 4, 3, 2], font: font); page.digits(1, 1, [1, 1, nil, 2], font: font)
            if font.isEmpty { page.digits(2, 0, [0, 2, 0, 5], font: font) } else { page.digits(2, 0, [font == "Helvetica" ? nil : 6, 7, 8, 9], font: font); page.digits(2, 1, [0, 0, 3, 8], font: font) }
            // Wedges, which are no 1, and one that is open at its foot.
            for beat in 0..<4 { page.sign(beat % 2 == 0 ? 0xE4A8 : 0xE4A6, P.x(3, 480 * beat) - 0.3 * u, P.over(2, 0.8)) }
            for beat in 0..<3 { page.sign(0xE4A9, P.x(3, 480 * beat) - 0.3 * u, P.under(2, 1)) }
            // Numbers of other sizes: of the bar, of a page.
            page.text("17", 66, P.over(2, 1.6), size: 15); page.text("23", 1000, 60, size: 40); page.text("3", P.x(2, 720), P.over(2, 4), size: 34)
            page.change { sheet in for (bar, event, mark) in [(0, 0, "staccatissimo"), (0, 1, "strong-accent"), (1, 0, "breath-mark"), (1, 1, "accent"), (3, 0, "staccatissimo")] { sheet.bars[bar].voices[0].events[event].marks = [mark] } }
            try read(&run, name, page)
        }
    }

    private static func fingersOfChords(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        func chord(_ bar: Int, _ beat: Int, _ heights: [Int], staff: Int = 0) { let own = page.note(bar, staff, 480 * beat, heights); page.change { $0.bars[bar].voices[staff].events[beat] = own } }
        func digit(_ digit: Int, _ bar: Int, _ beat: Int, over: Double, aside: Double = 0) { page.text("\(digit)", P.x(bar, 480 * beat) + aside * u, P.over(bar, over)) }
        func before(_ digit: Int, _ bar: Int, _ beat: Int, _ height: Int, aside: Double = 1.8, staff: Int = 0) { page.text("\(digit)", P.x(bar, 480 * beat) - aside * u, P.y(bar, staff, height) + 7) }
        page.digits(0, 0, [1, 2, 3, 4]); page.digits(0, 1, [5, 4, 3, 2])
        chord(1, 0, [3, 7]); digit(5, 1, 0, over: 2.6); digit(2, 1, 0, over: 1)
        chord(1, 2, [3, 5, 7]); digit(4, 1, 2, over: 2.6); digit(1, 1, 2, over: 1)
        chord(2, 0, [1, 3, 7]); for (place, own) in [5, 3, 1].enumerated() { digit(own, 2, 0, over: 4.2 - 1.6 * Double(place)) }
        chord(2, 2, [5, 7]); for (place, own) in [5, 4, 2].enumerated() { digit(own, 2, 2, over: 4.2 - 1.6 * Double(place)) }
        // Under the chord, before it at each height, and beside a single note.
        chord(3, 0, [3, 7]); page.text("3", P.x(3, 0), P.top(1, 0) + 5.6 * u)
        chord(3, 2, [2, 7]); before(1, 3, 2, 2); before(5, 3, 2, 7)
        chord(4, 0, [1, 7]); before(4, 4, 0, 1); chord(4, 2, [1, 7]); before(2, 4, 2, 6)
        before(3, 4, 1, 6); before(3, 4, 3, 6, aside: 3)
        // The left hand, two voices with a note each, a figure between two notes, and one that stands too high.
        chord(5, 0, [1, 4, 6], staff: 1); page.text("1", P.x(5, 0), P.under(4, 2.6)); page.text("5", P.x(5, 0), P.under(4, 4.3))
        page.voice(6, 0, [(0, [1], .init(type: 2)), (960, [0], .init(type: 2))]); digit(4, 6, 0, over: 2.6); digit(1, 6, 0, over: 1); digit(3, 6, 2, over: 1)
        digit(2, 7, 0, over: 1, aside: 3.9); digit(5, 7, 2, over: 6.5); digit(4, 7, 3, over: 9); digit(2, 6, 1, over: 1, aside: -0.9)
        page.text("2", P.x(7, 0), P.top(3, 0) + 3.4 * u)
        try read(&run, "chords", page)
    }

    private static func fingersTouched(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        for (bar, digits) in [(0, [1, 2, 3, 4]), (1, [4, 3, 2, 1]), (2, [5, 1, 5, 3])] { page.digits(bar, 0, digits); page.digits(bar, 1, digits.reversed()) }
        // A slur goes through each, close to its foot or its head.
        for (beat, digit) in [1, 2, 3, 4].enumerated() {
            let x = P.x(3, 480 * beat), y = P.over(2, 1.2)
            page.text("\(digit)", x, y)
            page.stroke([(x - 30, y + 1), (x + 30, y + 1)], 2)
        }
        for (beat, digit) in [4, 1, 5, 2].enumerated() {
            let x = P.x(4, 480 * beat), y = P.over(4, 1.5 + 1.3 * Double(beat))
            page.text("\(digit)", x, y)
            page.arc((x - 60, y + 6), (x + 60, y + 6), 2, width: 2)
        }
        // Struck through, half worn away, and beside the middle of the note.
        for (beat, digit) in [2, 3, 1, 4].enumerated() {
            let x = P.x(5, 480 * beat) + (beat == 1 ? 5 : 0), y = P.over(4, 1.5)
            page.text("\(digit)", x, y)
            page.stroke([(x - 26, y - 3 - 2 * Double(beat)), (x + 26, y - 3 - 2 * Double(beat))], 2 + Double(beat % 2))
        }
        // Two that stand close together, one under the staff on a beam, and letters in which figures can be seen.
        page.text("12", P.x(6, 480), P.over(6, 1)); page.text("14", P.x(6, 960), P.over(6, 1))
        page.text("3", P.x(6, 1440), P.top(3, 0) + 6.4 * u); page.stroke([(P.x(6, 1200), P.top(3, 0) + 6.5 * u), (P.x(6, 1680), P.top(3, 0) + 6.5 * u)], 5)
        page.text("dolce 2", P.x(7, 0), P.over(6, 1.4), font: "TimesNewRomanPS-BoldItalicMT")
        page.slur((P.x(7, 960) - 16, P.over(6, 1)), (P.x(7, 1440), P.over(6, 1)), high: 1.4); page.text("4", P.x(7, 960), P.over(6, 1))
        try read(&run, "on lines and curves", page)

        // So many that are not clear that they are something else.
        let many = P.tune(4)
        many.digits(0, 0, [1, 2, 3, 4]); many.digits(0, 1, [4, 3, 2, 1])
        for bar in 1..<4 { for beat in 0..<8 {
            let x = P.x(bar, 480 * (beat % 4)), y = beat < 4 ? P.over(bar, 2) : P.under(bar, 3.2)
            many.text("\(beat % 4 + 1)", x, y)
            many.stroke([(x - 20, y - 8), (x + 20, y - 8)], 3.4)
        } }
        try read(&run, "many that are not clear", many)
        // A figure at the end of a slur: the curve begins beside it.
        let ends = P.tune(4)
        ends.digits(0, 0, [1, 2, 3, 4]); ends.digits(1, 0, [3, nil, nil, 2]); ends.digits(2, 1, [5, nil, nil, 1]); ends.digits(3, 0, [4, nil, 5, nil])
        ends.slur((P.x(1, 0) + 1.6 * u, P.over(0, 1.5)), (P.x(1, 1440) - 1.6 * u, P.over(0, 1.5)), high: 1)
        ends.slur((P.x(2, 0) + 2.4 * u, P.under(2, 1.8)), (P.x(2, 1440) - 2.4 * u, P.under(2, 1.8)), high: -1)
        ends.slur((P.x(3, 0) + 1.2 * u, P.over(2, 1.5)), (P.x(3, 960) - 3.2 * u, P.over(2, 1.5)), high: 1)
        try read(&run, "beside slurs", ends)
    }

    /// The reader had taken the figure before a note for a sharp, flat or natural sign; one that is there stays.
    private static func figuresAsSigns(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        page.digits(0, 0, [1, 2, 3, 4]); page.digits(0, 1, [5, 4, 3, 2])
        /// `alters`: of the two notes as they were read. `sign`: what stands on the page before the chord.
        func chord(_ bar: Int, _ beat: Int, _ alters: [Int], sign: UInt16? = nil, at height: Int = 7, staff: Int = 0) {
            let own = page.note(bar, staff, 480 * beat, [3, 7]), x = P.x(bar, 480 * beat)
            page.text("5", x - (sign == nil ? 1.8 : 3.3) * u, P.y(bar, staff, 7) + 7)
            if let sign { page.sign(sign, x - 1.9 * u, P.y(bar, staff, height)) }
            page.change { sheet in
                sheet.bars[bar].voices[staff].events[beat] = own
                for (pitch, alter) in alters.enumerated() { sheet.bars[bar].voices[staff].events[beat].pitches[pitch].alter = alter }
            }
        }
        chord(1, 0, [0, 1]); chord(1, 2, [0, 1])
        chord(2, 0, [0, 1], sign: 0xE262); chord(2, 2, [0, -1], sign: 0xE260)
        chord(3, 1, [0, 0], sign: 0xE261); chord(3, 3, [1, 0])
        chord(4, 0, [0, -1], staff: 1); chord(4, 2, [0, 1], sign: 0xE262, staff: 1)
        // Close over a note, far over it, and over a small one.
        page.change { sheet in sheet.bars[5].voices[0].events[0].pitches[0].alter = 1; sheet.bars[5].voices[0].events[2].pitches[0].alter = 1; sheet.bars[5].voices[0].events[3].pitches[0].alter = -1 }
        page.text("3", P.x(5, 0) - 6, P.y(5, 0, 6) - 1.1 * u); page.text("2", P.x(5, 960), P.over(4, 4)); page.text("1", P.x(5, 1440), P.y(5, 0, 6) - 1.3 * u)
        page.small(6, 480, 9, 0xE562, at: 1); page.small(6, 1440, 9, 0xE562, at: 4)
        page.sign(0xE262, P.x(6, 1440) - 4.6 * u, P.y(6, 0, 9), size: 0.65)
        for tick in [480, 1440] { page.text("2", P.x(6, tick) - 3.1 * u, P.y(6, 0, 9) - 1.2 * u) }
        // In the clef that holds there.
        page.clef(7, 0, 0, "F"); chord(7, 1, [0, 1]); chord(7, 3, [0, 1], sign: 0xE262)
        page.change { sheet in
            sheet.bars[0].sharps = 1
            for event in [1, 4] { sheet.bars[6].voices[0].events[event].pitches[0].alter = 1 }
            for event in [1, 3] { for pitch in 0...1 { sheet.bars[7].voices[0].events[event].pitches[pitch].step += Sheet.Clef.bass.low - Sheet.Clef.treble.low } }
        }
        try read(&run, "in one sharp", page)
    }

    // MARK: Small notes and ornaments

    private static func smallNotes(_ run: inout WholeRun) throws {
        // Short ones with their stroke, up and down, for eighths and sixteenths; long ones; two in a row; a chord of two voices.
        for (name, most) in [("most with the stroke", UInt16(0xE560)), ("most without", 0xE562)] {
            let page = P.tune(8)
            for (bar, height) in [(0, 9), (1, 10)] { page.small(bar, 480, height, most, at: 1); page.small(bar, 1440, height, most, at: 4) }
            page.small(2, 480, 9, 0xE561, at: 1); page.small(2, 1440, 9, 0xE563, at: 4)
            page.small(3, 480, 9, 0xE560, 16, at: 1); page.small(3, 1440, 9, 0xE562, 16, at: 4)
            page.small(4, 480, 9, 0xE562, before: 4.4, at: 1); page.small(4, 480, 8, 0xE562, at: 2); page.small(4, 1440, 9, 0xE560, 32, at: 5)
            page.small(5, 480, 9, 0xE560, at: 1); page.small(5, 480, -3, 0xE561, staff: 1, at: 1)
            page.change { sheet in
                var other = sheet.bars[5].voices[0].events[1]
                other.pitches[0].step -= 2
                sheet.bars[5].voices.append(.init(staff: 0, events: [.init(length: .init(type: 4)), other, .init(length: .init(type: 2))]))
            }
            // A head alone, and one among the lines.
            page.sign(0xE0A4, P.x(6, 480) - 2.8 * u, P.y(6, 0, 9), size: 0.66)
            page.change { sheet in var own = Sheet.Event(pitches: [.init(step: 39, alter: 0)], length: .init(type: 8), isGrace: true); own.spot = CGPoint(x: P.x(6, 480) - 2.4 * u, y: P.y(6, 0, 9)); sheet.bars[6].voices[0].events.insert(own, at: 1) }
            page.small(7, 480, 5, 0xE560, at: 1); page.small(7, 1440, 4, 0xE562, at: 4)
            try read(&run, name, page)
        }
    }

    /// Nothing on the page shows whether they have the stroke.
    private static func smallNotesUnclear(_ run: inout WholeRun) throws {
        let page = P.tune(2)
        page.small(0, 480, 5, 0xE560, at: 1); page.small(0, 1440, 4, 0xE562, at: 4); page.small(1, 480, 3, 0xE562, 16, at: 1)
        try read(&run, "among the lines", page)
        // A stroke that is half there, and lines that only cross the note.
        let half = P.tune(4)
        for (bar, tick, place) in [(0, 480, 1), (0, 1440, 4), (1, 480, 1)] { half.small(bar, tick, 9, 0xE562, at: place) }
        let x = P.x(0, 480) - 2.4 * u, y = P.y(0, 0, 9)
        half.stroke([(x - 2, y - 14), (x + 10, y - 22)], 2); half.stroke([(x + 88, y - 20), (x + 112, y - 20)], 2); half.stroke([(P.x(1, 480) - 2.9 * u, y - 10), (P.x(1, 480) - 1.4 * u, y - 24)], 2)
        half.small(2, 480, 9, 0xE560, at: 1); half.small(3, 480, 9, 0xE562, at: 1)
        try read(&run, "half a stroke", half)
        for (name, size) in [("larger", 1.5), ("smaller", 0.7)] { try read(&run, name, half, .init(size: size)) }
        let whole = P.tune(2)
        whole.small(0, 480, 9, 0xE560, at: 1); whole.small(1, 480, 9, 0xE562, at: 1)
        try read(&run, "at the upper edge", whole, .init(cut: CGRect(x: 0, y: P.y(0, 0, 9) - 1.5 * u, width: 1100, height: 400)))
    }

    nonisolated private static let ornamented: [UInt16] = [0xE566, 0xE56D, 0xE56C, 0xE56E, 0xE567, 0xE568]
    private static func ornaments(_ run: inout WholeRun) throws {
        // Each over its note: the reader saw nothing, the same one, or another.
        for (name, marks) in [("nothing was read", []), ("read as a mordent", ["mordent"]), ("read as a turn", ["turn", "accent"])] as [(String, Set<String>)] {
            let page = P.tune(6)
            for (place, code) in ornamented.enumerated() {
                let (bar, beat) = (place / 2, 2 * (place % 2))
                page.sign(code, P.x(bar, 480 * beat) - 1.1 * u, P.over(bar, 1.2))
                page.change { $0.bars[bar].voices[0].events[beat].marks = marks }
            }
            // Over the left hand, high above, after the note, and signs that are none of them.
            page.sign(0xE566, P.x(3, 480) - 1.1 * u, P.top(1, 1) - 1.4 * u); page.sign(0xE567, P.x(3, 960) - 1.1 * u, P.over(2, 5.5)); page.sign(0xE56C, P.x(3, 0) - 1.1 * u, P.over(2, 8))
            page.sign(0xE567, P.x(4, 720) - 1.1 * u, P.over(4, 1.2)); page.sign(0xE566, P.x(4, 1200) - 1.1 * u, P.over(4, 1.2)); page.sign(0xE568, P.x(4, 240) - 1.1 * u, P.over(4, 1.2))
            page.sign(0xE4C0, P.x(5, 0) - 1.2 * u, P.over(4, 1)); page.text("+", P.x(5, 480), P.over(4, 1), size: 30); page.stroke([(P.x(5, 960) - 16, P.over(4, 1.5)), (P.x(5, 960) + 16, P.over(4, 1.5))], 9); page.sign(0xE4A0, P.x(5, 1440) - 0.7 * u, P.over(4, 1))
            page.small(5, 480, 9, 0xE562, at: 1)
            // It was read at the note beside it, or at the other hand's.
            page.change { sheet in
                sheet.bars[4].voices[0].events[2].marks = marks; sheet.bars[4].voices[1].events[1].marks = marks; sheet.bars[3].voices[1].events[2].marks = marks; sheet.bars[3].voices[0].events[2].marks = marks
            }
            try read(&run, name, page)
        }
    }

    /// On a head at the upper line of its staff, so that the two are one spot.
    private static func ornamentsTouching(_ run: inout WholeRun) throws {
        let high = { (bar: Int) in P.over(bar, 0.35) }
        func page(_ bars: Int) -> P { P(right: Array(repeating: [8, 6, 8, 6], count: bars), left: Array(repeating: [2, 3, 2, 1], count: bars)) }
        // Each at the note to which the reader put one.
        func signs(_ page: P, _ codes: ArraySlice<UInt16>) {
            for (place, code) in codes.enumerated() {
                let (bar, beat) = (place / 2, 2 * (place % 2))
                page.sign(code, P.x(bar, 480 * beat) - 1.1 * u, high(bar))
                page.change { $0.bars[bar].voices[0].events[beat].marks = ["mordent"] }
            }
        }
        let own = page(8)
        signs(own, ornamented[...])
        // At the note beside it, with two that were read beside one sign, at a note beside which one touches, and none nearby.
        own.sign(0xE566, P.x(3, 480) - 1.1 * u, P.over(3, 1.2)); own.sign(0xE567, P.x(4, 480) - 1.1 * u, P.over(4, 1.2)); own.sign(0xE566, P.x(5, 960) - 1.1 * u, high(5)); own.sign(0xE56D, P.x(6, 960) - 1.1 * u, P.over(6, 1.2))
        own.change { sheet in
            sheet.bars[3].voices[0].events[2].marks = ["mordent", "staccato"]
            sheet.bars[4].voices[0].events[2].marks = ["turn"]
            sheet.bars[5].voices[0].events[3].marks = ["mordent"]
            sheet.bars[6].voices[0].events[1].marks = ["mordent"]; sheet.bars[6].voices[0].events[3].marks = ["mordent"]
        }
        own.small(7, 480, 9, 0xE562, at: 1)
        own.change { $0.bars[7].voices[0].events[1].marks = ["mordent"] }
        try read(&run, "on the line", own)
        let worn = page(2)
        signs(worn, [0xE566, 0xE56D, 0xE567])
        worn.change { $0.bars[1].voices[0].events[2].marks = ["mordent"] }
        try read(&run, "on the line, in worn print", worn, .init(isWorn: true))
    }

    // MARK: Words

    private static let italic = "TimesNewRomanPS-ItalicMT", plain = "TimesNewRomanPSMT"
    private static func words(_ run: inout WholeRun) throws {
        let page = P.tune(6), middle = { (bar: Int) in P.top(bar / 2, 0) + 8.3 * u }
        func text(_ text: String, _ x: Double, _ y: Double, _ font: String = italic) { page.text(text, x, y, font: font, size: 26) }
        text("Andante (72)", 74, P.over(0, 2), plain); text("Little piece", 480, 62, plain); text("Anon. Op. 12", 890, 100, plain)
        text("cresc. - - -", P.x(0, 480), middle(0)); text("dolce 3", P.x(1, 0), P.over(0, 2)); text("Pesante", P.x(0, 0), P.under(0, 3.4)); page.text("m. d.", P.x(1, 960), middle(1), font: italic, size: 22); text("m.s.", P.x(1, 1440), P.under(0, 3.4))
        text("Menuetto", 74, P.over(2, 2), plain); text("ritard.", P.x(2, 960), P.over(2, 2)); text("a tempo", P.x(3, 480), P.over(2, 2)); text("mf", P.x(2, 480), middle(2)); text("p sempre", P.x(3, 0), middle(3)); text("Led.", P.x(2, 480), P.under(2, 3.4)); text("Led. legato", P.x(3, 480), P.under(2, 3.4))
        text("allegro", 74, P.over(4, 2)); text("D.C. al Fine", P.x(5, 480), P.over(4, 2), plain); text("Ped. 2", P.x(4, 0), P.under(4, 3.4)); text("Little piece Op. 12", P.x(4, 480), P.under(4, 5.9), plain); text("legato", P.x(4, 960), P.under(4, 3.4)); text("legato", P.x(5, 480), P.under(4, 3.4)); text("calando", P.x(4, 960), middle(4))
        page.change { sheet in
            sheet.bars[1].edge = "light-heavy"
            sheet.bars[4].signs = [.init(name: "words", staff: 1, tick: 960, text: "legato")]
        }
        try read(&run, "markings", page)
    }

    private static func otherWords(_ run: inout WholeRun) throws {
        let page = P.tune(8), middle = { (bar: Int) in P.top(bar / 2, 0) + 8.3 * u }
        func text(_ text: String, _ x: Double, _ y: Double, _ font: String = italic, size: Double = 26) { page.text(text, x, y, font: font, size: size) }
        // Misspelt as a letter that is worn makes it, with a capital, and with what stands beside a word.
        text("cantabiie", P.x(0, 0), middle(0)); text("Stacceto", P.x(1, 0), middle(1)); text("espressivo", P.x(0, 0), P.under(0, 3.4)); text("| dolce |", P.x(1, 0), P.under(0, 3.4)); text("I Lento", P.x(1, 0), P.over(0, 2), plain)
        // Of other alphabets, scraps, single letters, figures.
        text("\u{6162}\u{677F}", P.x(2, 0), middle(2), "PingFangSC-Regular"); text("\u{043C}\u{0435}\u{0434}\u{043B}\u{0435}\u{043D}\u{043D}\u{043E}", P.x(3, 0), middle(3), plain); text("xq", P.x(2, 0), P.under(2, 3.4)); text("a b", P.x(2, 960), P.under(2, 3.4)); text("1 2 1 2", P.x(3, 0), P.under(2, 3.4), plain); text("?! ;:", P.x(3, 960), P.under(2, 3.4), plain)
        // Two markings beside each other, one under the other, and one of three words.
        text("poco", P.x(4, 0), middle(4)); text("dolce", P.x(4, 0) + P.width("poco", italic, 26) + 3.8 * u, middle(4)); text("piano", P.x(5, 0), P.under(4, 3.2)); text("sempre", P.x(5, 0) + 30, P.under(4, 5.2)); text("poco a poco", P.x(5, 0), middle(5))
        text("Coda", P.x(6, 960), P.over(6, 2), plain); text("Tempo [60]", P.x(7, 0), P.over(6, 2), plain); text("rit. 2", P.x(6, 0), middle(6)); text("Ped. 7", P.x(6, 0), P.under(6, 3.4)); text("(simile)", P.x(7, 0), middle(7)); text("fff", P.x(7, 960), middle(7)); text("Ted.", P.x(7, 0), P.under(6, 3.4)); text("tranquillo", P.x(7, 960), P.under(6, 3.4), "TimesNewRomanPS-BoldMT", size: 30)
        // Its letters stand on a line and are one spot with it.
        page.stroke([(P.x(7, 960) - 4, P.under(6, 3.4) + 1), (P.x(7, 960) + 125, P.under(6, 3.4) + 1)], 3)
        try read(&run, "of other kinds", page)
    }

    private static func wordsElsewhere(_ run: inout WholeRun) throws {
        let page = P.tune(4)
        func text(_ text: String, _ x: Double, _ y: Double, _ font: String = italic, size: Double = 26) { page.text(text, x, y, font: font, size: size) }
        // At the head of the page, in the margins, in a staff, deep below, in very large and very small letters.
        text("Lento", 74, 60, plain); text("moderato", 480, 70, plain); text("Anon", 900, 24, plain); text("sempre", P.x(0, 1540), P.top(0, 0) + 2.5 * u); text("legato", 2, P.under(0, 3)); text("simile", P.x(2, 0), P.under(2, 6.4)); text("sotto", P.x(3, 0), P.under(2, 9))
        text("GRAVE", P.x(1, 480), P.over(0, 2.4), plain, size: 46); text("tenuto", P.x(1, 480), P.under(0, 3), italic, size: 13); text("No. 7", 74, P.over(2, 2), plain)
        // Flats before heads are no letters, nor are frames.
        for (beat, height) in [6, 5, 6].enumerated() { page.sign(0xE260, P.x(2, 480 * (beat + 1)) - 1.8 * u, P.y(2, 0, height)); page.sign(0xE262, P.x(3, 480 * beat) - 2.2 * u, P.over(2, 1)) }
        page.stroke([(P.x(2, 960), P.under(2, 2)), (P.x(2, 960) + 72, P.under(2, 2)), (P.x(2, 960) + 72, P.under(2, 2) + 14), (P.x(2, 960), P.under(2, 2) + 14), (P.x(2, 960), P.under(2, 2))], 5)
        text("dolce", P.x(2, 0), P.over(2, 2)); text("dolce", P.x(3, 960), P.over(2, 2))
        page.change { $0.bars[2].signs = [.init(name: "words", staff: 0, tick: 0, text: "dolce")] }
        try read(&run, "around the staves", page)
        // The first line begins further right.
        let first = P.tune(2)
        first.text("legato", 14, P.under(0, 3), font: italic, size: 26); first.text("dolce", P.x(0, 960), P.under(0, 3), font: italic, size: 26)
        try read(&run, "left of an indented line", first, .init(blank: [CGRect(x: 50, y: P.top(0, 0) - 30, width: 115, height: 110), CGRect(x: 50, y: P.top(0, 1) - 20, width: 115, height: 76)]))
    }

    // MARK: A page with everything on it, as pictures come

    private static func full() -> P {
        let page = P.tune(4)
        page.digits(0, 0, [1, 2, 3, 4]); page.digits(0, 1, [5, 4, 3, 2])
        page.slur(0, (1, 0), (1, 1), high: 2.6); page.slur((P.x(1, 960), P.over(0, 2.8)), (P.right + 6, P.over(0, 3.4)), high: 0.8); page.slur((P.x(2, 0) - 4 * u, P.over(2, 3.4)), (P.x(2, 480), P.over(2, 3)), high: 0.9)
        page.hairpin(P.x(0, 0), P.x(0, 960), P.top(0, 0) + 7.5 * u, open: 0, close: 1.4); page.hairpin(P.x(3, 480), P.x(3, 1440), P.under(2, 3), open: 1.4, close: 0)
        page.sign(0xE566, P.x(2, 0) - 1.1 * u, P.over(2, 1.2)); page.sign(0xE567, P.x(2, 960) - 1.1 * u, P.over(2, 1.2)); page.sign(0xE56D, P.x(3, 960) - 1.1 * u, P.over(2, 1.2))
        page.small(3, 480, 9, 0xE560, at: 1); page.small(3, 1440, 9, 0xE562, at: 4)
        page.text("dolce", P.x(2, 0), P.top(1, 0) + 8.3 * u, font: italic, size: 26); page.text("Andante", 74, P.over(0, 3), font: plain, size: 26)
        page.change { sheet in
            sheet.bars[2].voices[0].events[0].marks = ["mordent"]; sheet.bars[2].voices[0].events[3].marks = ["turn"]; sheet.bars[3].voices[0].events[3].marks = ["inverted-mordent"]
            sheet.bars[0].voices[0].events[1].marks = ["staccatissimo"]
        }
        return page
    }
    private static func sizes(_ run: inout WholeRun) throws { for (name, size) in [("as it is", 1), ("a quarter larger", 1.25), ("half", 0.5)] { try read(&run, name, full(), .init(size: size)) } }
    private static func worn(_ run: inout WholeRun) throws {
        try read(&run, "lines worn away", full(), .init(isWorn: true))
        try read(&run, "blurred", full(), .init(blur: 2.2))
    }
    private static func pale(_ run: inout WholeRun) throws {
        try read(&run, "lines worn away, and blurred", full(), .init(size: 1.5, blur: 2.6, isWorn: true))
        // So blurred that no ornament can be told from another.
        let page = P.tune(2)
        page.sign(0xE566, P.x(0, 0) - 1.1 * u, P.over(0, 1.2)); page.sign(0xE567, P.x(1, 960) - 1.1 * u, P.over(0, 1.2))
        page.change { $0.bars[0].voices[0].events[0].marks = ["mordent"] }
        for blur in [3.1, 4] { try read(&run, "blurred by \(blur)", page, .init(size: 2, blur: blur, isWorn: true)) }
    }
    private static func leaning(_ run: inout WholeRun) throws { try read(&run, "it leans to the right", full(), .init(lean: 0.012)) }
    private static func nothing(_ run: inout WholeRun) throws {
        let page = P.tune(2), low = CGRect(x: 0, y: 0, width: 1100, height: 255)
        try read(&run, "one staff alone", page, .init(cut: low))
        page.change { sheet in for bar in 0...1 { sheet.bars[bar].voices = [0, 1].map { .init(staff: $0, events: [.init(length: .init(type: 0))]) } } }
        try read(&run, "rests alone", page)
        page.change { $0.bars = [] }
        try read(&run, "no bar was read", page)
        try read(&run, "white paper", P.tune(2), .init(blank: [CGRect(x: 0, y: 0, width: 1100, height: 520)]))
        try read(&run, "a scrap", P.tune(2), .init(cut: CGRect(x: 0, y: 100, width: 90, height: 300)))
        // What is corrected with the reader's file, with one that is none, and on white paper.
        let line = P.tune(2), file = Data(P.file(line.sheet, .init(), 1).utf8), white = try line.taken(.init(blank: [CGRect(x: 0, y: 0, width: 1100, height: 520)])).picture
        line.octaveLine("8", P.x(0, 0), P.over(0, 3), 20, corner: 1)
        for (name, file, picture) in [("its own file", file, line.picture()), ("no file", Data("no file".utf8), line.picture()), ("white paper", file, white)] {
            let own = ScanRepair.plain(line.sheet, file: file, picture: picture)
            run.say("\(name): \(own.changes.count) changes, \(own.doubts.count) doubts: " + (own.changes + own.doubts).map(\.words).joined(separator: " ")); own.sheet.told.forEach { run.say("  " + $0) }
        }
    }

    // MARK: Staves

    /// `turns`: with what is found out about how it lies, which looks at it once to five times more.
    private static func tell(_ run: inout WholeRun, _ name: String, _ picture: CGImage, turns: Bool = true) {
        run.say("picture: \(name)")
        if turns { let needed = ScanTurn.needed(picture); run.say("  \(needed.turns) turns, \(needed.look)") }
        guard let ink = ScanInk(picture) else { return run.say("  no staff") }
        run.say("  \(ink.width) by \(ink.height), lines \(String(format: "%.1f", ink.space)) apart, \(ink.isPale ? "pale" : "black"), \(ink.isBlurred ? "blurred" : "sharp"), \(ink.spots.count) spots")
        for staff in ink.staves {
            run.say("  staff \(Int(staff.left.rounded())) to \(Int(staff.right.rounded())), \(Int(staff.top(at: staff.left).rounded())) to \(Int(staff.top(at: staff.right).rounded())), \(String(format: "%.1f", staff.gap)) apart, clefs "
                + staff.clefs.map { "\($0.sign) at \(Int($0.x.rounded()))" }.joined(separator: ", ") + "; maybe " + Dictionary(grouping: staff.hints, by: \.sign).map { "\($0.key) at \(Int($0.value.map(\.x).min()!.rounded()))" }.sorted().joined(separator: ", "))
        }
        for turn in ink.turns { run.say("  turn at \(Int(turn.x.rounded())), \(Int(turn.y.rounded())) of the staff at \(Int(turn.staff.rounded()))\(turn.isClear ? "" : ", not clear")") }
    }
    private static func staves(_ run: inout WholeRun) throws {
        let page = P.tune(4)
        page.clef(1, 0, 0, "F"); page.clef(2, 0, 2, "G"); page.clef(3, 1, 2, "G"); page.sign(0xE062, P.x(3, 960) - 34, P.top(1, 0) + u, size: 0.62)
        // Turns over and under the upper staff, between the hands, the other way round, small and alone; and shapes as large as one.
        for (code, x, y) in [(UInt16(0xE567), P.x(0, 0), P.over(0, 1.5)), (0xE567, P.x(0, 960), P.top(0, 0) + 6 * u), (0xE567, P.x(1, 480), P.top(0, 1) - 1.5 * u), (0xE568, P.x(1, 1440), P.over(0, 1.5)), (0xE566, P.x(2, 480), P.over(2, 1.5)), (0xE567, 20, P.over(2, 1.5)), (0xE567, P.x(2, 0), P.over(2, 9))] { page.sign(code, x - 1.1 * u, y) }
        page.sign(0xE567, P.x(3, 480), P.over(2, 1.5), size: 0.5); page.sign(0xE567, P.x(3, 960), P.over(2, 1.5), size: 1.7); page.stroke([(P.x(3, 0), P.over(2, 2)), (P.x(3, 0) + 28, P.over(2, 2))], 14)
        tell(&run, "as it is", try page.taken(.init()).picture)
        for (name, look) in [("worn", P.Look(isWorn: true)), ("leaning", .init(lean: 0.02)), ("small", .init(size: 0.6))] { tell(&run, name, try page.taken(look).picture, turns: false) }
        let near = P.tune(2)
        near.clef(1, 0, 0, "F"); near.sign(0xE567, P.x(0, 0) - 1.1 * u, P.over(0, 1.5))
        tell(&run, "large and blurred", try near.taken(.init(size: 2, blur: 3.2)).picture)
    }
    private static func damaged(_ run: inout WholeRun) throws {
        // A staff in two pieces, one of which little is left, one without its lowest line under a line that is none, one with a hole in a line.
        let page = P.tune(8)
        page.stroke([(P.left, P.top(1, 0) - u), (P.right, P.top(1, 0) - u)], 1.5)
        page.stroke([(P.left, P.top(2, 1) + 5 * u), (P.right, P.top(2, 1) + 5 * u)], 1.5)
        func blank(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect { CGRect(x: x, y: y, width: width, height: height) }
        let holes = [blank(420, P.top(0, 0) - 30, 130, 110), blank(330, P.top(0, 1) - 20, 770, 100), blank(50, P.top(1, 0) + 4 * u - 3, 1000, 7), blank(50, P.top(2, 1) - 3, 1000, 7), blank(200, P.top(3, 0) + 2 * u - 2, 700, 4), blank(56, P.top(3, 1) - 30, 40, 110)]
        tell(&run, "with holes", try page.taken(.init(blank: holes)).picture, turns: false)
        try read(&run, "with holes", page, .init(blank: holes))
        // A table of dark boards beside the page, and a field of dots.
        let table = P.tune(4)
        for line in 0..<60 { table.stroke([(0, 8 + 13 * Double(line)), (48, 8 + 13 * Double(line))], 7) }
        for line in 0..<5 { table.stroke([(P.left, 20 + 7 * Double(line)), (P.right, 20 + 7 * Double(line))], 5) }
        tell(&run, "beside a table", try table.taken(.init()).picture, turns: false)
        let dots = P.tune(4)
        for row in 0..<22 { for column in 0..<200 { dots.stroke([(70 + 5 * Double(column), 740 + 5 * Double(row)), (72 + 5 * Double(column), 740 + 5 * Double(row))], 2) } }
        tell(&run, "over a field of dots", try dots.taken(.init()).picture, turns: false)
    }
    private static func turns(_ run: inout WholeRun) throws {
        let page = try P.tune(2).taken(.init(size: 0.75)).picture
        for turns in 0..<4 { let own = try #require(ScanTurn.turned(page, turns)); tell(&run, "\(turns) quarter turns", own) }
        let small = try #require(ScanTurn.turned(page, 1, most: 500))
        run.say("made smaller: \(small.width) by \(small.height)"); tell(&run, "very blurred", try P.tune(2).taken(.init(blur: 12)).picture)
        // One staff with a clef among some without.
        let bare = [(0, 1), (1, 0), (1, 1)].map { CGRect(x: 62, y: P.top($0, $1) - 20, width: 46, height: 90) }, few = try P.tune(4).taken(.init(size: 0.75, blank: bare)).picture
        for turns in [0, 2] { tell(&run, "one clef, \(turns) quarter turns", try #require(ScanTurn.turned(few, turns))) }
        tell(&run, "white", try P.tune(2).taken(.init(cut: CGRect(x: 0, y: 0, width: 1100, height: 110))).picture)
    }

    // MARK: Corrections

    private static func octaveLines(_ run: inout WholeRun) throws {
        // Printed and not read: over the right hand, under the left one, two octaves, dots, one that leans, one that a slur cuts, short ones.
        let page = P.tune(6)
        page.octaveLine("8", P.x(0, 0), P.over(0, 3), 11, corner: 1); page.octaveLine("8", P.x(0, 0), P.under(0, 3), 18, corner: -1)
        page.octaveLine("15", P.x(1, 0), P.over(0, 3), 20, corner: 1)
        page.octaveLine("8", P.x(2, 0), P.over(2, 3), 24, dash: 3, step: 8)
        page.octaveLine("8", P.x(3, 0), P.over(2, 3), 20, corner: 1, lean: 0.03)
        page.octaveLine("8", P.x(4, 0), P.over(4, 3), 20, corner: 1, without: 8...10); page.slur((P.x(4, 400), P.over(4, 1)), (P.x(4, 700), P.over(4, 1)), high: 3)
        page.octaveLine("8", P.x(4, 960), P.under(4, 3), 2, corner: -1)
        page.octaveLine("8va", P.x(5, 0), P.over(4, 3), 10, size: 26); page.octaveLine("8", P.x(5, 1300), P.over(4, 3), 3, corner: 1)
        // A note that stands high over such a line, and one deep under it, are none of its own.
        for (bar, beat, height) in [(1, 2, 22), (4, 1, -19)] { let own = page.note(bar, 0, 480 * beat, [height]); page.change { $0.bars[bar].voices[0].events[beat] = own } }
        try take(&run, "printed, not read", page)
        // Read where one is printed, where none is, over a line's end, in the wrong octave, and over where it goes under; fine as a hair, but long.
        let other = P.tune(4)
        other.octaveLine("8", P.x(0, 0), P.over(0, 3), 20, corner: 1); other.octaveLine("8", P.x(2, 960), P.over(2, 3), 11, corner: 1); other.octaveLine("8", P.x(2, 960), P.under(2, 3), 30, corner: -1); other.octaveLine("", P.x(3, 0), P.over(2, 3), 24, width: 0.8)
        func line(_ staff: Int, _ type: String, _ from: (Int, Int), _ to: (Int, Int)) -> P.Reader.Line { .init(staff: staff, type: type, from: [from.0, from.1], to: [to.0, to.1]) }
        let lines = [line(0, "down", (0, 0), (0, 1440)), line(0, "down", (1, 480), (2, 480)), line(1, "up", (1, 0), (1, 960)), line(0, "up", (2, 960), (3, 0)), line(1, "down", (2, 960), (3, 0))]
        other.sound(lines)
        try take(&run, "printed and read", other, .init(lines: lines))
        // So high that no key is left; a long row without its figure.
        let high = P.tune(2)
        high.change { sheet in for event in 0...1 { sheet.bars[0].voices[0].events[event].pitches[0].step += 10; sheet.bars[0].voices[0].events[event].spot!.y -= 60 } }
        high.octaveLine("15", P.x(0, 0), P.over(0, 6.5), 14, corner: 1); high.octaveLine("", P.x(1, 0), P.over(0, 3), 26)
        try take(&run, "off the keyboard", high)
        let worn = P.tune(2)
        worn.octaveLine("8", P.x(0, 0), P.over(0, 3), 20, corner: 1)
        try take(&run, "in worn print", worn, .init(), .init(isWorn: true))
    }

    private static func noOctaveLines(_ run: inout WholeRun) throws {
        let page = P.tune(8)
        // Dashes of a crescendo behind a word, without a figure and few of them; a worn slur; fine as a hair; beside other figures; far apart.
        page.text("cresc.", P.x(0, 0), P.top(0, 0) + 8 * u, font: italic, size: 22); page.octaveLine("", P.x(0, 480) + 10, P.top(0, 0) + 7.6 * u, 8, step: 18)
        page.octaveLine("", P.x(1, 0), P.over(0, 3), 9)
        for dash in 0..<12 { let x = P.x(3, 0) + 16 * Double(dash), high = 26 * sin(Double(dash) / 11 * .pi); page.stroke([(x, P.over(2, 1.5) - high), (x + 8, P.over(2, 1.5) - high)], 2) }
        page.octaveLine("8", P.x(5, 0), P.over(4, 3), 10, width: 0.8); page.octaveLine("", P.x(5, 0), P.under(4, 3), 16, width: 0.8)
        page.octaveLine("3", P.x(6, 0), P.over(6, 3), 7); page.octaveLine("6", P.x(7, 0), P.over(6, 3), 7); page.octaveLine("8", P.x(6, 0), P.under(6, 3), 6, step: 24); page.octaveLine("5", P.x(7, 0), P.under(6, 3), 7)
        // A line of a staff that is broken into dashes, between two that are whole.
        try take(&run, "rows of other kinds", page, .init(), .init(blank: (0..<28).map { CGRect(x: 200 + 14 * Double($0), y: P.top(2, 1) + u - 2, width: 4, height: 4) }))
    }

    private static func clefs(_ run: inout WholeRun) throws {
        // The reader went on in the old clef: to the end of the line, for a few notes, from the next bar on.
        func page(_ bars: Int, sharps: Int) -> P {
            let page = P.tune(bars)
            page.clef(0, 0, 2, "F", isRead: false); page.clef(1, 0, 2, "G", isRead: true)
            page.clef(2, 1, 1, "G", isRead: false); page.clef(3, 1, 2, "F", isRead: true)
            page.change { sheet in
                sheet.bars[0].sharps = sharps
                sheet.bars[0].voices[0].events[3].pitches[0].alter = 1
                sheet.bars[2].voices[1].events[2].pitches[0].alter = -1
            }
            return page
        }
        let first = page(8, sharps: 3)
        first.clef(4, 0, 1, "F", isRead: true); first.clef(5, 0, 1, "G", isRead: true)
        first.clef(7, 1, 2, "G", isRead: false)
        try take(&run, "in three sharps", first, .init(signs: [[0, 0, 3], [2, 1, 2]]))
        try take(&run, "in four flats, as two parts", page(4, sharps: -4), .init(parts: 2))
        // It saw the clef, but wrote it a bar late, and another one where the page has none.
        let late = P.tune(4)
        late.clef(0, 0, 2, "F", isRead: false)
        late.change { sheet in
            for bar in 1..<4 { for event in 0..<4 { sheet.bars[bar].voices[0].events[event].pitches[0].step -= 12 } }
            sheet.bars[1].clefs = [.init(staff: 0, sign: "F", line: 4)]
        }
        try take(&run, "a bar late", late)
    }
    /// The second of two clefs is worn from below, more each time: while something of it is there the reader, who saw both, is right.
    private static func wornClefs(_ run: inout WholeRun) throws {
        for left in [3.7, 2.6, 1.4, -1] {
            let page = P.tune(2)
            page.clef(0, 0, 2, "F", isRead: true); page.clef(1, 0, 0, "G", isRead: true)
            try take(&run, "\(left) spaces of the staff are left of it", page, .init(), .init(blank: [CGRect(x: P.x(1, 0) - 40, y: P.top(0, 0) + left * u, width: 31, height: (5.6 - left) * u)]))
        }
    }

    private static func doubles(_ run: inout WholeRun) throws {
        for (name, sharps) in [("in four sharps", 4), ("in five flats", -5), ("in no key", 0)] {
            let page = P.tune(8)
            func before(_ bar: Int, _ beat: Int, _ codes: [UInt16], staff: Int = 0, far: Double = 1.9) { let height = page.sheet.bars[bar].voices[staff].events[beat].pitches[0].step - (staff == 0 ? Sheet.Clef.treble : .bass).low; for (place, code) in codes.reversed().enumerated() { page.sign(code, P.x(bar, 480 * beat) - (far + 0.95 * Double(place)) * u, P.y(bar, staff, height)) } }
            // A double sharp, two flats, a natural sign, a sharp, a flat; each was read as a natural sign.
            before(0, 0, [0xE263]); before(0, 2, [0xE260, 0xE260]); before(1, 0, [0xE261]); before(1, 2, [0xE262]); before(2, 1, [0xE260]); before(3, 0, [0xE263], staff: 1); before(3, 2, [0xE260, 0xE260], staff: 1)
            // Read as a flat: there is one, there is a figure, there is nothing.
            before(4, 0, [0xE260]); page.text("2", P.x(4, 960) - 1.7 * u, P.y(4, 0, 7) + 7); before(5, 3, [0xE263], far: 3.8)
            // The key comes again in the bar: with a sign of its own, without one, at the same time in another voice, in a chord.
            before(6, 1, [0xE263]); before(7, 0, [0xE263]); before(5, 1, [0xE263], staff: 1)
            page.voice(6, 0, [(480, [5], .init(type: 2))]); let chord = page.note(7, 0, 960, [4, 8]); page.sign(0xE263, P.x(7, 960) - 1.9 * u, P.y(7, 0, 4))
            page.change { sheet in
                sheet.bars[0].sharps = sharps
                for (bar, event) in [(4, 0), (4, 2), (4, 3), (5, 0)] { sheet.bars[bar].voices[0].events[event].pitches[0].alter = -1 }
                sheet.bars[6].voices[0].events[3].pitches[0].step = sheet.bars[6].voices[0].events[1].pitches[0].step
                sheet.bars[6].voices[2].events.insert(.init(), at: 0)
                sheet.bars[7].voices[0].events[0].spot!.y += 60; sheet.bars[7].voices[0].events[2] = chord
            }
            let seen: Set<[Int]> = [[0, 0, 0], [0, 0, 2], [1, 0, 0], [1, 0, 2], [2, 0, 1], [3, 1, 2], [4, 0, 0], [4, 0, 2], [4, 0, 3], [6, 0, 3]]
            try take(&run, name, page, .init(signs: seen, apart: sharps == 0 ? [[2, 0], [5, 1]] : []))
            if sharps == 0 { run.say("its doubts alone: " + ScanRepair.doubts(page.sheet, file: Data(P.file(page.sheet, .init(signs: seen), 1).utf8), picture: page.picture()).map(\.words).joined(separator: " ")) }
        }
    }

    private static func turnsOfNotes(_ run: inout WholeRun) throws {
        func page(_ bars: Int) -> P {
            let page = P.tune(bars)
            func turn(_ bar: Int, _ tick: Int, staff: Int = 0, over: Double = 1.4, code: UInt16 = 0xE567) { if bar < bars { page.sign(code, P.x(bar, tick) - 1.1 * u, staff == 0 ? P.over(bar, over) : P.top(bar / 2, 1) - over * u) } }
            func seen(_ bar: Int, _ event: Int, staff: Int = 0, _ mark: String = "inverted-turn") { if bar < bars { page.change { $0.bars[bar].voices[staff].events[event].marks.insert(mark) } } }
            turn(0, 0); seen(0, 0)                       // both
            turn(0, 1200)                                // only on the page, after its note
            seen(1, 1)                                   // only read
            turn(1, 1440); seen(1, 2)                    // read at the note before
            turn(2, 480, staff: 1, over: 2.7); turn(2, 960); seen(2, 2, "turn")
            turn(3, 0, code: 0xE568)
            turn(4, 480, over: 7.5); turn(5, 0); turn(5, 0, over: 3.5); seen(5, 0)
            if bars > 6 { page.voice(6, 0, [(0, [0], .init(type: 2)), (960, [1], .init(type: 2))]); page.text("2", P.x(7, 0), P.under(6, 2.6)) }
            turn(6, 960); seen(6, 2)
            seen(7, 0, staff: 1)                         // a finger number stands there
            return page
        }
        try take(&run, "turns", page(8))
        // The upper staff is cut off: the staves are no pairs.
        try take(&run, "an odd number of staves", page(4), .init(), .init(blank: [CGRect(x: 0, y: 0, width: 1100, height: 240)]))
        // So small that they only look a little like one.
        try take(&run, "small", page(8), .init(), .init(size: 0.6))
    }

    /// What the user does with the corrections: one of them back and again, all off and on, bars that come and go, a second page.
    private static func fixes(_ run: inout WholeRun) throws {
        var own = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4 D5:4 | C5:2 E5:2 | D5:4 E5:4 F5:4 G5:4 | C5+E5:1"), (1, "C3:2 G3:2 | F3:2 D3:2 | C3:2 G3:2 | F3:2 D3:2 | C3:1")])
        own.spot()
        func note(_ bar: Int, _ event: Int, voice: Int = 0, rank: Int = 0, steps: Int = 0, was: Int = 0, now: Int = 0) -> ScanRepair.Change.Note { .init(bar: bar, voice: voice, spot: own.bars[bar].voices[voice].events[event].spot!, rank: rank, steps: steps, was: was, now: now) }
        var turn = ScanRepair.Change(id: 4, kind: .turn, bars: 3...3, staff: 0, text: "Turn in @.", notes: [note(3, 1)])
        turn.mark = ("inverted-turn", "turn")
        own.bars[3].voices[0].events[1].marks = ["inverted-turn"]
        var known = ScanRepair.Change(id: 5, kind: .known, bars: 2...2, staff: 1, text: "Another rhythm in @.", notes: []), was = own.bars[2]
        // As it stands when this correction comes: after that of the clef.
        for event in was.voices[1].events.indices { was.voices[1].events[event].pitches[0].step += 12 }
        var bar = was
        bar.voices[0].events = events("C5:4 D5:4 E5:2"); bar.signs = [.init(name: "p", staff: 0, tick: 0)]
        known.swap = .init(was: [was], now: [bar])
        let changes = [
            ScanRepair.Change(id: 0, kind: .octaveLine, bars: 0...1, staff: 0, text: "8va in @.", notes: [note(0, 2, steps: 7), note(0, 3, steps: 7), note(1, 0, steps: 7), note(1, 1, steps: 7)]),
            ScanRepair.Change(id: 1, kind: .octaveLine, bars: 3...3, staff: 1, text: "No 8vb in @.", notes: [note(3, 0, voice: 1, steps: 7), note(3, 1, voice: 1, steps: 7)]),
            ScanRepair.Change(id: 2, kind: .clef, bars: 1...2, staff: 1, text: "Treble clef from @first.", notes: [note(1, 1, voice: 1, steps: 12), note(2, 0, voice: 1, steps: 12), note(2, 1, voice: 1, steps: 12)], clef: .init(staff: 1, tick: 960, sign: "G", line: 2)),
            ScanRepair.Change(id: 3, kind: .doubleSign, bars: 4...4, staff: 0, text: "Double sharp before E in @.", notes: [note(4, 0, rank: 1, now: 2), note(4, 0, rank: 5, now: 2)]), turn, known]
        let doubts = [ScanRepair.Change(id: 6, kind: .sign, bars: 0...0, staff: 0, text: "No flat to be seen before C in @. It may be a finger number.", notes: [note(0, 0, was: 0, now: 1)]), ScanRepair.Change(id: 7, kind: .bar, bars: 4...4, staff: 1, text: "Two readings of @.", notes: [])]
        own.bars[1].octaves = [.init(staff: 0, from: 960, to: nil, up: 1)]; own.bars[3].octaves = [.init(staff: 1, from: 0, to: nil, up: -1)]
        func tell(_ name: String, _ fixes: ScanFixes, _ now: Sheet) {
            run.say("\(name):"); now.told.forEach { run.say("  " + $0) }
            for item in fixes.items { run.say("  \(item.isDoubt ? "doubt" : "change") \(item.id), \(item.isMade ? "made" : "not made"): \(item.words(in: now)) \(told(item.change))") }
        }
        let read = own
        var fixes = ScanFixes(changes, doubts, in: &own)
        tell("made", fixes, own)
        for index in [0, 2, 3, 6] { fixes.toggle(index, in: &own) }
        tell("the first, third and fourth taken back, the doubt made", fixes, own)
        fixes.set(true, in: &own); tell("all on", fixes, own)
        fixes.toggle(6, in: &own); fixes.set(false, in: &own); tell("all off", fixes, own)
        #expect(own.bars.map(\.notes) == read.bars.map(\.notes))
        fixes.set(true, in: &own); fixes.leave(7)
        let before = own
        own.deleteBar(1); fixes.follow(from: before, to: own); tell("without the second bar", fixes, own)
        let shorter = own
        fixes.follow(from: shorter, to: own); own.bars.insert(.init(), at: 1); fixes.follow(from: shorter, to: own); tell("with an empty bar", fixes, own)
        // The next page stands further down.
        var next = read, second = ScanFixes(Array(changes.prefix(1)), [], in: &next)
        for bar in next.bars.indices { for voice in next.bars[bar].voices.indices { for event in next.bars[bar].voices[voice].events.indices { next.bars[bar].voices[voice].events[event].spot!.y += 9000 } } }
        let count = own.bars.count
        second.add(doubts: doubts); fixes.add(second, bars: count, down: 9000); tell("with the next page, before its bars are there", fixes, own)
        own.bars += next.bars; tell("with the next page", fixes, own)
        fixes.add([changes[3].placed(after: count, down: 9000, id: 9)], to: &own); tell("with one more", fixes, own)
        fixes.toggle(fixes.items.firstIndex { $0.change.bars.lowerBound == count }!, in: &own); tell("the one of the next page taken back", fixes, own)
        // A line over three bars, in the middle one a rest alone. One of its notes is deleted while it stands; then, while it is taken back, the only one of the last bar.
        var wide = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | r:1 | G5:4 F5:4 E5:2"), (1, "C3:1 | C3:1 | C3:1")])
        wide.spot()
        let high = [(0, 2), (0, 3), (2, 0)].map { bar, event in ScanRepair.Change.Note(bar: bar, voice: 0, spot: wide.bars[bar].voices[0].events[event].spot!, rank: 0, steps: 7, was: 0, now: 0) }
        var over = ScanFixes([.init(id: 0, kind: .octaveLine, bars: 0...2, staff: 0, text: "8va in @.", notes: high)], [], in: &wide)
        tell("over a bar without a note", over, wide)
        wide.delete(.init(bar: 0, voice: 0, event: 2, pitch: nil)); over.toggle(0, in: &wide); tell("one of its notes deleted, then taken back", over, wide)
        wide.delete(.init(bar: 2, voice: 0, event: 0, pitch: nil)); over.toggle(0, in: &wide); tell("the only one of the last bar deleted, then made again", over, wide)
        var none = ScanFixes()
        none.follow(from: read, to: own); run.say("none: \(none.items.count)")
        var chord = sheet([(0, "E5+C5+G5:2 C5:2")]); chord.sortChords(); run.say("chords " + chord.told.joined(separator: " "))
        var bare = read.notesAlone; bare.bars[0].signs = []; bare.bars[0].sortSigns(); run.say("the notes alone " + bare.told.joined(separator: " / "))
    }

    // MARK: Lengths

    /// A bar as it is printed, and how it was read: the places of the notes are those of the printed one. A star stands at what the reader left out, a plus at what it put in, which has a place of its own; "s:240" is a silence.
    private static func misread(_ printed: [(Int, String)], _ read: [(Int, String)], time: (Int, Int) = (4, 4), around: String? = nil, _ change: (inout Sheet) -> Void = { _ in }) -> Sheet {
        func all(_ voices: [(Int, String)]) -> [(Int, String)] { voices.map { staff, text in let bar = text.replacing(#/[+*](?= |$)/#, with: "").replacing(#/s:[0-9]+/#, with: "r:4"); return around.map { (staff, "\($0) | \(bar) | \($0)") } ?? (staff, bar) } }
        var right = sheet(all(printed), time: time), out = sheet(all(read), time: time)
        right.spot()
        for (number, voice) in printed.enumerated() {
            let bar = around == nil ? 0 : 1
            var kept = zip(right.bars[bar].voices[number].events, voice.1.split(separator: " ")).filter { !$0.1.hasSuffix("*") }.map(\.0.spot)[...], last: CGPoint?
            for (event, text) in zip(out.bars[bar].voices[number].events.indices, read[number].1.split(separator: " ")) {
                if text.hasPrefix("s:") { out.bars[bar].voices[number].events[event] = .init(gap: Int(text.dropFirst(2))!) } else if text.hasSuffix("+") { out.bars[bar].voices[number].events[event].spot = last.map { CGPoint(x: $0.x + 50, y: $0.y) } } else { last = kept.popFirst() ?? nil; out.bars[bar].voices[number].events[event].spot = last }
            }
        }
        change(&out)
        out.repairRhythm()
        return out
    }
    private static func tell(_ run: inout WholeRun, _ name: String, _ own: Sheet, bar: Int? = nil) {
        if let bar { run.say("\(name): \(own.told[bar])") } else { run.say("\(name):"); own.told.forEach { run.say("  " + $0) } }
    }
    /// Each rhythm with each kind of misreading, alone over the beats of the left hand.
    private static func lengths(_ run: inout WholeRun) {
        let beats = "C3:4 E3:4 G3:4 E3:4"
        let rhythms = ["C5:4 D5:4 E5:4 F5:4", "C5:2 D5:4 E5:4", "C5:4. D5:8 E5:4. F5:8", "C5:8t D5:8t E5:8t F5:4 G5:2", "C5:8 D5:8 E5:8 F5:8 G5:16 F5:16 E5:16 D5:16 C5:4", "C5:8. D5:16 E5:8. F5:16 G5:2", "C5:8 D5:16 E5:16 F5:16 G5:16 A5:8 G5:2", "C5:4t D5:8t E5:8t D5:4t C5:2", "C5:4 D5:2 E5:4", "C5:8 D5:4 E5:8 F5:4 G5:4",
                       "C5:1", "C5:2. D5:4", "r:4 C5:4 D5:4 E5:4", "C5:8 r:8 D5:8 r:8 E5:8t r:8t F5:8t G5:4", "C5:8 D5:4. E5:2", "C5:4 D5:4t E5:4t F5:4t G5:4", "r:8t C5:8t D5:8t E5:8t F5:8t r:8t G5:2", "C5:16 D5:16 E5:16 F5:16 G5:8 A5:8 C5+E5:4 r:4", "B4:4 C5:8g D5:4 E5:2"]
        let ways: [(name: String, change: (Int, Sheet.Length) -> Sheet.Length)] = [
            ("without dots", { .init(type: $1.type, actual: $1.actual, normal: $1.normal) }), ("without triplets", { .init(type: $1.type, dots: $1.dots) }), ("the first twice as long", { $0 == 0 ? .init(type: max(1, $1.type / 2), dots: $1.dots) : $1 }), ("the first half as long", { $0 == 0 ? .init(type: $1.type * 2, dots: $1.dots) : $1 }),
            ("the second with a dot", { $0 == 1 ? .init(type: $1.type, dots: 1) : $1 }), ("the third as a triplet", { $0 == 2 ? .init(type: $1.type, actual: 3, normal: 2) : $1 }), ("all as eighths", { _, _ in .init(type: 8) }), ("the last a thirty-second", { $0 > 2 ? .init(type: 32) : $1 })]
        for rhythm in rhythms { for way in ways {
            let own = misread([(0, rhythm), (1, beats)], [(0, rhythm), (1, beats)], around: "C4:4 D4:4 E4:4 F4:4") { sheet in
                for event in sheet.bars[1].voices[0].events.indices where !sheet.bars[1].voices[0].events[event].isGrace { sheet.bars[1].voices[0].events[event].length = way.change(event, sheet.bars[1].voices[0].events[event].length) }
            }
            tell(&run, "\(rhythm), \(way.name)", own, bar: 1)
        } }
    }
    private static func voices(_ run: inout WholeRun) {
        let beats = "C3:4 E3:4 G3:4 E3:4", eighths = "C3:8 D3:8 E3:8 F3:8 G3:8 F3:8 E3:8 D3:8"
        // What is printed, what was read, and the left hand.
        let bars: [(String, [(Int, String)], [(Int, String)])] = [
            ("a silent beat before the second voice", [(0, "C5:4 D5:4 E5:4 F5:4"), (0, "r:4* E4:4 G4:2"), (1, beats)], [(0, "C5:4 D5:4 E5:4 F5:4"), (0, "E4:4 G4:2."), (1, beats)]),
            ("the second voice ends early", [(0, "C5:4 D5:4 E5:4 F5:4"), (0, "E4:2 r:2*"), (1, beats)], [(0, "C5:4 D5:4 E5:4 F5:4"), (0, "E4:2"), (1, beats)]),
            ("a rest of another voice within", [(0, "C5:4 D5:4 E5:2"), (1, beats)], [(0, "C5:4 r:4+ D5:4 E5:2"), (1, beats)]),
            ("an eighth and a rest, read as a quarter and a rest", [(0, "C5:4 D5:4 E5:8 r:8 F5:4"), (1, beats)], [(0, "C5:4 D5:4 E5:4 r:8 F5:4"), (1, beats)]),
            ("rests at the end, two voices", [(0, "C5:4 D5:4 E5:2"), (0, "G4:1"), (1, beats)], [(0, "C5:4 D5:4 E5:2 r:4+ r:8+"), (0, "G4:1"), (1, beats)]),
            ("a silence in the middle", [(0, "C5:4 r:4* E5:4 F5:4"), (0, "G4:1"), (1, beats)], [(0, "C5:4 E5:4 F5:4"), (0, "G4:1"), (1, beats)]),
            ("half a beat of silence", [(0, "r:8* D5:8 E5:4 F5:2"), (0, "G4:1"), (1, eighths)], [(0, "D5:8 E5:4 F5:2"), (0, "G4:1"), (1, eighths)]),
            ("triplets with a silence", [(0, "r:8t* D5:8t E5:8t F5:8t G5:8t r:8t* A5:2"), (0, "G4:1"), (1, eighths)], [(0, "D5:8 E5:8 F5:8 G5:8 A5:2"), (0, "G4:1"), (1, eighths)]),
            ("nothing but rests", [(0, "r:4 r:4 r:2"), (1, beats)], [(0, "r:4 r:4"), (1, beats)]), ("nothing at all", [(0, "r:1"), (1, beats)], [(0, "r:0"), (1, "r:0")]),
            ("too long by a note", [(0, "C5:4 D5:4 E5:4 F5:4 G5:4"), (1, beats)], [(0, "C5:4 D5:4 E5:4 F5:4 G5:4"), (1, beats)]), ("much too long", [(0, "C5:1 D5:1"), (1, beats)], [(0, "C5:1 D5:1"), (1, beats)]),
            ("both hands too short", [(0, "C5:4 D5:4 E5:4 F5:4"), (1, beats)], [(0, "C5:4 D5:8 E5:4 F5:4"), (1, "C3:8 E3:4 G3:4 E3:4")]), ("small notes before notes", [(0, "G5:16g C5:4 A5:16g B5:16g D5:4 E5:2"), (1, beats)], [(0, "G5:16g C5:8 A5:16g B5:16g D5:4 E5:2"), (1, beats)]), ("a small note alone", [(0, "G5:16g"), (1, beats)], [(0, "G5:16g"), (1, beats)]),
            ("a rest for the whole bar between notes", [(0, "C5:2 D5:2"), (1, beats)], [(0, "C5:2 r:0+ D5:2"), (1, beats)]), ("the rest of the left hand is too short", [(0, "C5:2 D5:2"), (1, "r:1")], [(0, "C5:2 D5:1"), (1, "r:2")]),
            ("so many small ones", [(0, "C5:16 D5:16 E5:16 F5:16 C5:16 D5:16 E5:16 F5:16 C5:16 D5:16 E5:16 F5:16 C5:16 D5:16 E5:16 F5:16"), (1, beats)], [(0, "C5:32 D5:32 E5:32 F5:32 C5:16 D5:16 E5:16 F5:16 C5:8 D5:8 E5:8 F5:8 C5:16 D5:16 E5:16 F5:16"), (1, beats)])]
        for (name, printed, read) in bars { tell(&run, name, misread(printed, read, around: "C4:4 D4:4 E4:4 F4:4"), bar: 1); tell(&run, name + ", alone", misread(printed, read), bar: 0) }
        // The right hand stands a little to the left of the other one; no place is known; places that go back; a silence that the reader had put in, with both voices too short.
        let printed = [(0, "C5:4 D5:4 E5:4 F5:4"), (1, beats)], read = [(0, "C5:4 D5:8 E5:4 F5:4"), (1, beats)]
        func moved(_ x: CGFloat) -> (inout Sheet) -> Void { { sheet in for event in 0..<4 { sheet.bars[0].voices[0].events[event].spot!.x += x } } }
        for x in [-40.0, -15, 30, 90] { tell(&run, "moved by \(Int(x))", misread(printed, read, moved(x)), bar: 0) }
        tell(&run, "no places", misread(printed, read) { sheet in for voice in 0...1 { for event in sheet.bars[0].voices[voice].events.indices { sheet.bars[0].voices[voice].events[event].spot = nil } } }, bar: 0)
        tell(&run, "places that go back", misread(printed, read) { sheet in sheet.bars[0].voices[1].events[2].spot!.x = 10 }, bar: 0)
        tell(&run, "one place alone", misread([(0, "C5:4 D5:4 E5:4 F5:4"), (1, "C3:1")], [(0, "C5:4 D5:8 E5:4 F5:4"), (1, "C3:1")]), bar: 0)
        tell(&run, "with a silence of half a beat", misread([(0, "C5:8 r:8* D5:4 E5:2"), (0, "G4:1"), (1, beats)], [(0, "C5:8 s:240 D5:4 E5:4"), (0, "G4:2."), (1, beats)]), bar: 0)
        // Sharps and flats, and lengths that are seldom; a voice in which nothing is left.
        let signed = [(0, "C#5:4 Db5:4 E5:4 F#5+A5:4"), (1, beats)]
        tell(&run, "lengths that are seldom", misread(signed, signed) { sheet in for (event, length) in [Sheet.Length(type: 4, dots: 2), .init(type: 8, actual: 5, normal: 4), .init(type: 128)].enumerated() { sheet.bars[0].voices[0].events[event].length = length } }, bar: 0)
        tell(&run, "beside a voice without notes", misread([printed[0], (0, "G4:1"), printed[1]], [read[0], (0, "G4:1"), read[1]]) { $0.bars[0].voices[1].events = [] }, bar: 0)
        // In other metres, alone and between bars.
        for (name, time, printed, read, left, around) in [("six eighths, a quarter for an eighth", (6, 8), "C5:4 D5:8 E5:4 F5:8", "C5:4 D5:4 E5:4 F5:8", "C3:4. G3:4.", "C4:4 D4:8 E4:4 F4:8"), ("six eighths, a dot missed", (6, 8), "C5:4. D5:8. E5:16 F5:8", "C5:4. D5:8 E5:16 F5:8", "C3:4. G3:4.", "C4:4 D4:8 E4:4 F4:8"),
            ("six eighths, two dots missed", (6, 8), "C5:4. D5:4.", "C5:4 D5:4", "C3:8 E3:8 G3:8 C3:8 E3:8 G3:8", "C4:4 D4:8 E4:4 F4:8"), ("nine eighths", (9, 8), "C5:4. D5:4 E5:8 F5:4.", "C5:4. D5:8 E5:8 F5:4.", "C3:4. E3:4. G3:4.", "C4:2. D4:4."),
            ("three quarters, a dot missed", (3, 4), "C5:4 D5:4. E5:8", "C5:4 D5:4 E5:8", "C3:2.", "C4:4 D4:4 E4:4"), ("three quarters, off the beat", (3, 4), "C5:8 D5:4 E5:4 F5:8", "C5:8 D5:4 E5:4 F5:4", "C3:4 E3:4 G3:4", "C4:4 D4:4 E4:4")] as [(String, (Int, Int), String, String, String, String)] {
            tell(&run, name + ", alone", misread([(0, printed), (1, left)], [(0, read), (1, left)], time: time), bar: 0); tell(&run, name, misread([(0, printed), (1, left)], [(0, read), (1, left)], time: time, around: around), bar: 1)
        }
        // Triplets elsewhere in the staff make a triplet likelier.
        for around in ["C4:8t D4:8t E4:8t F4:4 G4:2", "C4:4 D4:4 E4:2"] { tell(&run, "beside \(around)", misread([(0, "C5:8t D5:8t E5:8t F5:4 G5:2"), (1, "C3:2 G3:2")], [(0, "C5:8 D5:8 E5:8 F5:4 G5:2"), (1, "C3:2 G3:2")], around: around), bar: 1) }
    }

    private static func metres(_ run: inout WholeRun) {
        func bars(_ right: String, _ left: String, _ time: (Int, Int), _ name: String, _ change: (inout Sheet) -> Void = { _ in }) {
            var own = sheet([(0, right), (1, left)], time: time)
            own.spot(); change(&own); own.repairRhythm()
            tell(&run, name, own)
        }
        func bars(_ right: String, _ left: String, _ name: String, _ change: (inout Sheet) -> Void = { _ in }) { bars(right, left, (4, 4), name, change) }
        let full = "C5:4 D5:4 E5:4 F5:4", held = "C3:1", three = "C5:4 D5:4 E5:4", low = "C3:2."
        bars([three, three, three, full].joined(separator: " | "), [low, low, low, held].joined(separator: " | "), "most bars have three quarters")
        bars([three, full, three, full].joined(separator: " | "), [low, held, low, held].joined(separator: " | "), "as many have three as four")
        bars("C5:4. D5:4. | E5:4. F5:4. | C5:4. D5:4.", "C3:2. | D3:2. | E3:2.", (6, 8), "six eighths")
        bars("C5:4. D5:4. E5:4. | E5:4. F5:4. D5:4. | C5:4. D5:4. E5:4.", "C3:2. D3:4. | D3:2. C3:4. | E3:2. C3:4.", (6, 8), "nine eighths read as six")
        bars("C5:4 D5:8 | E5:4 F5:8 | C5:4 D5:8", "C3:4. | D3:4. | E3:4.", (5, 8), "three eighths read as five")
        bars("C5:4 D5:8 | E5:4 F5:8 | C5:4 D5:8", "C3:4. | D3:4. | E3:4.", "three eighths read as four quarters")
        bars([three, three, three].joined(separator: " | "), [low, low, low].joined(separator: " | "), (2, 2), "three quarters read as two halves")
        bars("C5:4. D5:4. | E5:4. F5:4. | C5:4. D5:4.", "C3:2. | D3:2. | E3:2.", (9, 8), "six eighths read as nine")
        bars("C5:4. D5:4. | C5:4. D5:4. E5:4. | E5:4. F5:4.", "C3:2. | D3:2. C3:4. | E3:2.", (6, 8), "one bar of nine eighths among six")
        bars([full, full, full].joined(separator: " | "), [held, held, held].joined(separator: " | "), (3, 4), "four quarters read as three")
        bars(three, low, "one bar alone, of three quarters")
        bars([three, three, "C5:2", "D5:2"].joined(separator: " | "), [low, low, "C3:2", "D3:2"].joined(separator: " | "), "as many have two as three")
        bars("C5:8. | D5:8. | E5:8.", "C3:8. | D3:8. | E3:8.", "three sixteenths")
        bars("C5:4 D5:16 E5:8 | C5:4 D5:16 E5:8 | C5:4 D5:16 E5:8", "C3:4. C3:16 | D3:4. C3:16 | E3:4. C3:16", (7, 16), "seven sixteenths")
        bars("G4:4 | \(full) | \(three)", "r:4 | \(held) | \(low)", "an upbeat and a short end") { $0.bars[1].edge = "heavy-heavy" }
        bars("\(full) | \(three) | C5:4 | \(full) | \(three) | \(full)", "\(held) | \(low) | C3:4 | \(held) | \(low) | \(held)", "cut in two at a repeat, and three quarters once") { $0.bars[1].closes = 2; $0.bars[2].opens = true }
        bars("\(full) | C5:2 D5:2 E5:2 | \(full)", "\(held) | C3:1 D3:2 | \(held)", "one bar of six quarters")
        bars("\(full) | \(full) | C5:2 D5:2 E5:2", "\(held) | \(held) | C3:1 D3:2", "the last bar has six quarters")
        for (name, right, left) in [("six quarters", "C5:2 D5:2 E5:2", "C3:1 D3:2"), ("two quarters", "C5:2", "C3:2")] { bars([full, right, three, three].joined(separator: " | "), [held, left, low, low].joined(separator: " | "), "\(name) before another metre") { $0.bars[2].time = .init(beats: 3, unit: 4) } }
        bars("G4:8 | \(full) | \(full)", "r:8 | \(held) | \(held)", "an upbeat of an eighth")
        bars("\(full) | C5:16 | \(full)", "\(held) | C3:16 | \(held)", "a sixteenth alone in the middle")
        bars("\(full) | C5:2 D5:4t E5:4t | \(full)", "\(held) | C3:2 D3:4t E3:4t | \(held)", "a triplet that lacks a note in both hands")
        bars("\(full) | C5:2 D5:8 | \(full)", "\(held) | C3:2 D3:8 | \(held)", "one bar of five eighths")
        bars("\(full) | r:2. | \(full)", "\(held) | \(low) | \(held)", "a rest beside three quarters") { $0.bars[0].edge = "light-light" }
        bars("\(full) | r:2. | \(full)", "\(held) | r:2. | \(held)", "short rests in both hands") { $0.bars[0].edge = "light-light" }
        bars("\(three) | \(three) | \(full) | \(full)", "\(low) | \(low) | \(held) | \(held)", (3, 4), "the metre is written twice") { $0.bars[1].time = .init(beats: 3, unit: 4); $0.bars[2].time = .init(); $0.bars[3].time = .init() }
        bars("\(full) | \(full)", "r:0 | r:0", "one hand alone")
        bars("C5:2 D5:2 | C5:1", "r:1 | C3:1", (2, 2), "halves") { $0.bars[0].ticks = 1440; $0.bars[1].isRepaired = true }
        bars("", "", "no note")
    }

    private static func fits(_ run: inout WholeRun) {
        // "Make it fit", for each bar; what it says, and the bar.
        func fit(_ name: String, _ voices: [(Int, String)], time: (Int, Int) = (4, 4), _ change: (inout Sheet) -> Void = { _ in }) {
            var own = sheet(voices, time: time)
            own.spot(); change(&own)
            for bar in own.bars.indices { let excess = own.excess(bar), said = own.fit(bar); run.say("\(name), bar \(bar + 1), \(excess) too long: \(said ?? "nothing") | \(own.told[bar])") }
        }
        let beats = "C3:4 E3:4 G3:4 E3:4"
        fit("full", [(0, "C5:4 D5:4 E5:4 F5:4"), (1, beats)]); fit("two triplets of three", [(0, "C5:8t D5:8t F5:4 G5:2"), (1, beats)]); fit("triplets that are too many", [(0, "C5:8t D5:8t E5:8t F5:8t G5:4 A5:2"), (1, beats)])
        fit("short", [(0, "C5:4 D5:4 | C5:8 | C5:2. D5:16 | C5:4. D5:32"), (1, "C3:1 | C3:1 | C3:1 | C3:1")]); fit("the left hand short", [(0, "C5:1 | C5:1"), (1, "C3:4 | C3:64")]); fit("notes too many", [(0, "C5:2 D5:2 E5:4 F5:4"), (1, beats)])
        fit("both", [(0, "C5:2 D5:2 E5:2 F5:2 G5:2 A5:2"), (1, "C3:4")]); fit("two voices", [(0, "C5:4 D5:4"), (0, "E4:2 F4:4"), (1, beats)]); fit("nothing but a rest", [(0, "r:4"), (1, "r:4")]); fit("in three", [(0, "C5:4 D5:8 | C5:2 D5:2"), (1, "C3:2. | C3:2.")], time: (3, 4)) { $0.bars[0].isRepaired = true; $0.bars[0].repair = "a silence was put in" }
        fit("in three eighths", [(0, "C5:8 D5:16 | C5:4 D5:4"), (1, "C3:4. | C3:4.")], time: (3, 8))
        // Where no length can be guessed: rests come to the end or go from there, and where a note is too long nothing is done.
        fit("in three sixteenths", [(0, "C5:8 D5:16 r:8 | C5:8 | r:8. r:8 | C5:8. D5:16 | r:4 | C5:8"), (1, Array(repeating: "C3:8.", count: 6).joined(separator: " | "))], time: (3, 16)) { $0.bars[5].voices.removeLast() }
        fit("in three sixteenths, two voices", [(0, "C5:16 | C5:8."), (0, "E4:8 | E4:8 r:8"), (1, "C3:8. | C3:8.")], time: (3, 16))
    }

    // MARK: Signs in MusicXML

    private static func node(_ text: String) throws -> Node { try #require(Node.read(Data(text.utf8))) }
    private static func signs(_ run: inout WholeRun) throws {
        func direction(_ inside: String, _ place: String? = nil, sound: String = "") throws {
            let text = "<direction\(place.map { " placement=\"\($0)\"" } ?? "")>\(inside.isEmpty ? "" : "<direction-type>\(inside)</direction-type>")\(sound)</direction>", own = Sheet.Sign.read(try node(text), staff: 0, tick: 480)
            run.say("\(text)")
            for sign in own { run.say("  \(Sheet.told(sign)), stands \(sign.stands ? "above" : "below"), \(sign.isLoudness ? "loudness" : "no loudness"), speed \(sign.speed.map { "\($0)" } ?? "none") | \(sign.node().xml) | \(sign.node(id: "a").attributes.count)") }
        }
        for place in [nil, "above", "below"] { for own in ["<dynamics><p/></dynamics>", "<dynamics><sfz/><other-dynamics>m f p</other-dynamics></dynamics>", "<dynamics><other-dynamics>molto</other-dynamics><n/></dynamics>", "<words>dolce</words>", "<words font-weight=\"bold\">Trio</words>", "<words font-weight=\"bold\" font-size=\"18\">ROMANZE</words>", "<words>Allegro molto</words>", "<segno/>", "<rehearsal>A</rehearsal>"] { try direction(own, place) } }
        for type in ["crescendo", "diminuendo", "stop", "continue"] { try direction("<wedge type=\"\(type)\" number=\"2\"/>"); try direction("<wedge type=\"\(type)\"/>") }
        for type in ["start", "stop", "change", "continue"] { try direction("<pedal type=\"\(type)\"/>") }
        for own in ["<metronome><beat-unit>quarter</beat-unit><per-minute>ca. 96 or more</per-minute></metronome>", "<metronome><beat-unit>eighth</beat-unit><beat-unit-dot/><per-minute>60</per-minute></metronome>", "<metronome><beat-unit>quarter</beat-unit><beat-unit>half</beat-unit></metronome>", "<metronome><beat-unit>half</beat-unit><per-minute>1</per-minute></metronome>",
                    "<metronome><beat-unit>long</beat-unit><per-minute>50</per-minute></metronome>", "<metronome><beat-unit>quarter</beat-unit></metronome>", "<words>Presto</words><metronome><beat-unit>half</beat-unit><per-minute>80</per-minute></metronome>", "<rehearsal> </rehearsal>", "<coda/>", "<bracket/>", "<words>&lt;b&gt;poco&lt;/b&gt;  rit. \u{E1D5}</words>", "<other-direction>con Ped.</other-direction>", ""] { try direction(own) }
        for sound in ["<sound tempo=\"72.4\"/>", "<sound tempo=\"5\"/>", "<sound dacapo=\"yes\"/>", "<sound dacapo=\"no\"/>"] { for own in ["", "<words>Gently</words>", "<words font-weight=\"bold\" font-size=\"16\">Gently</words>"] { try direction(own, sound: sound) } }
        // Words in pieces of other weights and sizes, metronomes of other notes and without one, words of swing, which the bar keeps, jumps.
        func words(_ text: String, _ size: Int? = nil, isBold: Bool = false) -> String { "<words\(isBold ? " font-weight=\"bold\"" : "")\(size.map { " font-size=\"\($0)\"" } ?? "")>\(text)</words>" }
        func metronome(_ units: String..., number: String) -> String { "<metronome>\(units.map { "<beat-unit>\($0)</beat-unit>" }.joined())<per-minute>\(number)</per-minute></metronome>" }
        for own in [words("Air", 18, isBold: true) + words("varied", 10), words("for two", 10) + words("Air", 18, isBold: true), words("Air", 18), words("Air", 13, isBold: true), words("Air", 14, isBold: true), words("Air", isBold: true), words("Allegro", 18, isBold: true),
                    metronome(number: "60"), metronome("quarter", "half", number: "60"), metronome("whole", number: "30"), metronome("16th", number: "240"), metronome("16th", number: "x"), words("Swing"), words("Swing", 18, isBold: true) + metronome("quarter", number: "96"), words("Straight eighths"), words("D.C. al Fine"), words("Fine", 18, isBold: true)] { try direction(own) }
        for tempo in ["1000", "999.4", "9.5", "9.4", "x"] { try direction(words("Gently"), sound: "<sound tempo=\"\(tempo)\"/>") }
        for place in [nil, "above"] { for own in [words("Gently"), words("Gently", 18, isBold: true), words("Presto")] { try direction(own + metronome("half", number: "80"), place, sound: "<sound tempo=\"160\"/>") } }
        for (own, sound) in [("", "dalsegno=\"segno\""), ("", "tocoda=\"coda\""), ("", "fine=\"yes\""), (words("D.S."), "dalsegno=\"segno\""), (words("To Coda"), "tocoda=\"coda\""), (words("Fine"), "fine=\"yes\""), (words("Fine"), "fine=\"no\"")] { try direction(own, sound: "<sound \(sound)/>") }
        for text in ["Fine", "FINE.", "Fin", "Fine o da capo", "al Fine", "D.C. al Fine", "D. S. al Coda", "Dal Segno", "Da Capo", "To Coda", "Trio", "Trio da capo al fine poi", "Menuetto II", "Menuetto 2", "Variation 3", "Var. 1", "Coda", "1. Tempo", "II. Rondo", "No. 4 Gavotte", "3. Trio", "a tempo", "Tempo I", "più mosso", "", "!", "mfp", "ff", "rr", "ppppppppp", "sfz"] {
            let own = Sheet.Sign(name: "jump", staff: 1, tick: 0, text: text)
            run.say("\"\(text)\": " + [("fine", Sheet.Sign.isFine(text)), ("trio", Sheet.Sign.isTrio(text)), ("jump", Sheet.Sign.isJump(text)), ("tempo", Sheet.Sign.isTempo(text)), ("loudness", Sheet.Sign.isLoudness(text)), ("section", Sheet.Sign.isSection(text)), ("numbered", Sheet.Sign.isNumbered(text))].filter(\.1).map(\.0).joined(separator: " ") + " | leads to \(Sheet.Sign.named(in: text)) | \(own.node().xml)")
        }
        for (name, number, text) in [("tempo", 72, "Lento"), ("tempo", 1, "Lento"), ("movement", 1, "Aria"), ("rehearsal", 1, "B"), ("metronome", 60, "quarter.."), ("metronome", 60, nil), ("harmony", 1, "Dm7"), ("harmony", 1, nil), ("words", 1, nil), ("tempo", 1, nil), ("jump", 1, nil), ("movement", 1, nil), ("rehearsal", 1, nil), ("sff", 1, nil), ("pppppp", 1, nil)] as [(String, Int, String?)] {
            let own = Sheet.Sign(name: name, number: number, staff: 1, tick: 0, text: text); run.say("\(Sheet.told(own)): \(own.node(id: "x").xml), speed \(own.speed.map { "\($0)" } ?? "none")")
        }
        for (name, tick) in [("pedal stop", 0), ("pedal change", 0), ("pedal start", 0), ("pedal stop", 480)] { let own = Sheet.Sign(name: name, staff: 0, tick: tick).parted; run.say("\(name) at \(tick): before \(own.before.map(Sheet.told) ?? "nothing"), after \(own.after.map(Sheet.told) ?? "nothing")") }
        for (number, text) in [("1", "1."), ("1,2", "1., 2."), ("1,2", ""), ("1, 2, 3", "1.\u{2013}3."), ("2", "1.-3."), ("", ""), ("21", "21."), ("3-1", "3-1"), ("2", "2; 3+4/5")] { run.say("ending \(number) \"\(text)\": \(Sheet.ending(number, text)), \(Sheet.passes(text))") }
        // In the order of time; one that stands twice, lines that meet, clefs.
        var bar = Sheet.Bar()
        bar.signs = [.init(name: "p", staff: 1, tick: 480), .init(name: "p", staff: 0, tick: 480), .init(name: "crescendo", staff: 1, tick: 480), .init(name: "crescendo", staff: 0, tick: 480), .init(name: "stop", staff: 0, tick: 480), .init(name: "f", staff: 1, tick: 480), .init(name: "words", staff: 1, tick: 0, text: "dolce"), .init(name: "words", staff: 0, tick: 0, text: "legato"), .init(name: "p", staff: 1, tick: 0)]
        bar.octaves = [.init(staff: 1, from: 0, to: 480, up: -1), .init(staff: 0, from: 960, to: nil, up: 1), .init(staff: 0, from: 480, to: 960, up: 1), .init(staff: 0, from: 0, to: 480, up: 2), .init(staff: 1, from: 960, to: nil, up: -1)]
        bar.clefs = [.init(staff: 1, tick: 480), .init(staff: 0, tick: 480, sign: "F", line: 4), .init(staff: 1, tick: 0, sign: "C", line: 3)]
        bar.joinSigns(); bar.sortSigns(); run.say(Sheet.told(bar, 1920))
        bar.octaves = []; bar.signs = []; bar.sortSigns(); run.say("\(bar.octaves == nil) \(bar.signs == nil)")
    }

    private static func marks(_ run: inout WholeRun) throws {
        let all = Sheet.articulations.map { "<articulations><\($0)/></articulations>" } + Sheet.ornaments.map { "<ornaments><\($0)/></ornaments>" } + ["<arpeggiate/>", "<arpeggiate direction=\"down\"/>", "<non-arpeggiate/>", "<fermata/>", "<glissando type=\"start\"/>", "<glissando type=\"stop\"/>", "<slide type=\"start\"/>", "<dynamics><p/></dynamics>"]
            + ["<tremolo type=\"single\">3</tremolo>", "<tremolo type=\"start\">2</tremolo>", "<tremolo type=\"stop\">2</tremolo>", "<tremolo> </tremolo>", "<tremolo>9</tremolo>", "<wavy-line type=\"start\"/>", "<wavy-line type=\"continue\"/>", "<wavy-line type=\"stop\"/>", "<trill-mark/><accidental-mark>sharp</accidental-mark>", "<turn/><accidental-mark placement=\"below\">flat</accidental-mark>", "<accidental-mark>slash</accidental-mark>"].map { "<ornaments>\($0)</ornaments>" }
        for own in all {
            let marks = Sheet.marks(try node("<note><notations>\(own)</notations></note>")), event = Sheet.Event(pitches: [.init(step: 35, alter: 0)], marks: marks)
            run.say("\(own): \(marks.sorted())")
            for (name, nodes) in [("alone", Sheet.notations(event, tremolo: nil, glides: false)), ("before a note", Sheet.notations(event, tremolo: ("start", "2"), glides: true))] { run.say("  \(name) \(nodes.map(\.xml).joined())") }
        }
        for own in ["<grace slash=\"yes\"/>", "<grace slash=\"no\"/>", "<grace steal-time-following=\"50\"/>", "<cue/>", ""] { run.say("\(own): \(Sheet.marks(try node("<note>\(own)</note>")).sorted())") }
        for own in ["<fingering>3</fingering>", "<fingering>4</fingering><fingering> 5 </fingering>", "<fingering> </fingering>", "<fingering>1</fingering><fingering/>", "<up-bow/>"] { run.say("\(own): \(Sheet.finger(try node("<note><notations><technical>\(own)</technical></notations></note>")) ?? "nothing")") }
        func event(_ type: Int, _ marks: Set<String> = [], isGrace: Bool = false, pitches: [Sheet.Pitch] = [.init(step: 35, alter: 0)], actual: Int = 1, normal: Int = 1) -> Sheet.Event { .init(pitches: pitches, length: .init(type: type, actual: actual, normal: normal), isGrace: isGrace, marks: marks) }
        let first = event(2, ["tremolo-to-3"])
        for (name, a, b) in [("two halves", first, event(2)), ("no tremolo", event(2, ["tremolo-3"]), event(2)), ("a small one", first, event(2, isGrace: true)), ("a rest", first, event(2, pitches: [])), ("whole notes", event(1, ["tremolo-to-3"]), event(1)), ("a triplet", first, event(2, actual: 3, normal: 2)), ("five in four and five in two", event(4, ["tremolo-to-3"], actual: 5, normal: 4), event(4, actual: 5, normal: 2))] { run.say("\(name): \(Sheet.areTurned(a, b) ? "in turn" : "each alone")") }
        // What earlier versions of the app did not keep, and fingers at their usual place.
        var own = sheet([(0, "C5:4' D5:4> E5:4^ F5:4 | C5:1"), (1, "C3:1 | C3:1")])
        own.bars[0].signs = [.init(name: "p", staff: 0, tick: 0, isAbove: true), .init(name: "crescendo", staff: 0, tick: 0), .init(name: "pedal start", staff: 1, tick: 0), .init(name: "words", staff: 0, tick: 0, text: "dolce"), .init(name: "sfz", staff: 0, tick: 0)]
        own.bars[0].voices[0].events[3].marks = ["glissando", "above sharp", "turn", "tremolo-3"]; own.bars[0].voices[0].events[0].pitches[0].finger = "3"; own.bars[0].voices[0].events[0].pitches[0].isFingerBelow = true
        (own.bars[0].opens, own.bars[0].closes, own.bars[0].ending, own.bars[0].edge, own.bars[0].octaves) = (true, 2, "1", "light-light", [.init(staff: 0, to: nil, up: 1)])
        for (name, sheet) in [("as it is", own), ("the notes alone", own.notesAlone), ("fingers as usual", own.usuallyFingered)] { run.say("\(name): \(sheet.told.joined(separator: " / ")), finger below \(sheet.bars[0].voices[0].events[0].pitches[0].isFingerBelow.map { "\($0)" } ?? "as usual")") }
    }

    private static func harmonies(_ run: inout WholeRun) throws {
        for text in ["C", "Bb", "F#m7", "B\u{266D}m7/E\u{266D}", "Dbb", "C##", "C###", "Ebmaj7/G", "G7b5#9", "Am7(add11)", "C/", "C/H", "C6/9", "N.C.", "", " D ", "c", "Asus4", "F7(add13)", "E\u{266F}dim7", "Gm(maj7)", "B13/D#", "Cxyz"] {
            let parts = Sheet.parts(harmony: text), sign = Sheet.Sign(name: "harmony", staff: 1, tick: 0, text: text).node()
            run.say("\"\(text)\": \(parts.map { "\($0.root) \"\($0.kind)\" over \($0.bass.map { "\($0)" } ?? "nothing")" } ?? "no root"), written \(Sheet.tidy(harmony: text)), in other keys \([-5, -1, 2, 7].map { Sheet.moved(harmony: text, by: $0) }) | \(sign.xml) | read again \(Sheet.harmony(sign) ?? "nothing")")
        }
        for own in ["<root><root-step>C</root-step></root><kind>minor</kind>", "<root><root-step> D </root-step><root-alter>1</root-alter></root><kind text=\"m7\">minor-seventh</kind><bass><bass-step>A</bass-step><bass-alter>-1</bass-alter></bass>", "<root><root-step>G</root-step></root><kind>dominant</kind><degree><degree-value>9</degree-value><degree-alter>-1</degree-alter><degree-type>alter</degree-type></degree>",
                    "<root><root-step>G</root-step></root><kind>major</kind><degree><degree-value>9</degree-value><degree-type>add</degree-type></degree><degree><degree-value>3</degree-value><degree-type>subtract</degree-type></degree>", "<root><root-step>G</root-step></root><kind text=\"7b9\">dominant</kind><degree><degree-value>9</degree-value><degree-alter>-1</degree-alter></degree><degree><degree-value>13</degree-value></degree>",
                    "<root><root-step>G</root-step></root><kind>major</kind><degree><degree-type>add</degree-type></degree>", "<root><root-step>G</root-step></root><kind>major</kind><degree><degree-value>9</degree-value><degree-type>add</degree-type></degree>", "<root><root-step>G</root-step></root><kind>major</kind><degree><degree-value>3</degree-value><degree-type>subtract</degree-type></degree>", "<root><root-step>C</root-step></root><kind text=\"\">none</kind>", "<root><root-step>C</root-step></root><kind text=\"tacet\">none</kind>", "<root><root-step>C</root-step></root><kind>none</kind>", "<root><root-step>X</root-step></root><kind>major</kind>", "<kind>major</kind>", "<root><root-step>C</root-step></root>", "<root><root-step>C</root-step></root><kind>Tristan</kind>"] {
            run.say("\(own): \(Sheet.harmony(try node("<harmony>\(own)</harmony>")) ?? "nothing")")
        }
    }

    private static func movements(_ run: inout WholeRun) {
        func work(_ name: String, _ signs: [(bar: Int, name: String, text: String)], title: String = "Suite", first: [Int] = [], edges: [Int] = [], closes: [Int] = [], late: [Int] = []) {
            var own = sheet([(0, Array(repeating: "C5:1", count: 8).joined(separator: " | "))], title: title)
            for sign in signs { own.bars[sign.bar].signs = (own.bars[sign.bar].signs ?? []) + [.init(name: sign.name, staff: 0, tick: sign.name == "jump" ? 1440 : late.contains(sign.bar) ? 480 : 0, text: ["segno", "coda"].contains(sign.name) ? nil : sign.text)] }
            for bar in first { own.bars[bar].isFirst = true }
            for bar in edges { own.bars[bar].edge = "light-heavy" }
            for bar in closes { own.bars[bar].closes = 2 }
            run.say("\(name): " + own.movements.map { "\($0.lowerBound + 1) to \($0.upperBound) \"\(own.name(ofMovement: $0) ?? "no name")\"" }.joined(separator: ", ") + "; \(own.name(ofMovement: 1..<2) ?? "no movement")")
        }
        work("one", []); work("named", [(3, "movement", "ROMANZE"), (6, "movement", "II. Rondo.")]); work("numbered anew", [], first: [4]); work("variations numbered anew", [], title: "Theme and Variations", first: [4]); work("a trio", [(3, "movement", "Trio"), (6, "movement", "Coda")])
        work("a number after a double bar", [(4, "words", "2. Gavotte")], edges: [3]); work("a number in the middle", [(4, "words", "2. Gavotte")]); work("a number after a repeat", [(4, "tempo", "3. Allegro assai")], closes: [3]); work("a tempo names it", [(4, "tempo", "Presto")], first: [4]); work("words of no weight", [(4, "words", "dolce"), (4, "p", "")], first: [4])
        // Its heading stands after the beginning of the bar.
        work("a name within a bar", [(3, "movement", "Aria"), (6, "movement", "Rondo")], late: [3]); work("a name within the first bar of a part", [(4, "movement", "Aria")], first: [4], late: [4])
        let parts = [(3, "movement", "Menuetto"), (5, "movement", "Aria")]
        for (bar, jump) in [(7, "D.C. al Fine"), (7, "Menuetto D.C."), (7, "Menuett da capo"), (7, "Aria D.C."), (7, "Gigue D.C."), (7, "D.S. al Coda"), (7, "Dal Segno"), (7, "D.C."), (4, "D.C. al Fine"), (2, "D.C. al Fine"), (7, "To Coda"), (7, "Fine"), (7, "Suite D.C.")] {
            work("\(jump) in bar \(bar + 1)", parts + [(bar, "jump", jump)])
            work("\(jump) in bar \(bar + 1), with a Fine and a segno before", parts + [(1, "jump", "Fine"), (3, "segno", ""), (bar, "jump", jump)])
            work("\(jump) in bar \(bar + 1), with both in its own part", parts + [(5, "jump", "Fine"), (6, "segno", ""), (bar, "jump", jump)])
        }
        work("two menuets", [(0, "movement", "Menuet I"), (3, "movement", "Menuet II"), (6, "jump", "Menuet I D.C.")]); work("nothing", [(3, "movement", ""), (5, "movement", "1")])
        run.say("no bars: \(Sheet().movements)")
    }

    private static func slurEnds(_ run: inout WholeRun) throws {
        func told(_ own: Sheet) -> String { own.slurs.map { "\($0.from.bar + 1)/\($0.from.voice)/\($0.from.event)-\($0.to.bar + 1)/\($0.to.voice)/\($0.to.event)" }.joined(separator: " ") }
        // Slurs of the app's own, one in the other; one without an end; across bars and voices.
        var own = sheet([(0, "C5:4( D5:4( E5:4) F5:4) | C5:4) D5:4( E5:2 | C5:1)"), (0, "E4:2( F4:2 | G4:1) | r:1"), (1, "C3:2( G3:2( | C3:1 | C3:1)")])
        run.say("the app's own: \(told(own))"); own.dropLooseSlurs(); run.say("without loose ends: \(told(own))")
        func place(_ bar: Int, _ voice: Int, _ event: Int) -> Sheet.Place { .init(bar: bar, voice: voice, event: event) }
        // Of a page: both ends carry a number, an end may come first.
        var page = sheet([(0, "r:4 D5:4 E5:4 r:4 | r:2 E5:2 | C5:1 | r:1"), (0, "r:1 | G4:2 A4:2 | E5:8g F4:1"), (1, "C3:1 | r:1 | C3:2 G3:2 | C3:1")])
        let slurs: [Sheet.Slur] = [.init(from: place(0, 0, 0), to: place(0, 0, 3)), .init(from: place(0, 0, 1), to: place(1, 0, 0)), .init(from: place(0, 1, 0), to: place(1, 1, 1)), .init(from: place(0, 2, 0), to: place(1, 2, 0)), .init(from: place(1, 0, 0), to: place(1, 0, 0)), .init(from: place(2, 1, 0), to: place(2, 1, 1)),
                                   .init(from: place(3, 0, 0), to: place(3, 2, 0)), .init(from: place(1, 1, 1), to: place(2, 1, 1)), .init(from: place(2, 2, 1), to: place(1, 2, 0)), .init(from: place(0, 0, 3), to: place(1, 0, 0))]
        page.set(slurs: slurs); run.say("set: \(told(page)) | \(page.told.joined(separator: " / "))")
        for range in [0..<1, 0..<2, 1..<2, 1..<3, 2..<3, 3..<4, 0..<4] { run.say("in bars \(range): " + page.slurs(in: range).map { "\($0.from.bar + 1)/\($0.from.voice)/\($0.from.event)-\($0.to.bar + 1)/\($0.to.voice)/\($0.to.event)" }.joined(separator: " ") + " | the first clipped " + (page.clipped(slurs[1], to: range).map { "\($0)" } ?? "none")) }
        page.slursToNotes(); run.say("from note to note: \(told(page))")
        // A second voice that is not there in one bar: from a rest to its next note beyond it, to the very next note, back over it; from a small note to its own, from a note to one that begins with it or before it, and one that goes back.
        var other = sheet([(0, "C5:4 r:4 D5:4 E5:4 | C5:1 | G5:8g C5:4 r:4 D5:2 | r:2 E5:2"), (0, "G4:2 r:2 | r:1 | r:2 F4:2 | A4:4 r:4 B4:4 r:4"), (1, "C3:1 | C3:1 | C3:1 | C3:1")])
        other.bars[1].voices.remove(at: 1)
        let ties: [(String, Sheet.Slur)] = [("over the bar without it", .init(from: place(0, 1, 1), to: place(3, 1, 0))), ("to the very next note", .init(from: place(0, 0, 1), to: place(0, 0, 2))), ("back over the bar", .init(from: place(0, 1, 0), to: place(2, 1, 0))), ("from a small note", .init(from: place(2, 0, 0), to: place(2, 0, 2))),
                                            ("to one before it", .init(from: place(3, 0, 0), to: place(3, 1, 1))), ("to one that begins with it", .init(from: place(3, 0, 1), to: place(3, 1, 3))), ("back in its voice", .init(from: place(0, 0, 3), to: place(0, 0, 2)))]
        for (name, slur) in ties {
            other.set(slurs: [slur])
            let parts = [0..<1, 1..<2, 1..<3, 0..<4].map { "\($0) " + (other.slurs(in: $0).first.map { "\($0.from.bar + 1)/\($0.from.voice)/\($0.from.event)-\($0.to.bar + 1)/\($0.to.voice)/\($0.to.event)" } ?? "none") }
            let before = told(other); other.slursToNotes(); run.say("\(name): \(before), in bars \(parts.joined(separator: ", ")), from note to note \(told(other))")
        }
        var bare = sheet([(0, "C5:1")]); bare.slursToNotes(); bare.dropLooseSlurs(); run.say("none: \(told(bare))")
        // As files write them: numbers used twice, in both hands, ends before beginnings.
        var reader = SlurReader()
        let ends: [(String, Int, Double, String)] = [("1", 0, 0, "<slur type=\"start\"/>"), ("2", 1, 0, "<slur type=\"start\" number=\"1\"/>"), ("1", 0, 480, "<slur type=\"start\" number=\"1\"/><slur type=\"stop\" number=\"1\"/>"), ("2", 1, 480, "<slur type=\"stop\" number=\"1\"/>"), ("1", 0, 960, "<slur type=\"stop\"/><slur type=\"continue\"/>"), ("1", 0, 1440, "<slur type=\"stop\" number=\"2\"/>"),
                                                     ("2", 1, 960, "<slur type=\"start\" number=\"2\"/>"), ("3", 0, 1440, "<slur type=\"start\" number=\"2\"/>"), ("1", 0, 1920, "<slur type=\"start\" number=\"3\"/>"), ("3", 0, 2400, "<slur type=\"stop\" number=\"3\"/>"), ("1", 0, 2400, "<slur type=\"start\" number=\"4\"/>"), ("1", 0, 2880, "<slur type=\"start\" number=\"4\"/>"), ("2", 1, 2880, "<slur type=\"stop\" number=\"4\"/>"), ("2", 1, 2880, "<slur type=\"stop\" number=\"4\"/>"),
                                                     // An end and a beginning at one time: in one voice they are two slurs, in two voices one; an end before its time is another's.
                                                     ("1", 0, 3360, "<slur type=\"stop\" number=\"5\"/>"), ("1", 0, 3360, "<slur type=\"start\" number=\"5\"/>"), ("1", 0, 3840, "<slur type=\"stop\" number=\"5\"/>"), ("1", 0, 3840, "<slur type=\"stop\" number=\"6\"/>"), ("2", 1, 3840, "<slur type=\"start\" number=\"6\"/>"), ("1", 0, 4320, "<slur type=\"stop\" number=\"3\"/>"), ("1", 0, 4800, "<slur type=\"start\" number=\"3\"/>")]
        for (voice, staff, time, text) in ends { var event = Sheet.Event(); reader.read(try node("<note><notations>\(text)</notations></note>"), voice: voice, staff: staff, at: time, into: &event); run.say("voice \(voice) at \(Int(time)) \(text): " + (event.slurs ?? []).map { "\($0.begins ? "begins" : "ends") \($0.id)" }.joined(separator: ", ")) }
    }
}

// MARK: - Drawing

private extension Optional where Wrapped == String { var orEmpty: String { self ?? "" } }

private extension PrintedPage {
    /// So many bars of quarters in both hands, two in a line.
    static func tune(_ bars: Int) -> PrintedPage {
        let right: [[Int?]] = [[5, 6, 7, 6], [7, 6, 5, 6], [4, 5, 6, 3], [6, 7, 8, 5]], left: [[Int?]] = [[2, 3, 2, 1], [1, 2, 3, 2], [3, 4, 3, 2], [2, 1, 3, 4]]
        return PrintedPage(right: (0..<bars).map { right[$0 % 4] }, left: (0..<bars).map { left[$0 % 4] })
    }
    static func width(_ text: String, _ font: String, _ size: Double) -> Double { Double((text as NSString).size(withAttributes: [.font: CTFontCreateWithName(font as CFString, size, nil)]).width) }

    /// A note drawn at this time. `place`: its number in the voice; none: the reader did not see it.
    func put(_ bar: Int, _ staff: Int, _ tick: Int, _ heights: [Int], _ length: Sheet.Length = .init(), at place: Int? = nil) {
        let event = note(bar, staff, tick, heights, length: length)
        if let place { change { $0.bars[bar].voices[staff].events.insert(event, at: place) } }
    }
    /// One more voice.
    func voice(_ bar: Int, _ staff: Int, _ notes: [(tick: Int, heights: [Int], length: Sheet.Length)]) {
        let events = notes.map { note(bar, staff, $0.tick, $0.heights, length: $0.length) }
        change { $0.bars[bar].voices.append(.init(staff: staff, events: events)) }
    }
    /// A small note, `before` spaces left of the place of its large one.
    func small(_ bar: Int, _ tick: Int, _ height: Int, _ code: UInt16, _ type: Int = 8, staff: Int = 0, before: Double = 2.4, at place: Int) {
        let x = Self.x(bar, tick) - before * Self.u, y = Self.y(bar, staff, height)
        sign(code, x - 0.4 * Self.u, y)
        var own = Sheet.Event(pitches: [.init(step: (staff == 0 ? Sheet.Clef.treble : .bass).low + height, alter: 0)], length: .init(type: type), isGrace: true)
        own.spot = CGPoint(x: x.rounded(), y: y)
        change { $0.bars[bar].voices[staff].events.insert(own, at: place) }
    }
    /// From this beat on another clef stands on the page. `isRead`: the reader saw it, too, and its notes sound so; else they stay as the old clef has them.
    func clef(_ bar: Int, _ staff: Int, _ beat: Int, _ name: String, isRead: Bool = true) {
        sign(name == "F" ? 0xE062 : 0xE050, Self.x(bar, 480 * beat) - 38, Self.top(bar / 2, staff) + (name == "F" ? 1 : 3) * Self.u, size: 0.8)
        guard isRead else { return }
        let new = Sheet.Clef(staff: staff, tick: 480 * beat, sign: name, line: name == "F" ? 4 : 2)
        change { sheet in
            let old = sheet.bars[...bar].flatMap(\.clefs).last { $0.staff == staff } ?? (staff == 0 ? .treble : .bass)
            for other in bar..<sheet.bars.count { for voice in sheet.bars[other].voices.indices where sheet.bars[other].voices[voice].staff == staff { for event in sheet.bars[other].voices[voice].events.indices where other > bar || event >= beat {
                for pitch in sheet.bars[other].voices[voice].events[event].pitches.indices where !sheet.bars[other].voices[voice].events[event].pitches[pitch].isAcross { sheet.bars[other].voices[voice].events[event].pitches[pitch].step += new.low - old.low }
            } } }
            sheet.bars[bar].clefs.append(new)
        }
    }
    /// A figure for each quarter, over the right hand or under the left one. No font: that of the signs.
    func digits(_ bar: Int, _ staff: Int, _ digits: [Int?], font: String = "TimesNewRomanPS-BoldMT") {
        for (beat, digit) in digits.enumerated() {
            guard let digit else { continue }
            let x = Self.x(bar, 480 * beat), y = staff == 0 ? Self.over(bar, 1) : Self.under(bar, 2.6)
            if font.isEmpty { sign(UInt16(0xED10 + digit), x - 6, y) } else { text("\(digit)", x, y, font: font) }
        }
    }
    /// A fine curve, so many spaces high, with places where nothing is printed, as shares of its length.
    func arc(_ from: (x: Double, y: Double), _ to: (x: Double, y: Double), _ high: Double, width: Double = 2, without: [ClosedRange<Double>] = []) {
        var part: [(Double, Double)] = []
        for k in 0...100 {
            let share = Double(k) / 100
            if without.contains(where: { $0.contains(share) }) { if part.count > 1 { stroke(part, width) }; part = []; continue }
            part.append((from.x + share * (to.x - from.x), from.y + share * (to.y - from.y) - 4 * high * Self.u * share * (1 - share)))
        }
        if part.count > 1 { stroke(part, width) }
    }
    /// The figure, its foot under the row, and so many dashes behind it. `corner`: a hook at the end, down 1, up -1.
    func octaveLine(_ figure: String, _ x: Double, _ y: Double, _ dashes: Int, corner: Double = 0, dash: Double = 6, step: Double = 10, width: Double = 2, lean: Double = 0, size: Double = 28, without: ClosedRange<Int>? = nil) {
        if !figure.isEmpty { text(figure, x - (figure == "15" ? 20 : 8), y + 9.5, size: size) }
        let from = x + 4 + (figure.count > 2 ? 24 : 0)
        func at(_ far: Double) -> (Double, Double) { (from + far, y + lean * far) }
        for number in 0..<dashes where without?.contains(number) != true { stroke([at(step * Double(number)), at(step * Double(number) + dash)], width) }
        if corner != 0 { let end = at(step * Double(dashes)); stroke([(end.0, end.1 - corner), (end.0, end.1 + 9 * corner)], 2) }
    }

    // MARK: How it came into the picture

    struct Look {
        /// `blur`: through so much coarser points.
        var size = 1.0, lean = 0.0, blur = 1.0
        /// Three of five lines of each staff are pale; the paper lies in a shadow; so many specks; cut out of it; parts of it that are white.
        var isWorn = false, isDark = false, specks = 0, cut: CGRect?, blank: [CGRect] = []
    }

    func taken(_ look: Look) throws -> (picture: CGImage, sheet: Sheet) {
        func canvas(_ width: Int, _ height: Int) throws -> CGContext {
            let own = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            own.setFillColor(gray: 1, alpha: 1)
            own.fill(CGRect(x: 0, y: 0, width: width, height: height))
            own.interpolationQuality = .high
            return own
        }
        var (picture, sheet) = (picture(), sheet)
        let (w, h) = (picture.width, picture.height), whole = CGRect(x: 0, y: 0, width: w, height: h)
        if look.isWorn || !look.blank.isEmpty {
            let own = try canvas(w, h)
            own.draw(picture, in: whole)
            let points = own.data!.assumingMemoryBound(to: UInt8.self)
            func set(_ x: Int, _ y: Int, _ value: UInt8) { for part in 0..<3 { points[4 * (y * w + x) + part] = value } }
            func isLight(_ x: Int, _ y: Int) -> Bool { points[4 * (y * w + x)] > 200 }
            for box in look.blank { for y in max(0, Int(box.minY))..<min(h, Int(box.maxY)) { for x in max(0, Int(box.minX))..<min(w, Int(box.maxX)) { set(x, y, 255) } } }
            if look.isWorn { for line in 0..<(sheet.bars.count + 1) / 2 { for staff in 0...1 { for step in 2..<5 {
                let y = Int(Self.top(line, staff)) + step * Int(Self.u)
                for x in Int(Self.left)..<Int(Self.right) where isLight(x, y - 4) && isLight(x, y + 3) { set(x, y - 1, 205); set(x, y, 205) }
            } } } }
            picture = own.makeImage()!
        }
        if look.blur > 1 {
            let small = try canvas(Int(Double(w) / look.blur), Int(Double(h) / look.blur)), own = try canvas(w, h)
            small.draw(picture, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
            own.draw(small.makeImage()!, in: whole)
            picture = own.makeImage()!
        }
        let own = try canvas(Int(Double(w) * look.size), Int(Double(h) * look.size)), middle = CGPoint(x: Double(w) / 2, y: Double(h) / 2)
        own.scaleBy(x: look.size, y: look.size)
        own.translateBy(x: middle.x, y: middle.y)
        own.rotate(by: -look.lean)
        own.translateBy(x: -middle.x, y: -middle.y)
        own.draw(picture, in: whole)
        let points = own.data!.assumingMemoryBound(to: UInt8.self)
        if look.isDark { for y in 0..<own.height { for x in 0..<own.width { for part in 0..<3 { let i = 4 * (y * own.width + x) + part; points[i] = UInt8(Double(points[i]) * (0.5 + 0.45 * Double(x) / Double(own.width)) * (part == 2 ? 0.85 : 1)) } } } }
        var seed: UInt64 = 7
        func next(_ most: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(seed >> 33) % most }
        for _ in 0..<look.specks { let (x, y) = (next(own.width - 2), next(own.height - 2)); for (a, b) in [(0, 0), (1, 0), (0, 1)] { for part in 0..<3 { points[4 * ((y + b) * own.width + x + a) + part] = 60 } } }
        picture = own.makeImage()!
        if let cut = look.cut { picture = try #require(picture.cropping(to: cut)) }
        func moved(_ spot: CGPoint) -> CGPoint {
            let (x, y, c, s) = (spot.x - middle.x, spot.y - middle.y, cos(look.lean), sin(look.lean))
            return CGPoint(x: ((middle.x + c * x - s * y) * look.size - (look.cut?.minX ?? 0)).rounded(), y: ((middle.y + s * x + c * y) * look.size - (look.cut?.minY ?? 0)).rounded())
        }
        for bar in sheet.bars.indices { for voice in sheet.bars[bar].voices.indices { for event in sheet.bars[bar].voices[voice].events.indices { sheet.bars[bar].voices[voice].events[event].spot = sheet.bars[bar].voices[voice].events[event].spot.map(moved) } } }
        return (picture, sheet)
    }

    // MARK: What the reader writes

    struct Reader {
        /// An octave line that it saw, from a bar and its tick to another.
        struct Line { let staff: Int, type: String, from: [Int], to: [Int] }
        /// `signs`: notes before which it saw a sharp, flat or natural sign, by bar, voice and number. `apart`: bar and hand that it read in two ways. `parts`: a part for each hand.
        var lines: [Line] = [], signs: Set<[Int]> = [], apart: Set<[Int]> = [], parts = 1
    }
    /// The notes under these lines sound as the reader takes them.
    func sound(_ lines: [Reader.Line]) {
        change { sheet in for line in lines { for bar in sheet.bars.indices { for event in sheet.bars[bar].voices[line.staff].events.indices {
            let at = [bar, 480 * event]
            if !at.lexicographicallyPrecedes(line.from), at.lexicographicallyPrecedes(line.to) { sheet.bars[bar].voices[line.staff].events[event].pitches[0].step += line.type == "down" ? 7 : -7 }
        } } } }
    }
    static func file(_ sheet: Sheet, _ own: Reader, _ size: Double) -> String {
        let types = [1: "whole", 2: "half", 4: "quarter", 8: "eighth", 16: "16th", 32: "32nd", 64: "64th"]
        func clef(_ clef: Sheet.Clef) -> String { "<clef number=\"\(own.parts == 1 ? clef.staff + 1 : 1)\"><sign>\(clef.sign)</sign><line>\(clef.line)</line></clef>" }
        func measure(_ bar: Int, _ staves: ClosedRange<Int>) -> String {
            let now = sheet.bars[bar], whole = sheet.ticks(of: bar), voices = now.voices.indices.filter { staves.contains(now.voices[$0].staff) }
            var out = bar > 0 ? "" : "<attributes><divisions>480</divisions><key><fifths>\(sheet.sharps(at: 0))</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time>\(own.parts == 1 ? "<staves>2</staves>" : "")\(staves.map { clef($0 == 0 ? .treble : .bass) }.joined())</attributes>", last = 0
            for voice in voices {
                let (staff, events) = (now.voices[voice].staff, now.voices[voice].events), starts = Sheet.starts(events, bar: whole), isFirst = voices.first { now.voices[$0].staff == staff } == voice
                if last > 0 { out += "<backup><duration>\(last)</duration></backup>" }
                for (number, event) in events.enumerated() {
                    if isFirst, !event.isGrace {
                        out += now.clefs.filter { $0.staff == staff && $0.tick == starts[number] }.map { "<attributes>\(clef($0))</attributes>" }.joined()
                        for line in own.lines where line.staff == staff { for (at, type) in [(line.to, "stop"), (line.from, line.type)] where at == [bar, starts[number]] { out += "<direction><direction-type><octave-shift type=\"\(type)\" size=\"8\"/></direction-type><staff>\(staff + 1)</staff></direction>" } }
                    }
                    for (rank, pitch) in (event.pitches.isEmpty ? [nil] : event.pitches.map(Optional.init)).enumerated() {
                        out += "<note>"
                        if let spot = event.spot { out += "<!--imgpos:\(Int(spot.x)),\(Int(Double(spot.y) - Double((pitch?.step ?? 0) - (event.pitches.first?.step ?? 0)) * u / 2 * size))\(own.apart.contains([bar, staff]) ? " apart" : "")-->" }
                        out += (event.isGrace ? "<grace/>" : "") + (rank > 0 ? "<chord/>" : "")
                        out += pitch.map { "<pitch><step>\(Music.letters[$0.step % 7])</step>\($0.alter == 0 ? "" : "<alter>\($0.alter)</alter>")<octave>\($0.step / 7)</octave></pitch>" } ?? (event.length.type == 0 ? "<rest measure=\"yes\"/>" : "<rest/>")
                        out += (event.isGrace ? "" : "<duration>\(event.length.type == 0 ? whole : Int(event.length.ticks.rounded()))</duration>") + "<voice>\(voice + 1)</voice><type>\(types[event.length.type] ?? "whole")</type>" + String(repeating: "<dot/>", count: event.length.dots)
                        if own.signs.contains([bar, voice, number]) { out += "<accidental>natural</accidental>" }
                        if event.length.isTuplet { out += "<time-modification><actual-notes>\(event.length.actual)</actual-notes><normal-notes>\(event.length.normal)</normal-notes></time-modification>" }
                        out += own.parts == 1 ? "<staff>\(staff + 1)</staff>" : ""
                        let marks = event.marks.sorted().filter(Sheet.ornaments.contains)
                        out += (rank > 0 || marks.isEmpty ? "" : "<notations><ornaments>\(marks.map { "<\($0)/>" }.joined())</ornaments></notations>") + "</note>"
                    }
                }
                last = starts.last!
            }
            return "<measure number=\"\(bar + 1)\">\(out)</measure>"
        }
        let parts = (own.parts == 1 ? [0...1] : [0...0, 1...1]).enumerated().map { number, staves in "<part id=\"P\(number + 1)\">\(sheet.bars.indices.map { measure($0, staves) }.joined())</part>" }
        return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"3.1\"><part-list>\(parts.indices.map { "<score-part id=\"P\($0 + 1)\"><part-name>Piano</part-name></score-part>" }.joined())</part-list>\(parts.joined())</score-partwise>"
    }
}

// MARK: - A sheet in words

private extension Sheet {
    /// Each note at a place of its time, as on a page: 100 points for a quarter.
    mutating func spot() {
        for bar in bars.indices { for voice in bars[bar].voices.indices {
            let starts = Self.starts(bars[bar].voices[voice].events, bar: ticks(of: bar))
            for event in bars[bar].voices[voice].events.indices { bars[bar].voices[voice].events[event].spot = CGPoint(x: 100 + Double(starts[event]) / 4.8 - (bars[bar].voices[voice].events[event].isGrace ? 20 : 0), y: 100 + 120 * Double(bars[bar].voices[voice].staff) + 20 * Double(voice) + 1000 * Double(bar)) }
        } }
    }

    static func told(_ own: Sign) -> String { "\(own.name)\(own.number == 1 ? "" : " \(own.number)")\(own.text.map { " \"\($0)\"" } ?? "") \(own.staff == 0 ? "right" : "left") \(own.tick)\(own.isAbove.map { $0 ? " above" : " below" } ?? "")" }
    private static func told(_ own: Event) -> String {
        let notes = own.pitches.map { one in Music.letters[((one.step % 7) + 7) % 7] + (one.alter == 0 ? "" : String(repeating: one.alter > 0 ? "#" : "b", count: abs(one.alter))) + "\(one.step / 7)" + (one.isTied ? "~" : "") + (one.isAcross ? "x" : "") + (one.finger.map { "(\($0))" } ?? "") }.joined(separator: "+"), long = own.length
        if let gap = own.gap { return "silence \(gap)" }
        return (notes.isEmpty ? "rest" : notes) + ":\(long.type)" + String(repeating: ".", count: long.dots) + (long.isTuplet ? "t\(long.actual)/\(long.normal)" : "") + (own.isGrace ? "g" : "") + (own.marks.isEmpty ? "" : " {\(own.marks.sorted().joined(separator: ", "))}")
    }
    static func told(_ bar: Bar, _ whole: Int) -> String {
        var out: [String] = []
        if let own = bar.time { out.append("\(own.beats)/\(own.unit)") }
        if let own = bar.sharps, own != 0 { out.append("\(own) sharps") }
        if let own = bar.ticks { out.append("\(own) long") }
        out += bar.clefs.map { "clef \($0.sign)\($0.line) \($0.staff == 0 ? "right" : "left") \($0.tick)" }
        out += bar.voices.map { voice in
            let starts = Self.starts(voice.events, bar: whole)
            return (voice.staff == 0 ? "right " : "left ") + zip(voice.events, starts).map { "\($1) \(told($0))" }.joined(separator: ", ")
        }
        out += (bar.octaves ?? []).map { "octave \($0.up) \($0.staff == 0 ? "right" : "left") \($0.from) to \($0.to.map { "\($0)" } ?? "the end")" } + (bar.signs ?? []).map(told)
        if bar.opens == true { out.append("a repeat begins") }
        if let own = bar.closes { out.append("played \(own) times") }
        if let own = bar.ending { out.append("ending \(own)") }
        if let own = bar.edge { out.append(own) }
        if bar.isRepaired || bar.repair != nil { out.append("changed: \(bar.repair ?? "nothing said")") }
        return out.joined(separator: " | ")
    }
    /// Each bar in a line, then the slurs.
    var told: [String] {
        let slurs = slurs
        return bars.indices.map { "bar \($0 + 1): " + Self.told(bars[$0], ticks(of: $0)) } + (slurs.isEmpty ? [] : ["slurs " + slurs.map { "\($0.from.bar + 1)/\($0.from.voice)/\($0.from.event) to \($0.to.bar + 1)/\($0.to.voice)/\($0.to.event)" }.joined(separator: ", ")])
    }
}
