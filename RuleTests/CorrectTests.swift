import Foundation
import Testing

/// What the buttons of the note editor do to a page that was read with faults: from the choice of the notes to what stands there, and away again.
@MainActor struct CorrectTests {
    init() { begin() }

    typealias Spot = Engraving.Spot
    /// Bar 5 is too short: its eighths were read as a part of a triplet. Bars 1 and 9 have small notes without a stroke.
    private var page = sheet([(0, "E5:4 D5:8g C5:4 G4:2 | E5:4 C5:4 D5:4 D5:4 | F5:8 E5:8 D5:4 C5:2 | A4:8 B4:8 C5:8 D5:8 B4:2 | G5:2 C5:8t D5:8t E5:8 F5:8 | C5:2 D5:4 E5:4 | D5:4 E5:4 F5:4 E5:4 | C5:2. G4:4 | E5:4 F5:8g E5:4 D5:4 C5:4 | C5:1"),
                              (1, "C3:2 E3:2 | G3:1 | C3:1 | G2:1 | C3:1 | A2:1 | G2:1 | C3:1 | C3+G3+E4:1 | C3+E3+G3:1")])

    /// The note with this number in its bar, as the page names it.
    private func at(_ bar: Int, _ number: Int, left: Bool = false) -> Pick { Pick([Spot(bar: bar - 1, voice: left ? 1 : 0, event: number - 1, pitch: 0)]) }
    /// From one note to another, as a finger draws or as two taps say it.
    private func from(_ bar: Int, _ number: Int, to last: Int, _ end: Int, left: Bool = false) -> Pick { page.choice(from: at(bar, number, left: left).notes.first!, to: at(last, end, left: left).notes.first!) }
    private func bars(_ first: Int, _ last: Int? = nil, hand: Int = 2) -> Pick { Pick(bars: first - 1..<(last ?? first), hand: hand) }
    /// What stands there, by the names on the page.
    private func here(_ choice: Pick) -> [String] { page.standing(choice).map(\.name) }
    private mutating func take(_ name: String, of choice: Pick) throws { page.take(away: try #require(page.standing(choice).first { $0.name == name }), of: choice) }
    /// The one line of the log names what came, and by the way back what went.
    private func told(from old: Sheet, _ words: String...) {
        let there = page.told(from: old), back = old.told(from: page)
        for text in words { #expect(there.contains(text), "\(there)") }
        #expect([there, back].allSatisfy { line in ["→", "+ ", "- "].contains { line.contains($0) } }, "\(there) | \(back)")
    }

    // MARK: More notes

    /// An empty bar has a rest over all of it. What is put after it comes onto the page, and the bar is a quarter too long, as after a note.
    @MainActor @Test(arguments: [(4, 4, 1), (3, 4, 1), (6, 8, 1), (5, 4, 2)]) func aNoteAfterTheRestOfAnEmptyBar(beats: Int, unit: Int, rests: Int) throws {
        var empty = sheet([(0, "C5:1"), (1, "C3:1")])
        empty.bars = [Sheet.Bar()]
        empty.bars[0].time = Sheet.Time(beats: beats, unit: unit)
        #expect(empty.excess(0) == 0)
        let next = empty.insert(after: Spot(bar: 0, voice: 0, event: 0, pitch: nil))
        _ = empty.write([Sheet.Pitch(step: 35, alter: 0)], Sheet.Length(), at: next)
        #expect(next.event == rests && empty.excess(0) == 480)
        #expect(try empty.fitted.engraved(theEngraver).piece.notes.map(\.key).filter { $0 > 0 } == [72])
    }

    /// Behind a full bar a key writes the whole note, and the one after it stands in the next bar.
    @Test func whatIsWrittenBehindAFullBarStaysWhole() {
        var own = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C3:1 | C3:1")])
        let behind = own.insert(after: Spot(bar: 0, voice: 0, event: 3, pitch: nil)), next = own.write([Sheet.Pitch(step: 35, alter: 0)], Sheet.Length(type: 2), at: behind)
        let first = own.bars[0].voices[0].events.map { $0.pitches.map(\.key) }, last = own.bars[0].voices[0].events.last
        #expect(first == [[72], [74], [76], [77], [72]] && last?.length == Sheet.Length(type: 2) && last?.pitches[0].isTied == false)
        #expect(own.excess(0) == 960 && next == Spot(bar: 1, voice: 0, event: 0, pitch: nil) && own.bars[1].voices[0].events.count == 1)
    }

    /// A rest is silent: it has a fermata, and no other sign of a note.
    @Test func aRestTakesNoSignOfANote() throws {
        var own = sheet([(0, "r:4 D5:4 E5:4 F5:4")])
        let rest = Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil)]), old = own
        for id in ["tremolo-3", "accent", "trill-mark", "arpeggiate"] { #expect(throws: Pick.Refusal.self, "\(id)") { _ = try own.put(id, on: rest) } }
        #expect(own == old)
        _ = try own.put("fermata", on: rest)
        #expect(own.has("fermata", rest))
        // Together with a note the note alone has it.
        _ = try own.put("accent", on: Pick([Spot(bar: 0, voice: 0, event: 0, pitch: nil), Spot(bar: 0, voice: 0, event: 1, pitch: nil)]))
        #expect(own.bars[0].voices[0].events.map { $0.marks.contains("accent") } == [false, true, false, false])
        // Of a whole bar its notes have the fermata.
        var bar = old
        _ = try bar.put("fermata", on: Pick(bars: 0..<1, hand: 2))
        #expect(bar.bars[0].voices[0].events.map { $0.marks.contains("fermata") } == [false, true, true, true])
    }

    /// Whatever is pressed on the rest of an empty bar, or on what was put after it: the page is drawn again and the piece can be written.
    @MainActor @Test(arguments: [(4, 4), (6, 8), (5, 4)]) func everyButtonOnAnEmptyBarLeavesAPage(beats: Int, unit: Int) throws {
        var empty = sheet([(0, "C5:1"), (1, "C3:1")])
        empty.bars = [Sheet.Bar()] + empty.bars
        empty.bars[0].time = Sheet.Time(beats: beats, unit: unit)
        var added = empty
        let rest = Spot(bar: 0, voice: 0, event: 0, pitch: nil), next = added.insert(after: rest)
        typealias Way = (name: String, how: (inout Sheet, Spot) throws -> Void)
        var ways: [Way] = NoteSign.all.filter { $0.group != .words && !$0.id.contains(" ") }.map { sign in (sign.id, { _ = try $0.put(sign.id, on: Pick([$1])) }) }
        ways += [1, 2, 4, 8, 16].map { type in ("length \(type)", { _ = $0.write([], Sheet.Length(type: type), at: $1) }) }
        ways += [("note after it", { _ = $0.insert(after: $1) }), ("two notes after it", { sheet, spot in _ = sheet.insert(after: sheet.insert(after: spot)) }), ("later", { _ = try $0.shift(Pick([$1]), later: true) }), ("earlier", { _ = try $0.shift(Pick([$1]), later: false) }),
                 ("five", { _ = try $0.group(5, on: Pick([$1])) }), ("fit", { _ = $0.fit($1.bar) }), ("delete", { $0.delete($1) }), ("a key", { $0.set($1, keys: [72]) })]
        for (start, spot) in [(empty, rest), (added, rest), (added, next)] {
            for way in ways {
                var own = start
                // What the editor refuses, it says; the page stays as it was.
                do { try way.how(&own, spot) } catch is Pick.Refusal { continue }
                #expect(throws: Never.self, "\(way.name) at \(spot.event)") {
                    _ = try own.fitted.engraved(theEngraver, empty: true)
                    _ = try Sheet(file: own.fitted.file())
                }
            }
        }
    }

