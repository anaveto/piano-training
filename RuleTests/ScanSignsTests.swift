import CoreGraphics
import Testing

/// What the reader of pictures leaves out and the app finds in the ink itself: slurs, hairpins, fingers, ornaments, the stroke of a small note, words.
@MainActor struct ScanSignsTests {
    init() { begin() }

    @Test func aBarePageStaysAsItWas() throws {
        let page = PrintedPage(), read = try page.read()
        #expect(read.sheet == page.sheet && read.unclear.isEmpty && read.doubts.isEmpty)
        #expect(read.said.first == "2 staves, 2 with a clef, lines 12.0 points apart, 16 of 16 heads found again")
    }

    /// The reader says a place a few spaces off: the head that stands there is taken, and what is drawn over it is its own.
    @Test func theHeadsAreFoundAgainBesideTheirPlace() throws {
        let page = PrintedPage()
        page.slur(0, (0, 0), (0, 3))
        page.change { sheet in for event in 0..<4 { sheet.bars[0].voices[0].events[event].spot!.x += 3 * PrintedPage.u } }
        let read = try page.read()
        #expect(read.sheet.slursInWords == ["right 1.1 to 1.4"] && read.said[0].hasSuffix("16 of 16 heads found again"))
    }

    /// The reader says a place that is nearer to the head beside it, of a note as high: the notes of a hand stand one after the other, so each has its own head, with its own finger.
    @Test(arguments: [(1, -4.5), (0, 4.5)], [0, 1]) func twoNotesDoNotShareAHead(_ read: (event: Int, off: Double), _ staff: Int) throws {
        let page = PrintedPage(right: [[5, 5, 7, 6], [7, 6, 5, 6]], left: [[2, 2, 3, 1], [1, 2, 3, 2]])
        for (beat, digit) in [1, 2, 3, 4].enumerated() { page.text("\(digit)", PrintedPage.x(0, 480 * beat), staff == 0 ? PrintedPage.over(0, 1) : PrintedPage.under(0, 2.6)) }
        page.change { $0.bars[0].voices[staff].events[read.event].spot!.x += read.off * PrintedPage.u }
        let found = try page.read(), hand = staff == 0 ? "right" : "left"
        #expect(found.said[0].hasSuffix("16 of 16 heads found again"))
        #expect(found.sheet.fingersInWords == ["\(hand) 1.1: 1", "\(hand) 1.2: 2", "\(hand) 1.3: 3", "\(hand) 1.4: 4"])
    }

    // MARK: Slurs

    /// Over the right hand and under the left one.
    @Test func aSlurGoesFromItsFirstNoteToItsLast() throws {
        let page = PrintedPage()
        page.slur(0, (0, 0), (0, 3))
        page.slur(1, (0, 1), (0, 2))
        let read = try page.read().sheet
        #expect(read.slursInWords == ["right 1.1 to 1.4", "left 1.2 to 1.3"])
    }

    @Test func oneEndsWhereTheNextBegins() throws {
        let page = PrintedPage()
        page.slur(0, (0, 0), (0, 2))
        page.slur(0, (0, 2), (0, 3))
        let read = try page.read().sheet
        #expect(read.slursInWords == ["right 1.1 to 1.3", "right 1.3 to 1.4"])
    }

    /// Its curve crosses a bar line's place.
    @Test func aSlurGoesOnInTheNextBar() throws {
        let page = PrintedPage()
        page.slur(0, (0, 2), (1, 1))
        let read = try page.read().sheet
        #expect(read.slursInWords == ["right 1.3 to 2.2"])
    }

