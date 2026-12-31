import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The note editor with a page as the reader gives it: what a finger, a keyboard with letters and a piano do in it, and what it says. What each sign does to the notes is in RuleTests/CorrectTests.swift.
@MainActor @Suite(.serialized) struct EditorTests {
    /// Bar 5 is too short: its eighths were read as a part of a triplet. Bar 1 has a small note without a stroke.
    nonisolated static let page = Sheet("E5:4 D5:8g C5:4 G4:2 | E5:4 C5:4 D5:4 D5:4 | F5:8 E5:8 D5:4 C5:2 | A4:8 B4:8 C5:8 D5:8 B4:2 | G5:2 C5:8t D5:8t E5:8 F5:8 | C5:2 D5:4 E5:4 | D5:4 E5:4 F5:4 E5:4 | C5:2. G4:4 | E5:4 E5:4 D5:4 C5:4 | C5:1",
                            "C3:2 E3:2 | G3:1 | C3:1 | G2:1 | C3:1 | A2:1 | G2:1 | C3:1 | C3+G3:1 | C3+E3:1")
    private let folder = emptyFolder(), end = End()
    init() { Pieces.shared = Pieces(folder) }

    /// What the editor gives back when it is left.
    private final class End { var isLeft = false, work: Work? }

    private func open(_ sheet: Sheet = page, picture: UIImage? = nil, bars: Range<Int>? = nil, isNew: Bool = false, _ size: CGSize = Drawn.upright) async throws -> Visit {
        let end = end, work = Work(id: "page", sheet: sheet, source: picture == nil ? .file : .picture)
        let app = try await Visit(on: SheetEditor(player: Drawn.player, draft: Draft(work, picture: picture, bars: bars, isNew: isNew)) { work, _ in (end.isLeft, end.work) = (true, work) }, size)
        try await app.wait(5, "the notes") { ["right", "left"].contains { app.has((bars?.lowerBound ?? 0) + 1, 1, $0) } }
        return app
    }

    // MARK: Notes are chosen