    // MARK: Slurs

    /// Two short ones that were read in place of it go with it.
    @Test mutating func aSlurFromBarToBarTakesThePlaceOfItsParts() throws {
        for part in [from(1, 1, to: 1, 2, left: true), from(1, 2, to: 2, 1, left: true)] { _ = try page.put("slur", on: part) }
        #expect(here(bars(1, 2, hand: 1)) == ["Slur C–E, bar 1", "Slur E–G, bars 1 to 2"])
        let old = page, whole = from(1, 1, to: 2, 1, left: true)
        _ = try page.put("slur", on: whole)
        #expect(here(whole) == ["Slur C–G, bars 1 to 2"] && page.has("slur", whole))
        told(from: old, "+ slur", "- slur")
    }

    /// Two that meet at one note have a name each, and each goes alone.
    @Test mutating func slursThatMeetGoOneByOne() throws {
        _ = try page.put("slur", on: from(5, 1, to: 6, 1))
        #expect(here(at(6, 1)) == ["Slur G–C, bars 5 to 6"])
        _ = try page.put("slur", on: from(6, 1, to: 8, 2))
        #expect(here(at(6, 1)) == ["Slur G–C, bars 5 to 6", "Slur C–G, bars 6 to 8"])
        #expect(here(at(7, 2)) == ["Slur C–G, bars 6 to 8"], "over a note between its ends")
        let old = page
        try take("Slur G–C, bars 5 to 6", of: at(6, 1))
        #expect(here(at(6, 1)) == ["Slur C–G, bars 6 to 8"])
        told(from: old, "- slur")
        try take("Slur C–G, bars 6 to 8", of: at(7, 2))
        #expect(here(bars(1, 10)).isEmpty)
    }