    /// At the end of the line it is open, and so it begins in the next one; without a beginning that is seen there it ends with the first note.
    @Test(arguments: [(true, "right 2.3 to 3.2"), (false, "right 2.3 to 3.1")]) func aSlurGoesOnInTheNextLine(_ isSeen: Bool, _ slur: String) throws {
        let bars = [[5, 6, 7, 6], [7, 6, 5, 6], [5, 6, 7, 6], [7, 6, 5, 6]], page = PrintedPage(right: bars, left: [[2, 3, 2, 1], [1, 2, 3, 2], [2, 3, 2, 1], [1, 2, 3, 2]])
        let u = PrintedPage.u, over = PrintedPage.over(1, 0.6)
        page.slur((PrintedPage.x(1, 960), over), (PrintedPage.right + 0.5 * u, over - 0.8 * u), high: 0.9)
        if isSeen { page.slur((PrintedPage.x(2, 0) - 4 * u, PrintedPage.over(2, 1.2)), (PrintedPage.x(2, 480), PrintedPage.over(2, 0.6)), high: 0.9) }
        let read = try page.read().sheet
        #expect(read.slursInWords == [slur])
    }

    /// A line without a curve is none: the bracket of an ending, a beam of its own.
    @Test func aStraightLineIsNoSlur() throws {
        let page = PrintedPage()
        page.stroke([(PrintedPage.x(0, 0), PrintedPage.over(0, 1)), (PrintedPage.x(0, 1440), PrintedPage.over(0, 1))], 2)
        let read = try page.read().sheet
        #expect(read.slursInWords == [])
    }

    /// The reader knows the note better where both see one that differs by a note at one end; what it saw where the ink shows another one goes.
    @Test(arguments: [(0, 2, ["right 1.1 to 1.3"]), (1, 3, ["right 1.2 to 1.4"]), (0, 1, ["right 1.1 to 1.4"])]) func withWhatTheReaderSaw(_ from: Int, _ to: Int, _ slurs: [String]) throws {
        let page = PrintedPage()
        page.slur(0, (0, 0), (0, 3))
        page.change { $0.set(slurs: [Sheet.Slur(from: Sheet.Place(bar: 0, voice: 0, event: from), to: Sheet.Place(bar: 0, voice: 0, event: to))]) }
        let read = try page.read().sheet
        #expect(read.slursInWords == slurs)
    }

    /// Where the ink shows none over its notes it stays.
    @Test func whatOnlyTheReaderSawStays() throws {
        let page = PrintedPage()
        page.slur(0, (0, 0), (0, 3))
        page.change { $0.set(slurs: [Sheet.Slur(from: Sheet.Place(bar: 1, voice: 0, event: 0), to: Sheet.Place(bar: 1, voice: 0, event: 2))]) }
        let read = try page.read().sheet
        #expect(read.slursInWords == ["right 1.1 to 1.4", "right 2.1 to 2.3"])
    }

    /// One key twice under a curve, with dots: it is played twice.
    @Test(arguments: [true, false]) func aKeyWithDotsIsNotHeld(_ hasDots: Bool) throws {
        let page = PrintedPage(right: [[6, 6, 7, 6], [7, 6, 5, 6]])
        page.change { sheet in
            sheet.bars[0].voices[0].events[0].pitches[0].isTied = true
            if hasDots { for event in 0..<2 { sheet.bars[0].voices[0].events[event].marks = ["staccato"] } }
        }
        let read = try page.read().sheet
        #expect(read.bars[0].voices[0].events[0].pitches[0].isTied == !hasDots)
        #expect(read.slursInWords == (hasDots ? ["right 1.1 to 1.2"] : []))
    }

    // MARK: Hairpins