    /// Three taps: the first note, the sign, the last note. One Undo takes it back.
    @Test func aSlurIsTappedFromNoteToNote() async throws {
        let app = try await open()
        try await app.tap(note: 6, 1)
        #expect(app.state == "Bar 6")
        try await app.tap("Slur")
        #expect(app.said == "Tap the note where it ends." && app.here.isEmpty)
        try await app.tap(note: 8, 2)
        #expect(app.here == ["Slur C–G, bars 6 to 8"] && app.isOn("Slur") && app.said == nil)
        try await app.tap("Undo")
        #expect(app.here.isEmpty && !app.isOn("Slur") && app.one("Undo", .button)?.traits.contains(.notEnabled) == true)
        // The same sign once more: no end is asked for.
        try await app.tap(note: 6, 1)
        for text in ["Tap the note where it ends.", nil] { try await app.tap("Slur"); #expect(app.said == text) }
        try await app.close()
    }

    /// The pedal as a line has its buttons beside the ones of Ped., held both ways: from note to note, and new in each bar. Its name takes it away.
    @Test(arguments: [Drawn.upright, Drawn.across]) func aPedalLineIsTappedFromNoteToNote(_ size: CGSize) async throws {
        let app = try await open(Self.page, size)
        try await app.tap(note: 6, 1)
        try await app.tap("Loudness")
        try await app.tap("Pedal line")
        #expect(app.said == "Tap the note where it ends.")
        try await app.tap(note: 7, 4)
        #expect(app.said == nil && app.one("Undo", .button)?.traits.contains(.notEnabled) == false)
        try await app.tap(note: 6, 1)
        #expect(app.here == ["Pedal line"])
        try await app.tap("Take away: Pedal line")
        #expect(app.here.isEmpty)
        try await app.tap(bar: 6)
        try await app.tap("Pedal line, new in each bar")
        #expect(app.here == ["Pedal line"])
        try await app.close()
    }

    /// Two gestures: a finger that rests on the first note and goes to the last over the bar line, then the sign.
    @Test func aSlurIsDrawnFromBarToBar() async throws {
        let app = try await open()
        try await app.draw(try app.note(1, 1, "left"), try app.note(2, 1, "left"), rests: true)
        #expect(app.state == "3 notes in bars 1 to 2")
        try await app.tap("Slur")
        #expect(app.here == ["Slur C–G, bars 1 to 2"])
        try await app.close()
    }

    /// The middle of a name takes that thing away and nothing else.
    @Test func aNameTakesItsThingAway() async throws {
        var sheet = Self.page
        for (id, choice) in [("slur", sheet.choice(from: .init(bar: 6, voice: 0, event: 0, pitch: 0), to: .init(bar: 6, voice: 0, event: 3, pitch: 0))), ("accent", Pick([.init(bar: 6, voice: 0, event: 0, pitch: 0)])), ("mf", Pick([.init(bar: 6, voice: 0, event: 0, pitch: 0)]))] { _ = try sheet.put(id, on: choice) }
        let app = try await open(sheet)
        try await app.tap(note: 7, 1)
        let all = app.here
        #expect(Set(all) == ["Slur D–E", "Accent", "mf"])
        for name in all {
            try await app.tap("Take away: \(name)")
            #expect(app.here == all.filter { $0 != name })
            try await app.tap("Undo")
            #expect(app.here == all)
        }
        try await app.close()
    }

    /// The second note offers the way up to it; "Several" adds notes one by one.
    @Test func severalNotesByTaps() async throws {
        let app = try await open()
        try await app.tap(note: 2, 1); try await app.tap(note: 3, 2)
        try await app.tap("Choose up to here")
        #expect(app.state == "6 notes in bars 2 to 3")
        try await app.tap(note: 2, 1)
        try await app.tap("Several", [])
        try await app.tap(note: 4, 1)
        #expect(app.state == "2 notes in bars 2 to 4")
        try await app.close()
    }

    /// Beside the notes the bar is meant, and the signs of a bar stand in the row.
    @Test func besideTheNotesIsTheBar() async throws {
        let app = try await open(), above = try app.note(3, 1), below = try app.note(3, 1, "left")
        try await app.hand.fingerTap(at: CGPoint(x: above.x, y: (above.y + below.y) / 2))
        try await app.wait(5, "the bar") { app.state == "Bar 3" }
        #expect(app.one("Repeat begins", .button) != nil && app.one("Trill", .button) == nil)
        try await app.close()
    }

    /// A finger that moves at once scrolls: nothing is chosen, nothing changes.
    @Test func aPlainDragScrolls() async throws {
        var sheet = Self.page
        for _ in 0..<3 { sheet.append(Self.page) }
        let app = try await open(sheet)
        try await app.tap(bar: 6)
        let from = try app.note(5, 1)
        try await app.draw(from, CGPoint(x: from.x, y: from.y - 160))
        #expect(try app.note(5, 1).y < from.y - 60)
        #expect(app.state == "Bar 6" && app.one("Undo", .button)?.traits.contains(.notEnabled) == true)
        try await app.close()
    }

    /// The chosen note goes with the finger, and its slur with it.
    @Test func aNoteIsDraggedUp() async throws {
        var sheet = Self.page
        _ = try sheet.put("slur", on: sheet.choice(from: .init(bar: 2, voice: 0, event: 0, pitch: 0), to: .init(bar: 2, voice: 0, event: 2, pitch: 0)))
        let app = try await open(sheet)
        try await app.tap(note: 3, 1)
        // Against the note beside it: the line may get more room above it.
        func above() throws -> Double { try app.note(3, 3).y - app.note(3, 1).y }
        let from = try app.note(3, 1), old = try above()
        try await app.draw(from, CGPoint(x: from.x, y: from.y - 24))
        #expect(try above() > old + 12)
        #expect(app.here.count == 1 && app.here.first?.hasPrefix("Slur") == true && app.here != ["Slur F–D"])
        try await app.tap("Undo")
        #expect(app.here == ["Slur F–D"])
        try await app.close()
    }

    // MARK: Buttons

    /// The length of a note is lit, and another one is one tap.
    @Test func anotherLength() async throws {
        let app = try await open()
        try await app.tap(note: 4, 2)
        for name in ["Half", "Quarter", "Eighth"] {
            #expect(!app.isOn(name))
            try await app.tap(name)
            #expect(app.isOn(name))
        }
        try await app.close()
    }

    /// A bar that is too short says so and offers to make it fit; what cannot be done is said, too.
    @Test func aBarThatIsTooShort() async throws {
        let app = try await open()
        try await app.tap("Next bar to look at")
        #expect(app.state?.hasPrefix("Bar 5: ") == true && app.state?.contains("triplet") == true)
        try await app.tap("Make it fit")
        try await app.wait(5, "the bar adds up") { app.state == "Bar 5" }
        #expect(app.one("Make it fit") == nil && app.one("Next bar to look at") == nil && app.said != nil)
        try await app.tap(note: 8, 1)
        try await app.tap("Tie")
        #expect(app.said == "A tie needs the same note right after this one." && !app.isOn("Tie"))
        try await app.close()
    }

    /// The switch for all small notes is there at a small note, though another one was chosen before it.
    @Test func allSmallNotesGetAStroke() async throws {
        let app = try await open()
        try await app.tap(note: 1, 1); try await app.tap(note: 1, 2)
        #expect(!app.isOn("Short grace note"))
        try await app.tap("Stroke at all small notes", [])
        #expect(app.isOn("Short grace note"))
        try await app.close()
    }

    /// Whole bars: a finger that rests on the first and goes to the last, then one tap.
    @Test func aBlockOfBarsIsRepeated() async throws {
        let app = try await open()
        try await app.draw(try app.middle("Bar 6"), try app.middle("Bar 8"), rests: true)
        #expect(app.state == "Bars 6 to 8")
        try await app.tap("Repeat these bars")
        #expect(["Repeat these bars", "Repeat begins", "Repeat ends"].allSatisfy(app.isOn) && app.state == "Bars 6 to 8")
        #expect(app.here == ["Repeat begins, bar 6", "Repeat ends, bar 8"])
        try await app.close()
    }

    /// Bars of one hand, and an octave line over them.
    @Test func anOctaveLineOverTheRightHand() async throws {
        let app = try await open(bars: 0..<3)
        #expect(app.state == "Bars 1 to 3")
        try await app.tap("Right", [])
        try await app.tap("8va")
        #expect(app.isOn("8va"))
        try await app.tap("Left", [])
        #expect(!app.isOn("8va"))
        try await app.close()
    }

    /// What stands before the chosen bar is no part of the piece.
    @Test func thePieceBeginsHere() async throws {
        let app = try await open(bars: 1..<2)
        try await app.tap("Bars", at: 0.5)
        try await app.tap("The piece begins here")
        try await app.wait(5, "nine bars are left") { !app.has(10, 1) && app.has(9, 1) }
        try await app.tap("Confirm")
        #expect(end.work?.sheet.bars.count == 9 && end.work?.sheet.bars[0].voices[0].events.first?.pitches.first?.step == Self.page.bars[1].voices[0].events[0].pitches[0].step)
        try await app.close()
    }

    /// The help explains the gestures, too.
    @Test func theHelpHasTheGestures() async throws {
        let app = try await open()
        try await app.tap("What the signs mean")
        try await app.wait(5, "the help") { app.bar == "Signs" }
        try await app.see("Rest your finger, then draw", begins: true)
        try await app.tap("Done")
        try await app.close()
    }

    // MARK: Letters

    /// Words that no button has are typed; the button or the return key ends them.
    @Test(arguments: [(nil, "Words of your own", "poco cresc.", "“poco cresc.”"), ("Loudness", "Other loudness", "mfp", "mfp"), ("Words", "Tempo word", "Moderato", "“Moderato”")]) func wordsAreTyped(_ group: String?, _ button: String, _ text: String, _ name: String) async throws {
        let app = try await open()
        try await app.tap(note: 7, 1)
        if let group { try await app.tap(group) }
        try await app.tap(button)
        try await app.type(text)
        if group == nil { try await app.tap("Write") } else { try await app.hand.keyPress(.returnOrEnter) }
        try await app.wait(5, "the words") { app.here == [name] }
        try await app.close()
    }

    @Test(arguments: [("Name of a movement", "Romanze", "“Romanze”"), ("Other ending", "1.-3.", "Ending 1.-3.")]) func wordsAtABar(_ button: String, _ text: String, _ name: String) async throws {
        let app = try await open(bars: 6..<7)
        if app.one(button, .button) == nil { try await app.tap("Repeats") }
        try await app.tap(button)
        try await app.type(text)
        try await app.hand.keyPress(.returnOrEnter)
        try await app.wait(5, "the words") { app.here == [name] }
        #expect(app.state == "Bar 7")
        try await app.close()
    }

    /// One finger after the other, by the buttons and by the numbers of a keyboard: each goes to the next note, and has an Undo of its own.
    @Test func fingersFollowEachOther() async throws {
        let app = try await open()
        try await app.tap("Fingers")
        try await app.tap(note: 7, 1)
        for finger in 1...3 { try await app.tap("Finger \(finger)") }
        for key in "45" { try await app.hand.keyPress(key) }
        try await app.wait(5, "the next note") { app.state == "Bar 8" }
        #expect(app.said == "Type the fingers one after the other.")
        try await app.tap(note: 7, 4)
        #expect(app.isOn("Finger 4"))
        for _ in 0..<5 { try await app.tap("Undo") }
        #expect(app.one("Undo", .button)?.traits.contains(.notEnabled) == true)
        try await app.close()
    }

    /// The arrows go from note to note, over the line of a bar too, and move the chosen one by a step. In a field they move its cursor; right after it they lead on.
    @Test func theArrowsGoFromNoteToNote() async throws {
        let app = try await open()
        func names(_ bar: Int) -> [String] { (1...4).compactMap { number in app.all.compactMap(\.label).first { $0.hasSuffix(", bar \(bar), right hand, \(number)") }.map { String($0.prefix(1)) } } }
        func press(_ keys: KeyboardKey...) async throws { for key in keys { try await app.hand.keyPress(key); try await app.drawn.settle() } }
        #expect(names(7) == ["D", "E", "F", "E"])
        try await app.tap(note: 7, 2)
        try await press(.arrowRight, .arrowUp)
        #expect(names(7) == ["D", "E", "G", "E"])
        try await press(.arrowLeft, .arrowDown, .arrowLeft, .arrowDown)
        #expect(names(7) == ["C", "D", "G", "E"])
        try await press(.arrowLeft)
        #expect(app.state == "Bar 6")
        try await press(.arrowRight)
        try await app.tap("Words of your own")
        try await app.type("ab")
        try await app.hand.keyPress(.arrowLeft)
        try await app.type("c")
        try await app.tap("Write")
        try await app.wait(5, "the words") { app.here == ["“acb”"] }
        try await press(.arrowRight, .arrowUp)
        #expect(names(7) == ["C", "E", "G", "E"] && app.here.isEmpty)
        try await app.close()
    }

    // MARK: The keys of the piano

    /// A page that is written with the keys: what they press is one chord within 0.15 s, and the empty bar at the end goes when it is confirmed, though the next note was to stand there.
    @Test(arguments: [false, true]) func theKeysWriteOn(_ choosesTheEmptyBar: Bool) async throws {
        let app = try await open(Sheet("C5:1 | r:1", "C3:1 | C3:1"), bars: 1..<2)
        try await app.tap("Keyboard")
        try await app.tap("Keys write on", [])
        #expect(app.state == "Bar 2, press the next notes")
        for (time, keys) in [(1.0, [60, 64]), (2, [62]), (3, [64]), (4, [65])] { for key in keys { Drawn.midi.onKey?(key, true, time, 70); Drawn.midi.onKey?(key, false, time + 0.1, 0) } }
        try await app.wait(5, "a new bar") { app.state == "Bar 3, press the next notes" }
        if choosesTheEmptyBar { try await app.tap("Keys change the note", []); #expect(app.state == "Bar 3") }
        try await app.tap("Confirm")
        try await app.wait(5, "it is left") { end.isLeft }
        let bars = try #require(end.work).sheet.bars
        #expect(bars.count == 2 && bars[1].voices[0].events.map { $0.pitches.map(\.key) } == [[60, 64], [62], [64], [65]])
        try await app.close()
    }

    // MARK: What is kept

    /// Nothing is kept before Confirm; then the piece has the correction, also when the app begins anew. Each step is one line of the log, with what stood there and what came.
    @Test func whatIsConfirmedIsKept() async throws {
        let app = try await open(), log = Told()
        try await app.tap(note: 3, 3)
        for _ in 0..<2 { try await app.tap("Sharp") }
        try await app.tap("Tie")
        try await app.tap("Undo")
        #expect(Pieces.shared["page"] == nil)
        try await app.tap("Confirm")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(Pieces(folder)["page"]?.sheet.bars[2].voices[0].events[2].pitches.map(\.alter) == [1])
        let lines = log.lines.filter { $0.contains(" editor page: ") }.map { String($0.split(separator: " editor page: ", maxSplits: 1).last!) }
        for (line, words) in zip(lines, [["Sharp: bar 3 right", "D5:4", "→", "D#5:4"], ["Sharp: bar 3 right", "D#5:4", "→", "D5:4"], ["Tie did nothing", "A tie needs"], ["Undo: bar 3 right", "→", "D#5:4"], ["Confirm, 10 bars, 1 steps"]]) {
            for text in words { #expect(line.contains(text), "\(line)") }
        }
        #expect(lines.count == 5, "\(lines)")
        try await app.close()
    }

    @Test func whatIsCancelledIsNot() async throws {
        let app = try await open()
        try await app.tap(note: 3, 3); try await app.tap("Sharp")
        try await app.tap("Cancel")
        try await app.tap("Leave", [])
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(end.work == nil && Pieces.shared["page"] == nil)
        try await app.close()
    }

    // MARK: With the picture

    /// Held upright the picture stands above its reading, line by line, or beside it; a tap on it chooses the note there.
    @Test func aTapOnThePictureChoosesItsNote() async throws {
        for name in ["editorBesideAcross", "editorBesideUpright"] { UserDefaults.standard.removeObject(forKey: name) }
        let page = Self.page.read(), app = try await open(page.sheet, picture: page.picture, isNew: true)
        #expect(app.one("Confirm", .button)!.frame.width > 60)
        for isBeside in [false, true, false] {
            let picture = try #require(app.one("Picture")).frame, note = try app.note(1, 1)
            #expect(isBeside ? note.x > picture.maxX - 1 : note.y > picture.maxY - 1)
            // The last note of bar 1 is a half on the third beat.
            try await app.hand.fingerTap(at: CGPoint(x: picture.minX + 0.21 * picture.width, y: picture.minY + 0.3 * picture.height))
            try await app.wait(5, "a note of the picture") { app.state == "Bar 1" && app.one("Several") != nil && app.one("Both") == nil }
            try await app.tap(isBeside ? "Picture above the notes" : "Picture beside the notes")
        }
        try await app.close()
    }

    /// On its side the picture stands beside its reading.
    @Test func acrossThePictureIsBesideItsReading() async throws {
        for name in ["editorBesideAcross", "editorBesideUpright"] { UserDefaults.standard.removeObject(forKey: name) }
        let page = Self.page.read(), app = try await open(page.sheet, picture: page.picture, isNew: true, Drawn.across)
        #expect(try app.note(1, 1).x > app.one("Picture")!.frame.maxX - 1 && app.one("Picture above the notes") != nil && app.one("Confirm", .button)!.frame.width > 60)
        try await app.close()
    }

    /// A clef over a page with its picture says what became of the notes.
    @Test func aClefSaysWhatBecameOfTheNotes() async throws {
        let page = Self.page.read(), app = try await open(page.sheet, picture: page.picture, bars: 0..<2, isNew: true)
        try await app.tap("Left", [])
        try await app.tap("Treble clef")
        try await app.wait(5, "what became of the notes") { app.said?.contains("The notes keep their") == true }
        try await app.close()
    }

    /// From the page of a piece: bars that are chosen there are chosen in the editor, with their picture. What is put right there is right when the piece comes back.
    @Test func barsOfThePieceStayChosen() async throws {
        let page = Self.page.read()
        Pieces.shared.save(Work(id: "page", sheet: page.sheet, source: .picture))
        Pieces.shared.save(picture: try #require(page.picture.jpegData(compressionQuality: 0.8)), of: "page")
        let app = try await Visit(on: NavigationStack { PieceView(player: Drawn.player, statistics: Drawn.statistics, course: Courses.shared.passages, id: "page") })
        try await app.see("Bar 6")
        #expect(app.one("Compare with the page") == nil)
        try await app.draw(app.middle("Bar 6"), app.middle("Bar 8"), rests: true)
        for name in ["Compare with the page", "Change notes"] {
            try await app.tap(name)
            try await app.wait(5, "the bars in the editor") { app.state == "Bars 6 to 8" && app.one("Picture") != nil && app.has(6, 1) }
            if name == "Change notes" { break }
            try await app.tap("Left", [])
            try await app.tap("Lower")
            try await app.tap("Confirm")
            try await app.wait(5, "the piece") { app.state == nil && app.one("Play", .button)?.isHittable == true }
        }
        let new = try #require(Pieces.shared["page"]).sheet.bars
        for bar in new.indices { for hand in 0...1 { #expect(new[bar].voices[hand].events.map { $0.pitches.map(\.step) } == Self.page.bars[bar].voices[hand].events.map { $0.pitches.map { $0.step - (hand == 1 && (5..<8).contains(bar) ? 1 : 0) } }) } }
        try await app.close()
    }

    @Test func aPageIsHeard() async throws {
        let app = try await open()
        try await app.tap("Listen")
        try await app.tap("Stop")
        try await app.see("Listen")
        try await app.close()
    }

    // MARK: Room

    /// No button lies on another one or hangs over the edge, whatever is chosen and whatever stands there. Bar 5 is too short, bar 6 begins with a note that has five signs, bar 9 with a small one.
    @Test(arguments: [5, 6, 9], [Drawn.upright, Drawn.across]) func everyRowHasRoom(_ bar: Int, _ size: CGSize) async throws {
        var sheet = Self.page
        let first = Spot(bar: 5, voice: 0, event: 0, pitch: 0)
        for last in [Spot(bar: 7, voice: 0, event: 1, pitch: 0), Spot(bar: 5, voice: 0, event: 2, pitch: 0)] { _ = try sheet.put("slur", on: sheet.choice(from: first, to: last)) }
        for id in ["mf", "accent", "finger-1"] { _ = try sheet.put(id, on: Pick([first])) }
        sheet.bars[8].voices[0].events.insert(sheet.bars[0].voices[0].events[1], at: 0)
        let app = try await open(sheet, bars: bar - 1..<bar, size)
        func look(_ what: String, _ place: SourceLocation = #_sourceLocation) { #expect(app.drawn.faults.isEmpty && app.drawn.controls.count > 20, "\(what)", sourceLocation: place) }
        func press(_ name: String) async throws { try app.activate(name); try await app.drawn.settle() }
        look("a bar")
        // Across no touch arrives. The buttons are pressed as VoiceOver does it, and the switch for the piano's keys leads from the bar to its first note.
        try await press("Keyboard"); look("the keys")
        for way in [1, 0] {
            let keys = try #require(app.drawn.views(UISegmentedControl.self).first { $0.titleForSegment(at: 1) == "Keys write on" })
            keys.selectedSegmentIndex = way
            keys.sendActions(for: .valueChanged)
            try await app.drawn.settle()
            look("the keys")
        }
        #expect([5: app.one("Make it fit") != nil, 6: app.here.count == 5, 9: app.one("Stroke at all small notes") != nil][bar] == true, "\(app.state ?? "nothing")")
        for group in NoteSign.Group.allCases.map(\.rawValue) where group != "Keyboard" { try await press(group); #expect(app.isOn(group)); look(group) }
        try await app.close()
    }

    /// The same for what only a finger brings about: the way up to a second note.
    @Test func theWayUpToASecondNoteHasRoom() async throws {
        let app = try await open()
        try await app.tap(note: 1, 1); try await app.tap(note: 2, 1)
        #expect(app.one("Choose up to here") != nil && app.drawn.faults.isEmpty)
        try await app.close()
    }
    typealias Spot = Engraving.Spot
}

// MARK: - The page of the editor

extension Visit {
    private func words(_ identifier: String) -> String? { all.first { $0.identifier == identifier }?.label }
    /// What is chosen, and what the last tap did.
    var state: String? { words("State") }
    var said: String? { words("Said") }
    /// The names of what stands at the chosen place.
    var here: [String] { all.compactMap(\.label).filter { $0.hasPrefix("Take away: ") }.map { String($0.dropFirst(11)) } }
    func isOn(_ name: String) -> Bool { one(name, .selected) != nil }

    private func find(_ bar: Int, _ number: Int, _ hand: String) -> ElementSnapshot? { all.first { $0.label!.hasSuffix(", bar \(bar), \(hand) hand, \(number)") } }
    func has(_ bar: Int, _ number: Int, _ hand: String = "right") -> Bool { find(bar, number, hand) != nil }
    /// The middle of the note with this number in its bar.
    func note(_ bar: Int, _ number: Int, _ hand: String = "right", _ place: SourceLocation = #_sourceLocation) throws -> CGPoint {
        let own = try #require(find(bar, number, hand), "no note \(number) in bar \(bar)", sourceLocation: place).frame
        return CGPoint(x: own.midX, y: own.midY)
    }
    func tap(note bar: Int, _ number: Int, _ hand: String = "right", _ place: SourceLocation = #_sourceLocation) async throws {
        try await self.hand.fingerTap(at: note(bar, number, hand, place))
        try await drawn.settle()
    }
    func middle(_ name: String, _ place: SourceLocation = #_sourceLocation) throws -> CGPoint {
        let own = try #require(one(name), "\(name) is not there", sourceLocation: place).frame
        return CGPoint(x: own.midX, y: own.midY)
    }
    func tap(bar: Int, _ place: SourceLocation = #_sourceLocation) async throws {
        try await hand.fingerTap(at: middle("Bar \(bar)", place))
        try await drawn.settle()
    }
    /// Presses a button as VoiceOver does it.
    func activate(_ name: String, _ place: SourceLocation = #_sourceLocation) throws {
        func find(_ one: NSObject) -> NSObject? { one.accessibilityLabel == name && one.accessibilityTraits.contains(.button) ? one : Drawn.children(one).lazy.compactMap(find).first }
        #expect(try #require(find(drawn.window), "\(name) is not there", sourceLocation: place).accessibilityActivate(), "\(name) does nothing", sourceLocation: place)
    }
}