    /// Of one inside another the outer one goes alone.
    @Test mutating func theOuterSlurGoesAndTheInnerOneStays() throws {
        _ = try page.put("slur", on: from(6, 1, to: 8, 2))
        _ = try page.put("slur", on: from(7, 1, to: 7, 4))
        #expect(here(at(7, 2)) == ["Slur C–G, bars 6 to 8", "Slur D–E"])
        try take("Slur C–G, bars 6 to 8", of: at(7, 2))
        #expect(here(at(7, 2)) == ["Slur D–E"])
    }

    // MARK: Notes

    @Test mutating func aTieNeedsTheSameNoteAfterIt() throws {
        let old = page
        _ = try page.put("tie", on: at(2, 3))
        #expect(page.has("tie", at(2, 3)) && here(at(2, 3)) == ["Tie"])
        told(from: old, "D5~:4")
        _ = try page.put("tie", on: at(2, 3))
        #expect(page == old)
        #expect(throws: Pick.Refusal.self) { try page.put("tie", on: at(8, 1)) }
        #expect(page == old)
    }

    /// Triplets that lack their third note become plain eighths, which then stand in two pairs or under one beam.
    @Test mutating func aBarThatIsTooShortIsMadeToFit() throws {
        let old = page
        #expect(page.bars.indices.filter { page.excess($0) != 0 } == [4] && page.looseTuplets(4).count == 2)
        #expect(page.fit(4) != nil)
        #expect(page.excess(4) == 0 && page.bars[4].voices[0].events == events("G5:2 C5:8 D5:8 E5:8 F5:8"))
        told(from: old, "bar 5 right", "C5:8 D5:8")
        #expect(page.fit(4) == nil, "a bar that adds up stays as it is")
        let pair = from(5, 2, to: 5, 3), all = from(5, 2, to: 5, 5)
        _ = try page.put("separate", on: pair)
        #expect(page.has("separate", pair) && !page.has("join", all) && page.event(at(5, 4).notes.first!)?.beam == false, "the next two begin a beam of their own")
        _ = try page.put("join", on: all)
        #expect(page.has("join", all))
    }

    @Test mutating func smallNotesGetTheirStroke() throws {
        let old = page
        _ = try page.put("grace-short", on: at(1, 2))
        #expect(page.has("grace-short", at(1, 2)) && !page.hasStrokes, "the one in bar 9 has none yet")
        told(from: old, "small D5:8 slash")
        page.stroke(true)
        #expect(page.hasStrokes && page.has("grace-short", at(9, 2)))
        page.stroke(false)
        #expect(!page.has("grace-short", at(1, 2)) && page.event(at(1, 2).notes.first!)?.isGrace == true)
    }

    /// Two notes that were read in full size: the bar still adds up without them.
    @Test mutating func twoNotesBecomeSmall() throws {
        let two = from(3, 1, to: 3, 2)
        _ = try page.put("grace-short", on: two)
        #expect(page.has("grace-short", two) && page.excess(2) == 0)
        #expect(page.bars[2].voices[0].events.map(\.length) == events("F5:16 E5:16 D5:2 C5:2").map(\.length))
    }

    /// Lit where the sign can be seen, also one that only reminds; the second tap takes it away.
    @Test(arguments: ["natural", "sharp", "flat"]) mutating func signsBeforeANote(_ id: String) throws {
        let old = page
        #expect(!page.has(id, at(3, 3)))
        _ = try page.put(id, on: at(3, 3))
        #expect(page.has(id, at(3, 3)) && page.shownSigns(2)[at(3, 3).notes.first!]?.isShown == true)
        told(from: old, "bar 3 right")
        _ = try page.put(id, on: at(3, 3))
        #expect(!page.has(id, at(3, 3)) && page.shownSigns(2)[at(3, 3).notes.first!]?.isShown == false)
        #expect(page.event(at(3, 3).notes.first!)?.pitches.map(\.key) == [pitch("D5").key])
    }