    /// Between the staves it belongs to both hands and stands with the right one, under the left hand with that one.
    @Test(arguments: [(0.0, 1.2, "crescendo"), (1.2, 0, "diminuendo")]) func aHairpin(_ open: Double, _ close: Double, _ name: String) throws {
        let page = PrintedPage()
        page.hairpin(PrintedPage.x(0, 0), PrintedPage.x(0, 960), PrintedPage.top(0, 0) + 7.5 * PrintedPage.u, open: open, close: close)
        page.hairpin(PrintedPage.x(1, 480), PrintedPage.x(1, 1440), PrintedPage.under(1, 3), open: open, close: close)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["\(name) right 1.1", "stop right 1.3", "\(name) left 2.2", "stop left 2.4"])
    }

    @Test func itSwellsAndFalls() throws {
        let page = PrintedPage(), y = PrintedPage.top(0, 0) + 7.5 * PrintedPage.u
        page.hairpin(PrintedPage.x(0, 0), PrintedPage.x(0, 480), y, open: 0, close: 1.2)
        page.hairpin(PrintedPage.x(0, 960), PrintedPage.x(0, 1440), y, open: 1.2, close: 0)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["crescendo right 1.1", "stop right 1.2", "diminuendo right 1.3", "stop right 1.4"])
    }

    /// Over a bar line it goes on, up to the end of the last bar where it reaches past its notes.
    @Test func aHairpinOverTwoBars() throws {
        let page = PrintedPage()
        page.hairpin(PrintedPage.x(0, 960), PrintedPage.x(1, 480), PrintedPage.top(0, 0) + 7.5 * PrintedPage.u, open: 0, close: 1.6)
        page.hairpin(PrintedPage.x(1, 480), PrintedPage.right - 10, PrintedPage.under(0, 3), open: 1.4, close: 0)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["crescendo right 1.3", "stop right 2.2", "diminuendo left 2.2", "stop left 2.5"])
    }

    /// The two lines of a long one are as close as one thick line for many spaces before they meet: it begins and ends where they meet.
    @Test(arguments: [(0.0, 1.4, "crescendo"), (1.4, 0, "diminuendo")]) func aLongHairpin(_ open: Double, _ close: Double, _ name: String) throws {
        let page = PrintedPage()
        page.hairpin(PrintedPage.x(0, 0), PrintedPage.x(1, 960), PrintedPage.top(0, 0) + 7.5 * PrintedPage.u, open: open, close: close)
        page.hairpin(PrintedPage.x(0, 480), PrintedPage.x(1, 480), PrintedPage.under(0, 3), open: open, close: close)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["\(name) right 1.1", "\(name) left 1.2", "stop right 2.3", "stop left 2.2"])
    }

    /// It begins anew in the next line with its lines apart.
    @Test func aHairpinOverTwoLines() throws {
        let page = PrintedPage(right: [[5, 6, 7, 6], [7, 6, 5, 6], [5, 6, 7, 6], [7, 6, 5, 6]], left: [[2, 3, 2, 1], [1, 2, 3, 2], [2, 3, 2, 1], [1, 2, 3, 2]])
        page.hairpin(PrintedPage.x(1, 480), PrintedPage.right - 6, PrintedPage.top(0, 0) + 7.5 * PrintedPage.u, open: 0, close: 1.4)
        page.hairpin(PrintedPage.x(2, 0) - 10, PrintedPage.x(2, 960), PrintedPage.top(1, 0) + 7.5 * PrintedPage.u, open: 0.8, close: 1.8)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["crescendo right 2.2", "stop right 3.3"])
    }

    /// As wide as two heads it is an accent.
    @Test func anAccentIsNoHairpin() throws {
        let page = PrintedPage(), x = PrintedPage.x(0, 480), y = PrintedPage.over(0, 2)
        page.hairpin(x - 10, x + 12, y, open: 1, close: 0)
        let read = try page.read().sheet
        #expect(read.signsInWords == [])
    }

    /// Over quick notes it reaches from one to the next, and is still none.
    @Test func anAccentOverQuickNotesIsNoHairpin() throws {
        let page = PrintedPage(right: [[5, 6, nil, 6], [7, 6, 5, 6]]), x = PrintedPage.x(0, 1080)
        let quick = (0..<4).map { page.note(0, 0, 960 + 120 * $0, [6], length: Sheet.Length(type: 16)) }
        page.change { $0.bars[0].voices[0].events.insert(contentsOf: quick, at: 2) }
        page.hairpin(x - 14, x + 14, PrintedPage.over(0, 2), open: 1, close: 0)
        let read = try page.read().sheet
        #expect(read.signsInWords == [])
    }

    /// One upright line may cross a hairpin, as a bar line does; what many of them cross is none. `strokes`: where they stand, in points from its beginning.
    @Test(arguments: [([110], ["crescendo right 1.1", "stop right 1.3"]), ([80, 110, 140, 170], [])] as [([Double], [String])]) func linesAcrossAHairpin(_ strokes: [Double], _ signs: [String]) throws {
        let page = PrintedPage(), u = PrintedPage.u, x = PrintedPage.x(0, 0), y = PrintedPage.top(0, 0) + 7.5 * u
        page.hairpin(x, PrintedPage.x(0, 960), y, open: 0, close: 1.2)
        for stroke in strokes { page.stroke([(x + stroke, y - 3 * u), (x + stroke, y + 3 * u)], 3) }
        let read = try page.read().sheet
        #expect(read.signsInWords == signs)
    }

    /// What the reader took for hairpins is taken out: the ink shows them better. Loudness stays.
    @Test func theReadersOwnHairpinsGo() throws {
        let page = PrintedPage()
        page.change { $0.bars[0].signs = [Sheet.Sign(name: "crescendo", staff: 0, tick: 0), Sheet.Sign(name: "stop", staff: 0, tick: 960), Sheet.Sign(name: "p", staff: 0, tick: 0)] }
        let read = try page.read().sheet
        #expect(read.signsInWords == ["p right 1.1"])
    }

    // MARK: Fingers

    /// Over the notes of the right hand and under those of the left one; in the letters of books and in the font of the signs.
    @Test(arguments: ["TimesNewRomanPS-BoldMT", "Helvetica-Bold", ""]) func fingersStandAtTheirNotes(_ font: String) throws {
        let page = PrintedPage()
        for (beat, digit) in [1, 2, 3, 4].enumerated() {
            let (x, over, under) = (PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1), PrintedPage.under(0, 2.6)), low = 6 - digit
            if font.isEmpty { page.sign(UInt16(0xED10 + digit), x - 6, over); page.sign(UInt16(0xED10 + low), x - 6, under) } else { page.text("\(digit)", x, over, font: font); page.text("\(low)", x, under, font: font) }
        }
        let read = try page.read().sheet
        #expect(read.fingersInWords == ["right 1.1: 1", "right 1.2: 2", "right 1.3: 3", "right 1.4: 4", "left 1.1: 5", "left 1.2: 4", "left 1.3: 3", "left 1.4: 2"])
    }

    /// Two over a chord: the higher one is for the higher note. One alone over a chord is for its highest note.
    @Test func fingersOfAChord() throws {
        let page = PrintedPage()
        let chords = [0, 2].map { beat in page.note(1, 0, 480 * beat, [3, [7, 6, 5, 6][beat]].sorted()) }
        page.change { for (chord, beat) in zip(chords, [0, 2]) { $0.bars[1].voices[0].events[beat] = chord } }
        for (beat, digit) in [1, 2, 3, 4].enumerated() { page.text("\(digit)", PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1)) }
        page.text("5", PrintedPage.x(1, 0), PrintedPage.over(1, 2.6))
        page.text("2", PrintedPage.x(1, 0), PrintedPage.over(1, 1))
        page.text("4", PrintedPage.x(1, 960), PrintedPage.over(1, 1))
        let read = try page.read().sheet
        #expect(read.fingersInWords.suffix(2) == ["right 2.1: 2 5", "right 2.3: - 4"])
    }

    /// Before a chord it is for the note at its height.
    @Test(arguments: [(3, "right 2.1: 5 -"), (7, "right 2.1: - 5")]) func aFingerBeforeAChord(_ height: Int, _ finger: String) throws {
        let page = PrintedPage(), chord = page.note(1, 0, 0, [3, 7])
        page.change { $0.bars[1].voices[0].events[0] = chord }
        for (beat, digit) in [1, 2, 3, 4].enumerated() { page.text("\(digit)", PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1)) }
        page.text("5", PrintedPage.x(1, 0) - 1.8 * PrintedPage.u, PrintedPage.y(1, 0, height) + 7)
        let read = try page.read().sheet
        #expect(read.fingersInWords.last == finger)
    }

    /// The reader had taken the figure before a chord for a sharp, and another one for a wedge over the note. A sharp that is there stays.
    @Test(arguments: [(false, 0), (true, 1)]) func aFigureThatWasReadAsASign(_ hasSharp: Bool, _ alter: Int) throws {
        let page = PrintedPage(right: [[5, 6, 7, 6], [7, 6, nil, 6]]), u = PrintedPage.u, x = PrintedPage.x(1, 960), y = PrintedPage.y(1, 0, 7), chord = page.note(1, 0, 960, [3, 7])
        for (beat, digit) in [1, 2, 3, 4].enumerated() { page.text("\(digit)", PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1)) }
        page.text("5", x - (hasSharp ? 3.3 : 1.8) * u, y + 7)
        if hasSharp { page.sign(0xE262, x - 1.9 * u, y) }
        page.change { sheet in
            sheet.bars[0].voices[0].events[3].marks = ["staccatissimo"]
            sheet.bars[1].voices[0].events.insert(chord, at: 2)
            sheet.bars[1].voices[0].events[2].pitches[1].alter = 1
        }
        let read = try page.read().sheet
        #expect(read.fingersInWords.last == "right 2.3: - 5")
        #expect(read.bars[1].voices[0].events[2].pitches[1].alter == alter)
        #expect(read.marksInWords == [])
    }

    /// "23" over one note is a number, or a change of finger: neither 2 nor 3 is its finger, and the page asks. Two fingers one over the other stay those of a chord.
    @Test(arguments: ["23", "12", "35"]) func twoFiguresSideBySide(_ text: String) throws {
        let page = PrintedPage()
        for beat in 0..<4 { page.text("\(beat + 1)", PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1)) }
        page.text(text, PrintedPage.x(1, 480), PrintedPage.over(1, 1))
        let chord = page.note(1, 0, 1440, [4, 6])
        page.change { $0.bars[1].voices[0].events[3] = chord }
        page.text("1", PrintedPage.x(1, 1440), PrintedPage.over(1, 1)); page.text("3", PrintedPage.x(1, 1440), PrintedPage.over(1, 2.7))
        let read = try page.read()
        #expect(read.sheet.fingersInWords == ["right 1.1: 1", "right 1.2: 2", "right 1.3: 3", "right 1.4: 4", "right 2.4: 1 3"])
        #expect(read.doubts.map(\.words) == ["A finger number in bar 2, right hand is not clear."])
    }

    /// In many letters a 6 looks much like a 5 and an 8 like a 3. They are no fingers; each 5 and each 3 beside them is one.
    @Test(arguments: ["Helvetica", "Arial", "TimesNewRomanPSMT"]) func aSixIsNoFive(_ font: String) throws {
        let page = PrintedPage()
        for (place, digit) in [5, 4, 3, 5, 6, 3, 8, 5].enumerated() { page.text("\(digit)", PrintedPage.x(place / 4, place % 4 * 480), PrintedPage.over(place / 4, 1), font: font) }
        let read = try page.read().sheet
        #expect(read.fingersInWords == ["right 1.1: 5", "right 1.2: 4", "right 1.3: 3", "right 1.4: 5", "right 2.2: 3", "right 2.4: 5"])
    }

    /// A 5 that a slur goes through is found where figures are looked for a second time. The 6 beside it is none there, either.
    @Test func aFiveOnASlurBesideASix() throws {
        let page = PrintedPage(), x = PrintedPage.x(1, 960), y = PrintedPage.over(1, 4.1)
        for (place, digit) in [5, 4, 3, 5, 6, 4].enumerated() { page.text("\(digit)", PrintedPage.x(place / 4, place % 4 * 480), PrintedPage.over(place / 4, 1)) }
        page.text("5", x, y)
        page.stroke(stride(from: -1, through: 1, by: 0.05).map { (x + 60 * $0, y + 6 - 2 * PrintedPage.u * (1 - $0 * $0)) }, 2)
        let read = try page.read().sheet
        #expect(read.fingersInWords == ["right 1.1: 5", "right 1.2: 4", "right 1.3: 3", "right 1.4: 5", "right 2.2: 4", "right 2.3: 5"])
    }

    /// Two or three figures on a page are numbers of something else.
    @Test func aFewFiguresAreNoFingers() throws {
        let page = PrintedPage()
        for (beat, digit) in [1, 2, 3].enumerated() { page.text("\(digit)", PrintedPage.x(0, 480 * beat), PrintedPage.over(0, 1)) }
        let read = try page.read().sheet
        #expect(read.fingersInWords == [])
    }

    // MARK: Small notes

    /// A page with one small note before the second quarter of the right hand, so many half spaces over its lowest line.
    private func small(_ sign: UInt16, _ height: Int) -> PrintedPage {
        let page = PrintedPage(), x = PrintedPage.x(0, 480) - 2.4 * PrintedPage.u, y = PrintedPage.y(0, 0, height)
        page.sign(sign, x - 0.4 * PrintedPage.u, y)
        var small = Sheet.Event(pitches: [Sheet.Pitch(step: Sheet.Clef.treble.low + height, alter: 0)], length: Sheet.Length(type: 8), isGrace: true)
        small.spot = CGPoint(x: x, y: y)
        page.change { $0.bars[0].voices[0].events.insert(small, at: 1) }
        return page
    }

    /// The stroke across its stem makes it a short one.
    @Test(arguments: [(UInt16(0xE560), ["right 1.2: slash"]), (UInt16(0xE562), [])], [0.75, 1, 2]) func theStrokeOfASmallNote(_ note: (sign: UInt16, marks: [String]), _ size: Double) throws {
        let read = try small(note.sign, 9).read(size: size)
        #expect(read.sheet.marksInWords == note.marks)
        #expect(read.unclear.isEmpty)
    }

    /// The short curve to its main note is known already.
    @Test func itsOwnCurveIsNoSlur() throws {
        let page = small(0xE560, 9), u = PrintedPage.u, y = PrintedPage.y(0, 0, 9) + 0.9 * u
        page.slur((PrintedPage.x(0, 480) - 2.4 * u, y), (PrintedPage.x(0, 480), y), high: -0.7)
        let read = try page.read().sheet
        #expect(read.slursInWords == [])
    }

    /// Among the lines of the staff the picture does not show it: the page asks about this note, and until then it has the stroke, as most have.
    @Test func aStrokeThatIsNotClear() throws {
        let read = try small(0xE560, 5).read()
        #expect(read.sheet.marksInWords == ["right 1.2: slash"])
        #expect(read.unclear == [Sheet.Place(bar: 0, voice: 0, event: 1)])
    }

    /// The picture ends right over its head, and its stem goes out of it: the page is read all the same, and no note is changed.
    @Test func aSmallNoteAtTheEdgeOfThePicture() throws {
        let page = small(0xE560, 9), whole = page.picture(), cut = Int(PrintedPage.y(0, 0, 9) - 1.5 * PrintedPage.u), picture = try #require(whole.cropping(to: CGRect(x: 0, y: cut, width: whole.width, height: whole.height - cut)))
        page.change { sheet in
            for bar in sheet.bars.indices { for voice in sheet.bars[bar].voices.indices { for event in sheet.bars[bar].voices[voice].events.indices { sheet.bars[bar].voices[voice].events[event].spot!.y -= Double(cut) } } }
        }
        let read = ScanSigns.added(to: page.sheet, ink: try #require(ScanInk(picture)), picture: picture)
        #expect(read.sheet.bars.map(\.notes) == page.sheet.bars.map(\.notes))
        #expect(read.said[0].contains("2 staves"))
    }

    // MARK: Ornaments

    /// The reader takes each of them for the same one.
    @Test(arguments: [(UInt16(0xE566), "trill-mark"), (0xE56D, "mordent"), (0xE56C, "inverted-mordent"), (0xE567, "turn"), (0xE568, "inverted-turn")]) func anOrnamentOverItsNote(_ sign: UInt16, _ name: String) throws {
        let page = PrintedPage()
        page.sign(sign, PrintedPage.x(0, 480) - 1.1 * PrintedPage.u, PrintedPage.over(0, 1.2))
        page.change { $0.bars[0].voices[0].events[1].marks = ["mordent"] }
        let read = try page.read().sheet
        #expect(read.marksInWords == ["right 1.2: \(name)"])
    }

    /// The reader put it to the note beside it.
    @Test func anOrnamentGoesToTheNoteUnderIt() throws {
        let page = PrintedPage()
        page.sign(0xE566, PrintedPage.x(0, 960) - 1.1 * PrintedPage.u, PrintedPage.over(0, 1.2))
        page.change { $0.bars[0].voices[0].events[1].marks = ["mordent"] }
        let read = try page.read().sheet
        #expect(read.marksInWords == ["right 1.3: trill-mark"])
    }

    /// A head over the notes that the reader left out is no ornament: the turn that it saw at this note, or at the one beside it, does not become another sign.
    @Test(arguments: [0, 1], [9, 10]) func aHeadIsNoOrnament(_ event: Int, _ height: Int) throws {
        let page = PrintedPage()
        _ = page.note(0, 0, 480, [height], length: Sheet.Length(type: 2))
        page.change { $0.bars[0].voices[0].events[event].marks = ["turn"] }
        let read = try page.read().sheet
        #expect(read.marksInWords == ["right 1.\(event + 1): turn"])
    }

    /// Between two notes it comes after the first one.
    @Test func aTurnAfterItsNote() throws {
        let page = PrintedPage()
        page.sign(0xE567, PrintedPage.x(0, 720) - 1.1 * PrintedPage.u, PrintedPage.over(0, 1.2))
        let read = try page.read().sheet
        #expect(read.marksInWords == ["right 1.2: delayed-turn"])
    }

    // MARK: Words

    @Test func wordsStandWhereTheyBegin() throws {
        let page = PrintedPage()
        page.text("cresc.", PrintedPage.x(0, 480), PrintedPage.top(0, 0) + 8 * PrintedPage.u, font: "TimesNewRomanPS-ItalicMT", size: 26)
        page.text("dolce", PrintedPage.x(1, 0), PrintedPage.over(1, 2), font: "TimesNewRomanPS-ItalicMT", size: 26)
        page.text("legato", PrintedPage.x(1, 960), PrintedPage.under(1, 3), font: "TimesNewRomanPS-ItalicMT", size: 26)
        let read = try page.read().sheet
        #expect(read.signsInWords == ["cresc. right 1.2", "dolce right 2.1", "legato left 2.3"])
        #expect(read.bars.flatMap { $0.signs ?? [] }.map(\.isAbove) == [nil, true, false])
    }

    /// Over the first bar a word for the speed is the speed, "D.C. al Fine" a jump. The heading, the number of the work and the sign of the pedal are none of these, and loudness is the reader's.
    @Test(arguments: [("Andante", 60.0, 2.0, "tempo"), ("D.C. al Fine", 860, 2, "jump"), ("Nocturne", 500, 8, nil), ("Op. 9", 500, 2, nil), ("mf", 500, 2, nil)] as [(String, Double, Double, String?)])
    func whatAWordIs(_ text: String, _ x: Double, _ over: Double, _ name: String?) throws {
        let page = PrintedPage()
        page.text(text, x, PrintedPage.over(0, over), font: "TimesNewRomanPSMT", size: 26)
        let read = try page.read().sheet
        #expect(read.bars.flatMap { $0.signs ?? [] }.map(\.name) == (name.map { [$0] } ?? []))
    }

    /// Read already, it does not come twice.
    @Test func aWordThatIsThere() throws {
        let page = PrintedPage()
        page.text("dolce", PrintedPage.x(1, 0), PrintedPage.over(1, 2), font: "TimesNewRomanPS-ItalicMT", size: 26)
        page.change { $0.bars[1].signs = [Sheet.Sign(name: "words", staff: 0, tick: 0, text: "dolce")] }
        let read = try page.read().sheet
        #expect(read.signsInWords == ["dolce right 2.1"])
    }

    /// Letters that touch make one wide spot with many strokes side by side: it is read as a word.
    @Test func lettersThatTouchAreRead() throws {
        let page = PrintedPage(), y = PrintedPage.over(0, 3)
        page.text("minimum", 250, y, font: "TimesNewRomanPS-BoldMT", size: 30)
        page.stroke([(252, y), (360, y)], 4)
        #expect(try page.read().said.contains("1 places read for words"))
    }

    /// Letters that touch make one wide spot with many strokes side by side. A frame is as wide and has two: nothing is read there.
    @Test func aFrameIsNoWord() throws {
        let page = PrintedPage(), (left, right, top, bottom) = (250.0, 322.0, PrintedPage.over(0, 3), PrintedPage.over(0, 3) + 14)
        page.stroke([(left - 2.5, top), (right, top), (right, bottom), (left, bottom), (left, top)], 5)
        let read = try page.read()
        #expect(read.said.contains("0 places read for words"))
        #expect(read.sheet.signsInWords == [])
    }

    // MARK: Notes that were left out

    /// The bar did not add up, so the reader's note had been made longer: the head between goes in, half as long.
    @Test func aNoteThatWasLeftOutIsPutIn() throws {
        let page = PrintedPage()
        page.change { sheet in
            sheet.bars[0].voices[0].events.remove(at: 1)
            sheet.bars[0].voices[0].events[0].length = Sheet.Length(type: 2)
            sheet.bars[0].isRepaired = true
        }
        let read = try page.read().sheet, notes = read.bars[0].voices[0].events
        #expect(notes.map(\.length.type) == [4, 4, 4, 4])
        #expect(notes.map { $0.pitches[0].key } == [72, 74, 76, 74])
        #expect(read.bars[0].repair == "D was read from the picture by itself")
    }

    /// Without a head between, the note is a long one.
    @Test func whereNoneWasLeftOut() throws {
        let page = PrintedPage(right: [[5, nil, 7, 6], [7, 6, 5, 6]])
        page.change { ($0.bars[0].voices[0].events[0].length, $0.bars[0].isRepaired) = (Sheet.Length(type: 2), true) }
        let read = try page.read().sheet
        #expect(read == page.sheet)
    }

    // MARK: How the picture lies

    /// So many quarter turns to the right until the clefs stand at the left.
    @Test(arguments: [0, 1, 2, 3]) func aPageOnItsSide(_ turns: Int) throws {
        let page = PrintedPage(right: [[5, 6, 7, 6], [7, 6, 5, 6], [5, 6, 7, 6], [7, 6, 5, 6]], left: [[2, 3, 2, 1], [1, 2, 3, 2], [2, 3, 2, 1], [1, 2, 3, 2]])
        let needed = ScanTurn.needed(try #require(ScanTurn.turned(page.picture(), turns)))
        #expect(needed.turns == (4 - turns) % 4 && needed.look.staves == 4 && needed.look.clefs == 4)
    }
}
