import CoreGraphics
import Foundation
import Testing

/// What is read from photos and PDFs of music, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
/// Wikipedia: en.wikipedia.org, by the name of the page. SMuFL: https://w3c-cg.github.io/smufl/latest/tables. MusicXML: https://www.w3.org/2021/06/musicxml40.
@MainActor struct TaughtPhotoTests {
    init() { begin() }

    /// What the reader of pictures writes: each note with its place in the picture. `beams`: the notes of the right hand that hang together, in each bar; `more`: what else it writes at one of them, by bar and note.
    private func file(_ sheet: Sheet, time: String = "4/4", beams: [ClosedRange<Int>] = [], more: [[Int]: String] = [:]) -> Data {
        let types = [2: "half", 4: "quarter", 8: "eighth"], metre = time.split(separator: "/")
        func note(_ event: Sheet.Event, _ bar: Int, _ staff: Int, _ place: Int) -> String {
            let pitch = event.pitches[0], spot = event.spot.map { " comment=\"imgpos:\(Int($0.x)),\(Int($0.y))\"" } ?? "", beam = staff == 0 ? beams.first { $0.contains(place) } : nil
            var out = "<note\(spot)><pitch><step>\(Music.letters[pitch.step % 7])</step><alter>\(pitch.alter)</alter><octave>\(pitch.step / 7)</octave></pitch>"
            out += "<duration>\(Int(event.length.ticks))</duration><voice>\(staff + 1)</voice><type>\(types[event.length.type]!)</type>"
            if event.length.dots > 0 { out += "<dot/>" }
            out += "<staff>\(staff + 1)</staff>"
            if let beam { out += "<beam number=\"1\">\(place == beam.lowerBound ? "begin" : place == beam.upperBound ? "end" : "continue")</beam>" }
            return out + (staff == 0 ? more[[bar, place]] ?? "" : "") + "</note>"
        }
        let head = "<attributes><divisions>480</divisions><key><fifths>0</fifths></key><time><beats>\(metre[0])</beats><beat-type>\(metre[1])</beat-type></time><staves>2</staves><clef number=\"1\"><sign>G</sign><line>2</line></clef><clef number=\"2\"><sign>F</sign><line>4</line></clef></attributes>"
        let bars = sheet.bars.enumerated().map { bar, own in
            let hands = own.voices.prefix(2).enumerated().map { staff, voice in voice.events.enumerated().map { note($0.element, bar, staff, $0.offset) }.joined() }
            return "<measure number=\"\(bar + 1)\">\(bar == 0 ? head : "")\(hands[0])<backup><duration>\(own.voices[0].events.reduce(0) { $0 + Int($1.length.ticks) })</duration></backup>\(hands[1])</measure>"
        }
        return Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"3.1\"><part-list><score-part id=\"P1\"><part-name>Piano</part-name></score-part></part-list><part id=\"P1\">\(bars.joined())</part></score-partwise>".utf8)
    }
    private func keys(_ sheet: Sheet, _ bar: Int, _ voice: Int = 0) -> [Int] { sheet.bars[bar].voices[voice].events.flatMap { $0.pitches.map(\.key) } }

    // MARK: A note that the reader left out

    /// The bar without its second note, as the reader gives it: the first one was made longer.
    private func leaveOut(_ sheet: inout Sheet, _ voice: Int, _ event: Int) {
        sheet.bars[0].voices[voice].events.remove(at: event)
        sheet.bars[0].voices[voice].events[event - 1].length = Sheet.Length(type: 2)
        sheet.bars[0].isRepaired = true
    }

    /// MuseScore's handbook, Octave lines: 8va is "Play one octave above written pitch". A head in the third space of the treble clef is C5, under the line C6, key 84.
    @Test func aNoteUnderAnOctaveLine() throws {
        let page = PrintedPage(right: [[6, 5, 7, 6], [7, 6, 5, 6]])
        page.change { sheet in
            for event in 0..<4 { sheet.bars[0].voices[0].events[event].pitches[0].step += 7 }
            sheet.bars[0].octaves = [Sheet.Octaves(staff: 0, to: nil, up: 1)]
            leaveOut(&sheet, 0, 1)
        }
        #expect(keys(try page.read().sheet, 0) == [86, 84, 88, 86])
    }

    /// Wikipedia, Clef: a clef holds from where it stands. The left hand has the treble clef, and the bass clef only before its last note: a head on the middle line before that is B4, key 71.
    @Test func aNoteBeforeAChangeOfClef() throws {
        let page = PrintedPage(left: [[2, 4, 2, 1], [1, 2, 3, 2]])
        page.change { sheet in
            sheet.bars[0].clefs = [Sheet.Clef(staff: 1, tick: 0, sign: "G", line: 2), Sheet.Clef(staff: 1, tick: 1440, sign: "F", line: 4)]
            for event in 0..<3 { sheet.bars[0].voices[1].events[event].pitches[0].step += 12 }
            leaveOut(&sheet, 1, 1)
        }
        #expect(keys(try page.read().sheet, 0, 1) == [67, 71, 67, 45])
    }

    /// Wikipedia, Accidental: it applies "to subsequent notes on the same staff position for the remainder of the measure", so also to those of another voice. C♯5 stands in the second voice, and the note left out is on its line: key 73.
    @Test func aNoteAfterASharpInAnotherVoice() throws {
        let page = PrintedPage(right: [[8, 7, 5, 6], [7, 6, 5, 6]])
        var low = page.note(0, 0, 0, [5])
        low.pitches[0].alter = 1
        page.change { sheet in
            sheet.bars[0].voices.append(Sheet.Voice(staff: 0, events: [low]))
            leaveOut(&sheet, 0, 2)
        }
        #expect(keys(try page.read().sheet, 0) == [77, 76, 73, 74])
    }

    // MARK: Signs that go on through the bar

    /// Wikipedia, Accidental, as above. The page has the bass clef from bar 2 on and D3 G♯2 G2 C3 with one sharp; the reader missed the clef. Both G are G♯2, key 44.
    @Test func aSharpUnderAClefThatWasMissed() throws {
        let page = PrintedPage(right: [[5, 6, 7, 6], [4, 0, 0, 3]])
        page.sign(0xE062, 602, PrintedPage.top(0, 0) + PrintedPage.u, size: 0.75)
        page.sign(0xE262, PrintedPage.x(1, 480) - 1.8 * PrintedPage.u, PrintedPage.y(1, 0, 0))
        page.change { for event in 1...2 { $0.bars[1].voices[0].events[event].pitches[0].alter = 1 } }
        let (sheet, changes, _) = ScanRepair.plain(page.sheet, file: file(page.sheet, more: [[1, 1]: "<accidental>sharp</accidental>"]), picture: page.picture())
        #expect(changes.map(\.words) == ["Bass clef from bar 2 on, right hand."])
        #expect(keys(sheet, 1) == [50, 44, 44, 48])
    }

    /// Wikipedia, Accidental: it holds "unless explicitly changed by another accidental", and "An F double sharp is a whole step above an F". The page has F𝄪4 F♮4 F4 A4: keys 67 65 65 69.
    /// The reader takes the double sharp for a natural, and then it writes none before the second note, as nothing changed for it, or it writes that one.
    @Test(arguments: [false, true]) func aNaturalEndsADoubleSharp(_ isWritten: Bool) throws {
        let page = PrintedPage(right: [[1, 1, 1, 3], [7, 6, 5, 6]]), u = PrintedPage.u
        page.sign(0xE263, PrintedPage.x(0, 0) - 1.8 * u, PrintedPage.y(0, 0, 1))
        page.sign(0xE261, PrintedPage.x(0, 480) - 1.8 * u, PrintedPage.y(0, 0, 1))
        let (sheet, changes, _) = ScanRepair.plain(page.sheet, file: file(page.sheet, more: isWritten ? [[0, 1]: "<accidental>natural</accidental>"] : [:]), picture: page.picture())
        #expect(changes.map(\.words) == ["Double sharp before F in bar 1, right hand."])
        #expect(keys(sheet, 0) == [67, 65, 65, 69])
    }

    /// The same page with the double sharp alone: it goes on to the third note, and not to the next bar.
    @Test func aDoubleSharpGoesOnThroughItsBar() throws {
        let page = PrintedPage(right: [[1, 1, 1, 3], [1, 6, 5, 6]])
        page.sign(0xE263, PrintedPage.x(0, 0) - 1.8 * PrintedPage.u, PrintedPage.y(0, 0, 1))
        let sheet = ScanRepair.plain(page.sheet, file: file(page.sheet), picture: page.picture()).sheet
        #expect(keys(sheet, 0) == [67, 67, 67, 69] && keys(sheet, 1)[0] == 65)
    }

    /// A flat that is not on the page was not there for the next note on that line, either: made, the doubt gives B4 B4 B4 D5, keys 71 71 71 74.
    @Test func aFlatThatIsNotThereHoldsForNone() throws {
        let page = PrintedPage(right: [[4, 4, 4, 6], [7, 6, 5, 6]])
        page.sign(0xE261, PrintedPage.x(0, 960) - 1.8 * PrintedPage.u, PrintedPage.y(0, 0, 4))
        page.change { for event in 0...1 { $0.bars[0].voices[0].events[event].pitches[0].alter = -1 } }
        let out = ScanRepair.plain(page.sheet, file: file(page.sheet, more: [[0, 0]: "<accidental>flat</accidental>", [0, 2]: "<accidental>natural</accidental>"]), picture: page.picture())
        let doubt = try #require(out.doubts.first)
        #expect(doubt.words == "No flat to be seen before B in bar 1, right hand. It may be a finger number.")
        #expect(keys(out.sheet, 0) == [70, 70, 71, 74] && keys(doubt.made(in: out.sheet), 0) == [71, 71, 71, 74])
    }

    // MARK: Turns

    /// The reader writes every turn as an inverted one. Wikipedia, Ornament: an inverted turn is shown "by putting a short vertical line through the normal turn sign, though sometimes the sign itself is turned upside down".
    /// Both stay what they are; the plain sign is a turn, and where there is no sign the page tells only what was looked for.
    @Test(arguments: [(UInt16(0xE569), [], ["right 1.2: inverted-turn"]), (0xE568, [], ["right 1.2: inverted-turn"]), (0xE567, ["Turn in bar 1, right hand."], ["right 1.2: turn"]),
                      (nil, ["No turn is seen in bar 1, right hand. It may be a finger number."], [])] as [(UInt16?, [String], [String])])
    func anInvertedTurn(_ sign: UInt16?, _ words: [String], _ marks: [String]) throws {
        let page = PrintedPage()
        if let sign { page.sign(sign, PrintedPage.x(0, 480) - 1.1 * PrintedPage.u, PrintedPage.over(0, 1.2)) }
        page.change { $0.bars[0].voices[0].events[1].marks = ["inverted-turn"] }
        let picture = page.picture(), out = ScanRepair.plain(page.sheet, file: file(page.sheet, more: [[0, 1]: "<notations><ornaments><inverted-turn/></ornaments></notations>"]), picture: picture)
        #expect(out.changes.map(\.words) == words)
        #expect(out.sheet.marksInWords == marks)
        #expect(ScanSigns.added(to: out.sheet, ink: try #require(ScanInk(picture)), picture: picture).sheet.marksInWords == marks)
    }

    /// The reader missed it, or took it for a mordent.
    @Test(arguments: [[], ["mordent"]] as [Set<String>]) func aTurnWithAStrokeThatWasMissed(_ read: Set<String>) throws {
        let page = PrintedPage()
        page.sign(0xE569, PrintedPage.x(0, 480) - 1.1 * PrintedPage.u, PrintedPage.over(0, 1.2))
        page.change { $0.bars[0].voices[0].events[1].marks = read }
        #expect(try page.read().sheet.marksInWords == ["right 1.2: inverted-turn"])
    }

    // MARK: The names of notes

    /// Wikipedia, Accidental: "An F double sharp is a whole step above an F", with a sign of its own, as the double flat has.
    @Test(arguments: [(38, 2, "F𝄪"), (38, 1, "F♯"), (38, 0, "F"), (41, -1, "B♭"), (41, -2, "B𝄫")]) func aNoteWithItsSign(_ step: Int, _ alter: Int, _ name: String) {
        #expect(Sheet.Event(pitches: [Sheet.Pitch(step: step, alter: alter)]).name == name)
    }

    // MARK: Several pages

    /// What the reader finds on each page, and what it was not sure of.
    private func read(_ pages: [(sheet: Sheet, doubts: [ScanRepair.Change])]) async throws -> PhotoReader.Reading {
        Scores.none()
        nonisolated(unsafe) let pages = pages
        PhotoReader.reader = { _, page, _, _ in
            var sheet = pages[page - 1].sheet
            let fixes = ScanFixes([], pages[page - 1].doubts, in: &sheet)
            return (sheet, fixes, [], "")
        }
        return try await PhotoReader.read(pages.count, from: "a test", knows: false, progress: { _, _ in true }) { _ in Scores.picture() }
    }

    /// Wikipedia, Relative key: "The last note/chord also tends to be the tonic", and the last one stands on the last page. Without sharps and flats that is C major or A minor.
    @Test(arguments: [("A2:1", "C3:1", false), ("C3:1", "A2:1", true)]) func theKeyIsThatOfTheLastPage(_ first: String, _ last: String, _ isMinor: Bool) async throws {
        var pages = [first, last].map { (sheet: sheet([(0, "E5:2 D5:2 | E5:1"), (1, "G2:1 | \($0)")]), doubts: [ScanRepair.Change]()) }
        // So the reader gives the first page alone.
        pages[0].sheet.isMinor = !isMinor
        #expect(try await read(pages).sheet.isMinor == isMinor)
    }

    /// Open Music Theory, Compound Meter: 6/8 and 3/4 are as long and have other beats. A time signature stands at the beginning and holds until another one comes: a page without one goes on in the metre before it, where the reader writes quarters.
    /// One that is not as long is another one.
    @Test(arguments: [("6/8", "3/4", false, "6/8", ["The time signature of bar 2 is taken from the page before: 6/8. 3/4 is as long. Please compare."]), ("6/8", "6/8", true, "6/8", []), ("2/2", "4/4", false, "2/2", []),
                      ("3/4", "4/4", false, "4/4", []), ("3/4", "6/8", true, "6/8", ["The time signature of bar 2 is taken from the notes: 6/8. 3/4 is as long. Please compare."])])
    func aPageGoesOnInTheMetreBeforeIt(_ first: String, _ second: String, _ isByNotes: Bool, _ metre: String, _ words: [String]) async throws {
        func page(_ name: String) -> Sheet {
            let own = name.split(separator: "/").map { Int($0)! }
            return sheet([(0, own == [3, 4] || own == [6, 8] ? "C5:2." : "C5:1")], time: (own[0], own[1]))
        }
        let next = page(second), out = try await read([(page(first), []), (next, isByNotes ? [ScanRepair.metre(next.time(at: 0), at: 0, from: "notes")] : [])])
        #expect([0, 1].map { out.sheet.time(at: $0).name } == [first, metre])
        #expect(out.fixes.items.map(\.change.words) == words)
    }

    // MARK: The metre

    private static let threes = ("C5:8 D5:8 E5:8 F5:8 E5:8 D5:8 | E5:8 F5:8 G5:8 F5:8 E5:8 D5:8", "C3:4. G3:4. | C3:4. G3:4."), twos = (threes.0, "C3:2. | G3:2.")

    /// Open Music Theory, Compound Meter: in a compound metre each beat divides into three, in a simple one into two. Two beams of three eighths are 6/8, three of two are 3/4, though both bars are as long. Where the metre is not the one that was read the page tells it, and names the other one.
    @Test(arguments: [("4/4", ("C5:4 D5:4 E5:4 | F5:2.", "C3:2. | G3:2."), [], "3/4", ["The time signature of bar 1 is taken from the notes: 3/4. 6/8 is as long. Please compare."]),
                      ("3/4", threes, [0...2, 3...5], "6/8", ["The time signature of bar 1 is taken from the notes: 6/8. 3/4 is as long. Please compare."]),
                      ("4/4", threes, [0...2, 3...5], "6/8", ["The time signature of bar 1 is taken from the notes: 6/8. 3/4 is as long. Please compare."]),
                      ("3/4", twos, [0...1, 2...3, 4...5], "3/4", []), ("6/8", threes, [0...2, 3...5], "6/8", []),
                      ("4/4", ("C5:4 D5:4 | F5:2", "C3:2 | G3:2"), [], "2/4", ["The time signature of bar 1 is taken from the notes: 2/4. Please compare."])] as [(String, (String, String), [ClosedRange<Int>], String, [String])])
    func theMetreByTheNotes(_ read: String, _ notes: (String, String), _ beams: [ClosedRange<Int>], _ metre: String, _ words: [String]) throws {
        let data = file(sheet([(0, notes.0), (1, notes.1)]), time: read, beams: beams)
        var own = try Sheet(file: data)
        own.repairRhythm(data)
        #expect([0, 1].map { own.time(at: $0).name } == [metre, metre] && own.bars[1].time == nil)
        #expect(ScanRepair.plain(own, file: data, picture: PrintedPage().picture()).doubts.map(\.words) == words)
    }

    /// A file whose times go below the beginning of the bar says nothing of the beats, and the metre stays as it was read.
    @Test func aFileWithTimesBelowZero() throws {
        let own = sheet([(0, Self.threes.0), (1, Self.threes.1)], time: (3, 4)), text = String(decoding: file(own, time: "3/4"), as: UTF8.self)
        var new = own
        new.repairRhythm(Data(text.replacingOccurrences(of: "<backup><duration>1440", with: "<backup><duration>9999").utf8))
        #expect(text.contains("<backup><duration>1440") && new.time(at: 0).name == "3/4")
    }

    // MARK: Words

    /// Wikipedia, Glossary of music terminology, has marcato, tenuto, agitato, tranquillo; they are Italian words, which end in -a, -e or -i with other nouns: "melodia marcata", "note tenute". What is no such ending was misread.
    @Test(arguments: [("marcata", "marcata"), ("Agitata", "Agitata"), ("tenute", "tenute"), ("staccati", "staccati"), ("tranqullla", "tranquilla"), ("marcafo", "marcato"), ("crescende", "crescendo"), ("dolcisslmo", "dolcissimo"), ("marcato", "marcato")])
    func aWordKeepsItsEnding(_ read: String, _ word: String) { #expect(ScanSigns.spelled(read) == word) }

    // MARK: Signs in a PDF

    /// SMuFL, Articulation and Common ornaments: the code of each sign and its name. Their names in MusicXML: "strong-accent" for marcato, "detached-legato" for a line with a dot, "spiccato" for "a stroke articulation, as opposed to a dot or a wedge".
    /// Signs that are two in one are both. The sign of a tie into nothing, E4BA, is none of them.
    @Test(arguments: [(0xE4A0, "accent"), (0xE4A3, "staccato"), (0xE4A4, "tenuto"), (0xE4A7, "staccatissimo"), (0xE4A8, "staccatissimo"), (0xE4A9, "staccatissimo"), (0xE4AA, "spiccato"), (0xE4AB, "spiccato"), (0xE4AC, "strong-accent"), (0xE4AD, "strong-accent"),
                      (0xE4AE, "strong-accent staccato"), (0xE4B0, "accent staccato"), (0xE4B3, "detached-legato"), (0xE4B4, "accent tenuto"), (0xE4B6, "stress"), (0xE4B8, "unstress"), (0xE4BA, nil), (0xE4BD, "strong-accent tenuto"),
                      (0xE566, "trill-mark"), (0xE567, "turn"), (0xE568, "inverted-turn"), (0xE569, "inverted-turn"), (0xE56C, "inverted-mordent"), (0xE56D, "mordent")] as [(UInt32, String?)])
    func aSignOfTheCommonTable(_ code: UInt32, _ name: String?) throws {
        #expect(EngravedSign(font: "Leland", text: String(try #require(Unicode.Scalar(code))), name: nil) == name.map { .mark($0) } ?? .other)
    }

    /// Finale's manual, Maestro: "ALT+0217 Trill", code D9; the codes of Maestro, Petrucci and Opus in https://github.com/openmusx/smufl-mapping: 76 marcato below, 27 and AE staccatissimo; in the first two F8 and 3C a line with a dot, F9 an accent with one, AC a marcato with one.
    /// A program on a Mac writes the letter that this code has there: Ÿ for D9.
    @Test(arguments: [("\u{F0D9}", "trill-mark"), ("Ÿ", "trill-mark"), ("v", "strong-accent"), ("'", "staccatissimo"), ("\u{F0AE}", "staccatissimo"), ("\u{F0F8}", "detached-legato"), ("<", "detached-legato"), ("\u{F0F9}", "accent staccato"), ("\u{F0AC}", "strong-accent staccato"),
                      ("T", "turn"), ("m", "inverted-mordent"), ("M", "mordent")])
    func aSignOfAnOlderFont(_ text: String, _ name: String) { #expect(EngravedSign(font: "Maestro", text: text, name: nil) == .mark(name)) }

    /// LilyPond names its signs itself (mf/feta-scripts.mf): "reverse turn", "slashed turn", "marcato up", "staccatissimo/martellato down", "portato/tenuto with staccato".
    @Test(arguments: [("reverseturn", "inverted-turn"), ("slashturn", "inverted-turn"), ("turn", "turn"), ("umarcato", "strong-accent"), ("dmarcato", "strong-accent"), ("ustaccatissimo", "staccatissimo"), ("dstaccatissimo", "staccatissimo"),
                      ("uportato", "detached-legato"), ("dportato", "detached-legato")])
    func aSignOfLilyPond(_ sign: String, _ name: String) { #expect(EngravedSign(font: "Emmentaler-20", text: "x", name: "scripts.\(sign)") == .mark(name)) }

    /// SMuFL, Articulation: E4B0 is "Accent-staccato above". The note under it has both.
    @Test func oneSignForTwo() throws {
        var drawing = EngravedTests.Drawing(time: 1)
        drawing.note(120, 0, 5); drawing.note(120, 1, 4)
        drawing.sign(try #require(EngravedSign(font: "Leland", text: "\u{E4B0}", name: nil)), 120, 0, -3)
        #expect(drawing.system.bars[0].voices.first { $0.staff == 0 }?.events.first?.marks == ["accent", "staccato"])
    }

    // MARK: Five and seven in the time of a dotted beat

    /// Wikipedia, Tuplet: a quintuplet is five in the time of four "or, as a division of a dotted note in compound time, three"; five eighths last "a half note (or, in 3/8 or compound meters such as 6/8, 9/8, etc. time, a dotted quarter note)"; seven are 7 for 4, "or in compound meter 7 for 6".
    /// Five sixteenths that fill a dotted quarter, which holds six, are 5 for 6. With the number over the beam and without it; a dotted quarter stands after them, and under them one for each half of the bar.
    @Test(arguments: [(5, 1, true, 3), (5, 2, true, 6), (7, 2, true, 6), (5, 1, false, 3), (5, 2, false, 6), (7, 2, false, 6)]) func aGroupInSixEight(_ count: Int, _ beams: Int, _ isNumbered: Bool, _ normal: Int) {
        let system = group(count, beams, isNumbered, [6, 8]), events = system.bars[0].voices.first { $0.staff == 0 }?.events ?? []
        #expect(events.prefix(count).map { [$0.length.actual, $0.length.normal] } == Array(repeating: [count, normal], count: count) && events.count == count + 1)
        #expect(EngravedPage.ticks(system.bars[0]) == 1440 && system.doubts.isEmpty)
    }
    /// The same source: in 2/4 they last a half note, five in the time of four.
    @Test func aGroupInTwoFour() {
        let system = group(5, 1, true, [2, 4]), events = system.bars[0].voices.first { $0.staff == 0 }?.events ?? []
        #expect(events.map { [$0.length.actual, $0.length.normal] } == Array(repeating: [5, 4], count: 5) && EngravedPage.ticks(system.bars[0]) == 960 && system.doubts.isEmpty)
    }
    private func group(_ count: Int, _ beams: Int, _ isNumbered: Bool, _ time: [Int]) -> EngravedPage.System {
        var drawing = EngravedTests.Drawing(time: nil)
        for staff in 0...1 { for (digit, place) in zip(time, [2, 6]) { drawing.sign(.digit(digit), 85, staff, place) } }
        let last = 120 + 24 * Double(count - 1)
        for note in 0..<count { drawing.note(120 + 24 * Double(note), 0, 5) }
        for level in 0..<beams { drawing.beam(125.9, last + 5.9, 0, 5, level) }
        if isNumbered { drawing.ink.glyphs.append(EngravedInk.Glyph(font: "Leland", text: String(Unicode.Scalar(0xE880 + UInt32(count))!), name: nil, code: 0, at: CGPoint(x: (120 + last) / 2, y: drawing.y(0, 5) - 21.5), size: 20, width: 6, sign: .other)) }
        if time[1] == 8 { for (x, staff) in [(last + 80, 0), (120, 1), (last + 80, 1)] { drawing.note(x, staff, staff == 0 ? 5 : 4, dots: 1) } } else { drawing.note(120, 1, 4, 2) }
        return drawing.system
    }
}