    /// Lit where the page has one, and only there: at the note struck after a held one, at two on one line together and at the note after them.
    @MainActor @Test(arguments: [("F#5:1~ | F#5:4 F#5:4 F#5:2", 2), ("F#5:2~ F#5:4 F5:4", 2), ("F5+F#5:2 F5:4 F5:4", 3), ("F#5:1 | F5:1", 2)]) func anAccidentalIsLitWhereThePageHasIt(_ notes: String, _ count: Int) throws {
        let own = sheet([(0, notes)])
        #expect(try signs(on: own) == count)
        #expect(own.bars.indices.flatMap { own.shownSigns($0).values }.count { $0.isShown } == count)
    }
    @MainActor private func signs(on own: Sheet) throws -> Int { try own.engraved(theEngraver).piece.lines.flatMap(\.glyphs).count { (0xE260...0xE264).contains($0.code) } }

    /// In the file of a piece a note has a sign where it needs one, whatever was asked for; a held one only if it was asked for, and then, as where nobody needs it, as a reminder.
    @Test(arguments: [("F#5:1~ | F#5:1", nil, ["sharp", ""]), ("F#5:1~ | F#5:1", true, ["sharp", "sharp, a reminder"]), ("F#5:1 | F#5:1", true, ["sharp", "sharp"]), ("F#5:1 | F#5:1", false, ["sharp", "sharp"]),
                      ("F5:1 | F5:1", true, ["", "natural, a reminder"]), ("F5:1 | F5:1", false, ["", ""]), ("G5:1 | F5+F#5:1", false, ["", "natural", "sharp"])] as [(String, Bool?, [String])])
    func whichNotesHaveASignInTheFile(_ notes: String, _ asked: Bool?, _ signs: [String]) throws {
        var own = sheet([(0, notes)])
        own.bars[1].voices[0].events[0].pitches[0].sign = asked
        let file = String(decoding: try own.file(), as: UTF8.self), all = file.components(separatedBy: "<note").dropFirst().filter { $0.contains("<pitch>") }
        #expect(all.map { note in note.firstMatch(of: #/<accidental( cautionary="yes")?>([a-z-]+)</#).map { $0.2 + ($0.1 == nil ? "" : ", a reminder") } ?? "" } == signs)
    }

    /// A held note needs no sign; one that is put there is seen all the same, and goes again.
    @MainActor @Test func aSharpOnAHeldNoteIsSeen() throws {
        var own = sheet([(0, "F#5:1~ | F#5:1")])
        let held = Pick([Spot(bar: 1, voice: 0, event: 0, pitch: 0)])
        #expect(try !own.has("sharp", held) && signs(on: own) == 1)
        for (isOn, count) in [(true, 2), (false, 1)] {
            _ = try own.put("sharp", on: held)
            let there = try signs(on: own), again = try Sheet(file: own.file())
            #expect(own.has("sharp", held) == isOn && there == count)
            #expect(try signs(on: again) == count && own.event(held.notes.first!)?.pitches.map(\.key) == [78])
        }
    }

    /// The natural sign that a page needs after a sharp is lit as well, and can go.
    @Test mutating func aNaturalSignThatWasReadIsLit() throws {
        page.bars[5].voices[0].events = events("C#5:2 C5:4 E5:4")
        #expect(page.has("natural", at(6, 2)) && !page.has("natural", at(6, 3)))
        _ = try page.put("natural", on: at(6, 2))
        #expect(!page.has("natural", at(6, 2)))
    }

    /// A note goes up by steps; what stands at it stays.
    @Test mutating func aNoteMovesWithItsSlur() throws {
        _ = try page.put("slur", on: from(3, 1, to: 3, 3))
        let old = page
        try page.move(at(3, 1), steps: 3)
        #expect(page.event(at(3, 1).notes.first!)?.pitches.map(\.step) == [pitch("B5").step] && here(at(3, 1)) == ["Slur B–D"])
        told(from: old, "F5:8", "B5:8")
    }

    /// The bars of one hand alone: the other one keeps its notes.
    @Test(arguments: [(0, 1), (1, -1), (1, 7)]) mutating func oneHandMoves(_ hand: Int, _ steps: Int) throws {
        let old = page
        try page.move(bars(1, 10, hand: hand), steps: steps)
        for bar in page.bars.indices {
            #expect(page.bars[bar].voices[1 - hand] == old.bars[bar].voices[1 - hand])
            #expect(page.bars[bar].voices[hand].events.map { $0.pitches.map(\.step) } == old.bars[bar].voices[hand].events.map { $0.pitches.map { $0.step + steps } })
        }
    }

    // MARK: Signs at notes

    /// Each stands there with its name, goes by its button, and by its name.
    @Test(arguments: [("mf", "mf"), ("accent", "Accent"), ("finger-4", "Finger 4"), ("trill-mark", "Trill"), ("tenuto", "Tenuto"), ("cue", "Small notes beside the piece")]) mutating func aSignAtANote(_ id: String, _ name: String) throws {
        let old = page, note = at(4, 2)
        for isByName in [false, true] {
            _ = try page.put(id, on: note)
            #expect(page.has(id, note) && here(note) == [name])
            told(from: old, "bar 4")
            if isByName { try take(name, of: note) } else { _ = try page.put(id, on: note) }
            #expect(!page.has(id, note) && here(note).isEmpty)
            #expect(page.bars[3].voices == old.bars[3].voices)
        }
    }

    /// Louder and softer go from the first note to the last.
    @Test(arguments: [("crescendo", "Louder"), ("diminuendo", "Softer")]) mutating func louderAndSofter(_ id: String, _ name: String) throws {
        let row = from(2, 1, to: 2, 4), old = page
        _ = try page.put(id, on: row)
        #expect(page.has(id, row) && here(at(2, 2)).isEmpty && here(at(2, 1)) == [name])
        told(from: old, "bar 2")
        try take(name, of: row)
        #expect(page == old)
    }

    /// With only its first note chosen the button of a hairpin is lit and takes it away; on a note under it, and for the other hand, it is not.
    @Test(arguments: ["crescendo", "diminuendo"]) mutating func aHairpinAtItsFirstNote(_ id: String) throws {
        let old = page
        _ = try page.put(id, on: from(2, 1, to: 2, 4))
        #expect([at(2, 1), at(2, 2), at(2, 4), at(2, 1, left: true)].map { page.has(id, $0) } == [true, false, false, false])
        _ = try page.put(id, on: at(2, 1))
        #expect(page == old)
    }

    /// Each hand has its own at the same time, one over the end of a line: both stand on the page, and one goes without the other.
    @MainActor @Test mutating func louderInOneHandAndSofterInTheOther() throws {
        let right = from(1, 1, to: 1, 3), left = from(1, 1, to: 5, 1, left: true), old = page
        _ = try page.put("crescendo", on: right)
        let alone = page
        _ = try page.put("diminuendo", on: left)
        #expect(page.has("crescendo", right) && page.has("diminuendo", left) && !page.has("diminuendo", right) && !page.has("crescendo", left))
        /// From where to where in each hand, all parts of one put together.
        func shown(_ sheet: Sheet, _ staff: Int, _ kind: Piece.Sign.Kind) throws -> Int { try sheet.engraved(theEngraver).piece.signs.filter { $0.staff == staff && $0.kind == kind }.map { $0.end - $0.start }.reduce(0, +) }
        let ofRight = try [shown(page, 0, .louder), shown(page, 0, .softer)], ofLeft = try [shown(page, 1, .louder), shown(page, 1, .softer)]
        #expect(ofRight == [960, 0] && ofLeft == [0, 5 * 1920])
        // Other programs give both the same number, and so did what the app kept before.
        let file = String(decoding: try page.file(), as: UTF8.self), same = file.replacing(#/(<wedge[^>]*number=")\d/#) { $0.output.1 + "1" }
        let read = try Sheet(file: Data(same.utf8))
        #expect(same != file && read.bars.map(\.signs) == page.bars.map(\.signs))
        var kept = page
        for bar in kept.bars.indices { for place in (kept.bars[bar].signs ?? []).indices { kept.bars[bar].signs![place].number = 1 } }
        for _ in 1...2 {
            kept.numberHairpins()
            #expect(kept == page)
        }
        _ = try page.put("diminuendo", on: left)
        #expect(page == alone)
        _ = try page.put("diminuendo", on: left)
        // By its name, which says the hand while each has one.
        #expect(here(right).contains("Louder, right hand") && here(left).contains("Softer, left hand"))
        try take("Louder, right hand", of: right)
        #expect(!page.has("crescendo", right) && page.has("diminuendo", left))
        // For both hands there is one, in place of those of each.
        page = old
        _ = try page.put("crescendo", on: right)
        _ = try page.put("diminuendo", on: left)
        _ = try page.put("crescendo", on: bars(1, 5))
        #expect(page.bars.flatMap { $0.signs ?? [] }.filter(\.isHairpin).map(\.name) == ["crescendo", "stop"])
    }

    /// The left hand's chord of bar 9 is rolled: lit, away and back.
    @Test mutating func aRolledChord() throws {
        let chord = at(9, 1, left: true)
        for isOn in [true, false, true] {
            _ = try page.put("arpeggiate", on: chord)
            #expect(page.has("arpeggiate", chord) == isOn && here(chord) == (isOn ? ["Rolled chord"] : []))
        }
    }

    /// Of bars and one hand: an octave line over its staff alone.
    @Test mutating func anOctaveLineOverOneHand() throws {
        let right = bars(1, 3, hand: 0), old = page
        _ = try page.put("8va", on: right)
        #expect(page.has("8va", right) && !page.has("8va", bars(1, 3, hand: 1)))
        #expect((0..<4).map { page.up($0, 0, 0) } == [1, 1, 1, 0] && (0..<4).allSatisfy { page.up($0, 1, 0) == 0 })
        #expect(page.bars[2].voices[1] == old.bars[2].voices[1] && page.bars[2].voices[0].events[0].pitches[0].key == old.bars[2].voices[0].events[0].pitches[0].key + 12)
        _ = try page.put("8va", on: right)
        #expect(page == old)
    }

    // MARK: Words

    /// Words stand there as they were typed; by what they say they are a tempo or an ending. An empty text takes them away.
    @Test(arguments: [("words", "dolce", "“dolce”"), ("words", "poco cresc.", "“poco cresc.”"), ("tempo", "Moderato", "“Moderato”"), ("movement", "Romanze", "“Romanze”"), ("loudness", "mfp", "mfp"), ("ending", "1.-3.", "Ending 1.-3.")])
    mutating func wordsAreWritten(_ id: String, _ text: String, _ name: String) throws {
        let old = page, choice = id == "loudness" || id == "words" ? at(7, 1) : bars(7)
        try page.write(id, text, on: choice)
        #expect(here(choice) == [name])
        told(from: old, text)
        try page.write(id, "", on: choice)
        #expect(here(choice).isEmpty)
    }

    @Test(arguments: [("loudness", "loud"), ("ending", "last")]) mutating func wordsThatSayNothingAreRefused(_ id: String, _ text: String) {
        let old = page
        #expect(throws: Pick.Refusal.self) { try page.write(id, text, on: bars(7)) }
        #expect(page == old)
    }

    // MARK: Bars

    @Test mutating func aBlockIsRepeatedWithOneTap() throws {
        let old = page
        _ = try page.put("repeat", on: bars(6, 8))
        #expect(page.has("repeat", bars(6, 8)) && page.has("repeat-begin", bars(6)) && page.has("repeat-end", bars(8)))
        #expect(!page.has("repeat-end", bars(6)) && !page.has("repeat-begin", bars(8)))
        #expect(here(bars(6, 8)) == ["Repeat begins, bar 6", "Repeat ends, bar 8"])
        told(from: old, "bar 6: + repeat begins", "bar 8: + repeat ends")
        _ = try page.put("repeat", on: bars(6, 8))
        #expect(page == old)
    }

    @Test(arguments: [("repeat-begin", "Repeat begins"), ("repeat-end", "Repeat ends"), ("light-light", "Double bar line"), ("light-heavy", "Final bar line")]) mutating func linesOfABar(_ id: String, _ name: String) throws {
        let old = page
        _ = try page.put(id, on: bars(7))
        #expect(page.has(id, bars(7)) && here(bars(7)) == [name])
        told(from: old, "bar 7: + ")
        _ = try page.put(id, on: bars(7))
        #expect(page == old)
    }

    /// A second movement that begins after a short bar: the bars beside the line are as long as both hands are, none is said to be too short.
    @Test mutating func aSecondMovementWithItsOwnRepeats() throws {
        for (bar, right, left) in [(6, "C5:2.", "A2:2."), (7, "D5:4", "G2:4")] { page.bars[bar - 1].voices = [Sheet.Voice(staff: 0, events: events(right)), Sheet.Voice(staff: 1, events: events(left))] }
        #expect(page.excess(5) != 0 && page.excess(6) != 0)
        _ = try page.put("light-heavy", on: bars(6))
        try page.write("movement", "Romanze", on: bars(7))
        #expect(page.excess(5) == 0 && page.excess(6) == 0 && here(bars(7)) == ["“Romanze”"])
        _ = try page.put("repeat-end", on: bars(8))
        _ = try page.put("repeat-begin", on: bars(9))
        #expect(page.has("repeat", bars(7, 8)), "from the beginning of the movement")
        #expect(page.has("repeat-begin", bars(9)) && page.excess(7) == 0 && page.excess(8) == 0)
    }

    // MARK: Groups

    /// Three quarters whose second one is tied over the bar line: one group from any side of it, also in a file, and plain notes again from one of them.
    @MainActor @Test mutating func aGroupGoesOverTheBarLine() throws {
        page = sheet([(0, "C5:2 C5:4 D5:4 E5:8 | E5:8 F5:4 G5:4 A5:2"), (1, "C3:1 | C3:1")])
        _ = try page.put("tie", on: at(1, 4))
        let old = page, choice = from(1, 3, to: 2, 2)
        #expect((0...1).map(page.excess) == [240, 240])
        #expect(try page.group(3, on: choice) == "One group: 3 quarters in the time of 2, over the bar line.")
        #expect((0...1).map(page.excess) == [0, 0] && (0...1).allSatisfy { page.looseTuplets($0).isEmpty })
        for one in [choice, at(1, 3), at(2, 1)] { #expect(page.group(of: one) == Sheet.Group(actual: 3, normal: 2, unit: 4) && page.hasBracket(one) == true) }
        #expect(page.group(of: at(2, 3)) == nil)
        let row = try page.engraved(theEngraver).piece.lines[0]
        let threes = row.glyphs.filter { $0.code == 0xE883 }, lines = row.strokes.filter { $0.y1 == $0.y2 && $0.y1 < row.staves[0] && $0.x2 - $0.x1 > 400 }.sorted { $0.x1 < $1.x1 }
        #expect(threes.count == 1 && lines.count == 2 && lines[0].y1 == lines[1].y1, "one 3, and a bracket in two parts: \(threes), \(lines)")
        if let three = threes.first, lines.count == 2 {
            #expect(lines[0].x2 < three.x && three.x < lines[1].x1 && abs((lines[0].x2 - lines[0].x1) - (lines[1].x2 - lines[1].x1)) < 40 && abs(three.y - lines[0].y1) < 200, "the 3 in the middle of it")
        }
        let file = try page.file(), text = String(decoding: file, as: UTF8.self)
        #expect(text.components(separatedBy: "<tuplet ").count == 3, "one beginning and one end")
        #expect(try Sheet(file: file).bars.map { $0.voices.map { $0.events.map(\.length) } } == page.bars.map { $0.voices.map { $0.events.map(\.length) } })
        // From another program, which does not say what it counts.
        let root = try #require(Node.read(file))
        for name in ["identification", "work"] { root.children.removeAll { $0.name == name } }
        for mark in root.every("tuplet") { mark.children = [] }
        let other = try Sheet(root)
        #expect(other.group(of: at(2, 1)).map { [$0.actual, $0.normal] } == [3, 2] && (0...1).allSatisfy { other.looseTuplets($0).isEmpty && other.excess($0) == 0 })
        try page.setBracket(false, on: at(2, 1))
        #expect(try page.hasBracket(at(1, 3)) == false && Sheet(file: page.file()).hasBracket(at(1, 3)) == false)
        try page.ungroup(at(2, 2))
        #expect(page.bars.map { $0.voices.map { $0.events.map(\.length) } } == old.bars.map { $0.voices.map { $0.events.map(\.length) } })
    }

    /// Before its notes are a group a bar holds more than fits: its last note is still the one before the next bar, for all that the editor does.
    @Test mutating func aBarWithTooManyNotes() throws {
        page = sheet([(0, "C5:2 C5:4 D5:4 E5:8 | E5:8 F5:4 G5:4 A5:4. | C5:1"), (1, "C3:1 | C3:1 | C3:1")])
        let last = at(1, 4), next = at(2, 1), rows = PageRows(bars: [0..<3]) { Double($1) }
        #expect(page.begins == [0, 2160, 4080, 6000] && page.begins == page.fitted.begins)
        #expect(page.chosen(from(1, 4, to: 2, 1)).map { [$0.spot.bar + 1, $0.spot.event + 1] } == [[1, 4], [2, 1]])
        for (one, isOn, other) in [(last, true, next), (next, false, last)] {
            #expect(page.stepped(one, Step(size: .note, isUpright: false, isOn: isOn), rows: rows, tick: nil).choice == other)
        }
        _ = try page.put("p", on: last)
        #expect(page.bars[0].signs?.map(\.tick) == [1920] && page.bars[1].signs == nil && here(last) == ["p"] && here(next).isEmpty)
        _ = try page.put("tie", on: last)
        #expect(page.event(last.notes.first!)?.pitches[0].isTied == true)
    }

    /// Where the notes of each bar make whole groups by themselves, each bar has its own.
    @Test mutating func groupsStayInTheirBars() throws {
        page = sheet([(0, "C5:2. C5:8 D5:8 E5:8 | E5:8 F5:8 G5:8 A5:2."), (1, "C3:1 | C3:1")])
        let six = from(1, 2, to: 2, 3)
        // Of two and one over the line three are offered, of one and two as well, of three and three again three for each bar.
        for (choice, count) in [(from(1, 3, to: 2, 1), 3), (from(1, 4, to: 2, 2), 3), (from(1, 3, to: 2, 3), 5), (six, 3)] { #expect(page.offer(on: choice).map { [$0.actual, $0.unit] } == [count, 8]) }
        #expect(try page.group(3, on: six) == "One group: 3 eighths in the time of 2.")
        #expect(page.group(of: at(1, 2))?.actual == 3 && page.bars.allSatisfy { !$0.voices[0].events.contains { $0.length.groups.contains { $0.over != nil } } })
        #expect(try page.group(6, on: six).hasSuffix(", over the bar line.") && page.group(of: at(2, 1))?.actual == 6)
        // A bar that goes leaves a part, which says so.
        page.bars.removeLast()
        #expect(page.looseTuplets(0).map(\.event) == [1, 2, 3])
    }

    /// A number that the notes do not make: the group lacks one, or a note is left over; no note becomes a group by itself.
    @Test mutating func aNumberThatDoesNotFit() throws {
        let old = page
        #expect(page.offered(on: from(4, 1, to: 4, 3), inside: false) == 3)
        #expect(try page.group(4, inTimeOf: 3, on: from(4, 1, to: 4, 3)) == "The group of 4 has 3 of its 4 eighths so far.")
        // It stands with its own numbers.
        #expect(page.offered(on: from(4, 1, to: 4, 3), inside: false) == nil && page.group(of: from(4, 1, to: 4, 3))?.normal == 3)
        page = old
        #expect(try page.group(2, on: from(4, 1, to: 4, 3)).hasSuffix(" The last note is in no group.") && page.group(of: at(4, 1))?.unit == 8 && page.group(of: at(4, 3)) == nil)
    }

    /// 2, 4, 8 and 16 fit as they stand: they get their number, and another time where the user wants it.
    @Test(arguments: [(2, 4), (4, 8), (4, 16), (8, 16), (8, 32), (16, 32)]) mutating func aPowerOfTwoStandsAsItIs(_ count: Int, _ type: Int) throws {
        page = sheet([(0, Array(repeating: "C5:\(type)", count: type).joined(separator: " "))])
        let choice = from(1, 1, to: 1, count)
        _ = try page.group(count, on: choice)
        #expect(page.group(of: at(1, 1)) == Sheet.Group(actual: count, normal: count, unit: type) && page.excess(0) == 0)
        #expect(try Sheet(file: page.file()).group(of: at(1, 1)) == Sheet.Group(actual: count, normal: count, unit: type))
        try page.setTime(ofGroups: count / 2, on: at(1, 1))
        #expect(page.group(of: at(1, count))?.normal == count / 2 && page.excess(0) < 0)
    }

    /// A bracket where the page has none, and none where it has one; a file keeps both.
    @Test(arguments: [("C5:8 D5:8 E5:8 C5:4 C5:2", false), ("C5:4 D5:4 E5:4 C5:2", true)]) mutating func theBracketIsChosen(_ notes: String, _ usual: Bool) throws {
        page = sheet([(0, notes)])
        _ = try page.group(3, on: from(1, 1, to: 1, 3))
        #expect(page.hasBracket(at(1, 2)) == usual && page.hasBracket(at(1, 4)) == nil)
        for isOn in [!usual, usual] {
            try page.setBracket(isOn, on: at(1, 2))
            #expect(try page.hasBracket(at(1, 1)) == isOn && Sheet(file: page.file()).hasBracket(at(1, 1)) == isOn)
        }
    }

    // MARK: Pages put together

    /// The second page of a file comes after the bars of the first one, with its slurs.
    @Test mutating func theNextPageGoesOn() throws {
        _ = try page.put("slur", on: from(1, 1, to: 2, 1, left: true))
        let one = page
        page.append(one)
        #expect(page.bars.count == 20 && Array(page.bars[..<10]) == one.bars)
        #expect(here(bars(1, 2, hand: 1)) == ["Slur C–G, bars 1 to 2"] && here(bars(11, 12, hand: 1)) == ["Slur C–G, bars 11 to 12"])
    }
}
