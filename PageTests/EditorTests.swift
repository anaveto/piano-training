import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The note editor with a page as the reader gives it: what a finger, a keyboard with letters and a piano do in it, and what it says. What each sign does to the notes is in RuleTests/CorrectTests.swift.
@MainActor @Suite(.serialized, .shown) struct EditorTests {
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
        app.keepsKeys = true
        try await app.wait(5, "the notes") { ["right", "left"].contains { app.has((bars?.lowerBound ?? 0) + 1, 1, $0) } }
        return app
    }

    // MARK: Notes are chosen

    /// Three taps: the first note, the sign, the last note. One Undo takes it back.
    @Test func aSlurIsTappedFromNoteToNote() async throws {
        let app = try await open()
        try await app.tap(note: 6, 1)
        #expect(app.state == "C5, bar 6, right hand")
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

    /// Each hand has its own at the same time; its name says which, and takes away that one alone.
    @Test func aHairpinInEachHand() async throws {
        let app = try await open()
        try await app.tap(note: 1, 1)
        try await app.tap("Loudness")
        for (name, hand, bar, last) in [("Louder", "right", 1, 4), ("Softer", "left", 2, 1)] {
            try await app.tap(note: 1, 1, hand)
            try await app.tap(name)
            #expect(app.said == "Tap the note where it ends.")
            try await app.tap(note: bar, last, hand)
            #expect(app.isOn(name) && app.said == nil)
        }
        try await app.tap(note: 1, 1)
        #expect(app.here == ["Louder, right hand", "Softer, left hand"])
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "hairpin-in-each-hand.png")
        try await app.tap("Take away: Softer, left hand")
        #expect(app.here == ["Louder"])
        try await app.close()
    }

    /// The pedal as a line has its buttons beside the ones of Ped., held both ways: from note to note, and new in each bar. Its name takes it away.
    @Test func aPedalLineIsTappedFromNoteToNote() async throws {
        let app = try await open()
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
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "pedal-line.png")
        try await app.close()
    }

    /// Across no touch arrives: the buttons are pressed as VoiceOver does it.
    @Test func aPedalLineAcross() async throws {
        let app = try await open(Self.page, bars: 5..<7, Drawn.across)
        for name in ["Loudness", "Pedal line, new in each bar"] { try app.activate(name); try await app.drawn.settle() }
        #expect(app.here.count == 2 && app.here.allSatisfy { $0.hasPrefix("Pedal line") || $0.hasPrefix("Notch") } && app.drawn.faults.isEmpty, "\(app.here)")
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "pedal-line-across.png")
        try await app.close()
    }

    /// Two gestures: a finger that rests on the first note and goes to the last over the bar line, then the sign.
    @Test func aSlurIsDrawnFromBarToBar() async throws {
        let app = try await open()
        try await app.draw(try app.note(1, 1, "left"), try app.note(2, 1, "left"), rests: true)
        #expect(app.state == "3 notes, bars 1 to 2, left hand")
        try await app.tap("Slur")
        #expect(app.here == ["Slur C–G, bars 1 to 2"])
        try await app.close()
    }

    /// The same in a bar that is chosen: the finger has the note, and the bar does not come back.
    @Test func notesAreDrawnFromAChosenBar() async throws {
        let app = try await open(), above = try app.note(1, 1), below = try app.note(1, 1, "left")
        try await app.hand.fingerTap(at: CGPoint(x: above.x, y: (above.y + below.y) / 2))
        try await app.wait(5, "the bar") { app.state == "Bar 1" && app.one("Repeat begins", .button) != nil }
        try await app.draw(try app.note(1, 1, "left"), try app.note(2, 1, "left"), rests: true)
        #expect(app.state == "3 notes, bars 1 to 2, left hand")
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

    /// Two taps, from either end; a third way is by the arrows, over bar lines.
    @Test func fromHereToThere() async throws {
        let app = try await open()
        for (first, last) in [((2, 1), (3, 2)), ((3, 2), (2, 1))] {
            try await app.tap(note: first.0, first.1)
            try await app.tap("From here to…")
            #expect(app.isOn("From here to…"))
            try await app.tap(note: last.0, last.1)
            #expect(app.state == "6 notes, bars 2 to 3, right hand" && !app.isOn("From here to…"))
        }
        try await app.tap(note: 1, 1)
        for name in ["From here to…", "Bar right", "Bar right"] { try await app.tap(name) }
        #expect(app.state?.hasSuffix(", bars 1 to 3, right hand") == true, "\(app.state ?? "")")
        try await app.close()
    }

    /// Single notes come and go with a tap each.
    @Test func singleNotesAreAdded() async throws {
        let app = try await open()
        try await app.tap(note: 2, 1)
        try await app.tap("Add single notes", [])
        try await app.tap(note: 4, 1); try await app.tap(note: 4, 3)
        #expect(app.state == "3 notes, bars 2 to 4, right hand" && app.chosen == ["bar 2, right hand, 1", "bar 4, right hand, 1", "bar 4, right hand, 3"])
        try await app.tap(note: 4, 1)
        #expect(app.state == "2 notes, bars 2 to 4, right hand")
        try await app.close()
    }

    /// A finger that goes sideways from the chosen note chooses up to where it stands, from either end of what is chosen, and moves no note.
    @Test func sidewaysChooses() async throws {
        let app = try await open(Self.groups)
        try await app.tap(note: 3, 3)
        for (from, to, count) in [(3, 7, 5), (7, 8, 6), (3, 1, 8)] {
            try await app.draw(try app.note(3, from), try app.note(3, to))
            #expect(app.state == "\(count) notes, bar 3, right hand", "from \(from) to \(to)")
        }
        // Back over where it began: the other end stays.
        try await app.tap(note: 3, 5)
        try await app.draw(try app.note(3, 5), try app.note(3, 2))
        #expect(app.state == "4 notes, bar 3, right hand" && !app.canUndo)
        // Upright it is the pitch, also where the finger goes a little aside.
        try await app.tap(note: 3, 3)
        let from = try app.note(3, 3)
        try await app.draw(from, CGPoint(x: from.x + 6, y: from.y - 24))
        #expect(app.canUndo && app.chosen == ["bar 3, right hand, 3"] && app.state?.contains("notes") == false)
        try await app.close()
    }

    /// What Delete chose in place of its note goes back with Undo, and comes again with Redo; where the user went on in between, that stays.
    @Test func undoGoesBackToItsNote() async throws {
        let app = try await open(Self.groups)
        try await app.tap(note: 3, 3)
        for (name, state) in [("Delete", "F5"), ("Undo", "E5"), ("Redo", "F5"), ("Undo", "E5"), ("Delete", "F5"), ("Note right", "G5"), ("Undo", "G5")] {
            try await app.tap(name)
            #expect(app.state?.hasPrefix("\(state), bar 3, right hand") == true && app.chosen.count == 1, "\(name): \(app.state ?? "")")
        }
        try await app.close()
    }

    private static var pressed: Set<String> = []
    /// No button moves what is chosen: after each of them, and after its Undo, the same note is chosen.
    @Test(arguments: NoteSign.Group.allCases.map(\.rawValue).filter { $0 != "Keyboard" }) func theFocusStays(_ group: String) async throws {
        let app = try await open(Self.groups), place = ["bar 3, right hand, 3"]
        try await app.tap(note: 3, 3)
        if !app.isOn(group) { try await app.tap(group) }
        #expect(app.chosen == place)
        // Those that go elsewhere or choose more by their names, those that ask for a second note or for a text, and what is not of the notes.
        let texts = ["loudness", "ending", "words", "tempo", "metronome", "harmony", "rehearsal", "movement"].compactMap { NoteSign.named[$0]?.name } + ["Other numbers", "Other fingers"]
        let others = Set(["From here to…", "Add single notes", "All like this", "Next bar to look at", "Slur", "Louder", "Softer", "Pedal", "The piece begins here", "Undo", "Redo"] + texts + NoteSign.Group.allCases.map(\.rawValue)
            + [(Step.along, false), (Step.upright, true)].flatMap { sizes, isUpright in sizes.flatMap { size in [false, true].map { Step(size: size, isUpright: isUpright, isOn: $0).name } } })
        let top = try #require(app.all.first { $0.identifier == "State" }).frame.minY
        let names = app.all.filter { $0.traits.contains(.button) && !$0.traits.contains(.notEnabled) && $0.frame.minY > top - 60 && !others.contains($0.label!) && !$0.label!.contains(" hand, ") && !$0.label!.hasPrefix("Bar ") }.compactMap(\.label)
        #expect(names.count > 12, "\(names)")
        // Those that stand beside every group are pressed once.
        for name in names where Self.pressed.insert(name).inserted {
            if app.chosen != place { try await app.tap(note: 3, 3) }
            try app.activate(name)
            try await app.drawn.settle()
            // The note itself goes one place on, and stays the chosen one.
            let now = ["Earlier": ["bar 3, right hand, 2"], "Later": ["bar 3, right hand, 4"]][name] ?? place
            #expect(app.chosen == now && (now == place || app.state == "E5, bar 3, right hand") || app.state?.hasPrefix("Rest, bar 3") == true, "\(name): \(app.chosen), \(app.state ?? "")")
            for _ in 0..<4 where app.canUndo { try await app.tap("Undo") }
            #expect(app.chosen == place && !app.canUndo, "Undo after \(name)")
        }
        try await app.close()
    }

    /// The buttons that move what is chosen, by each of their steps, at the ends of the piece, and held down.
    @Test func theFocusGoesByEachStep() async throws {
        let app = try await open(Self.groups)
        func go(_ name: String, _ place: String, _ line: SourceLocation = #_sourceLocation) async throws { try await app.tap(name); #expect(app.chosen == [place], "\(name)", sourceLocation: line) }
        for (name, place) in [("Note right", "bar 1, right hand, 1"), ("Note right", "bar 1, right hand, 2")] { try await go(name, place) }
        #expect(app.state == "G5, bar 1, right hand")
        try await go("Note down", "bar 1, right hand, 2")
        #expect(app.state == "E5, bar 1, right hand")
        for (name, place) in [("Note up", "bar 1, right hand, 2"), ("Beat right", "bar 1, right hand, 3"), ("Beat right", "bar 1, right hand, 5"), ("Bar right", "bar 2, right hand, 1"), ("Note left", "bar 1, right hand, 5"),
                              ("Beat left", "bar 1, right hand, 3"), ("Bar left", "bar 1, right hand, 1"), ("Note down", "bar 1, right hand, voice 2, 1"), ("Note down", "bar 1, left hand, 1"), ("Hand up", "bar 1, right hand, 1"),
                              ("Hand down", "bar 1, left hand, 1"), ("Hand up", "bar 1, right hand, 1"), ("Row up", "bar 1, right hand, 1")] { try await go(name, place) }
        #expect(app.said == "This is the first row.")
        try await app.tap("Row down")
        #expect(app.chosen.count == 1 && app.chosen != ["bar 1, right hand, 1"], "\(app.chosen)")
        try await go("Row up", "bar 1, right hand, 1")
        try await app.hold("Note right", 30, "held down it goes on") { app.chosen.count == 1 && !(1...3).contains { app.chosen == ["bar 1, right hand, \($0)"] } }
        for _ in 0..<13 where app.state?.contains("bar 12") != true { try await app.tap("Bar right"); #expect(app.chosen.count == 1, "in view: \(app.state ?? "")") }
        try await go("Bar right", "bar 12, right hand, 1")
        #expect(app.said == "Nothing comes after it." && !app.canUndo)
        // Whole bars go by bar, and stay bars.
        try await app.tap(bar: 12)
        try await app.tap("Bar left")
        #expect(app.state?.hasPrefix("Bar 11") == true, "\(app.state ?? "")")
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
        // It may have rolled on until the note is out of sight.
        #expect(try !app.has(5, 1) || app.note(5, 1).y < from.y - 60)
        #expect((8...20).contains { app.has($0, 1) }, "\((1...40).filter { app.has($0, 1) })")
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
        try await app.tap("Dot")
        #expect(app.isOn("Dot") && app.isOn("Eighth") && !app.isOn("Two dots"))
        try await app.close()
    }

    /// A bar that is too short says so and offers to make it fit; what cannot be done is said, too.
    @Test func aBarThatIsTooShort() async throws {
        let app = try await open()
        try await app.tap("Next bar to look at")
        #expect(app.state?.hasPrefix("Bar 5: ") == true && app.state?.contains("part of a group") == true)
        try await app.tap("Make it fit")
        try await app.wait(5, "the bar adds up") { app.state == "Bar 5" }
        #expect(app.one("Make it fit") == nil && app.one("Next bar to look at") == nil && app.said != nil)
        try await app.tap(note: 8, 1)
        try await app.tap("Tie")
        #expect(app.said == "A tie needs the same note right after this one." && !app.isOn("Tie"))
        try await app.close()
    }

    /// From one bar that does not add up to the next, tap after tap at the same place, whatever each of them brings into the row.
    @Test func fromOneShortBarToTheNext() async throws {
        var sheet = Self.page
        for bar in [6, 8] { sheet.bars[bar].voices[0].events.removeLast() }
        let app = try await open(sheet), place = try app.middle("Next bar to look at")
        for bar in [5, 7, 9, 5] {
            try await app.hand.fingerTap(at: place)
            try await app.drawn.settle()
            #expect(app.state?.hasPrefix("Bar \(bar): ") == true, "\(app.state ?? "")")
            #expect(app.one("Make it fit") != nil && app.one("Next bar to look at")?.frame.contains(place) == true && app.drawn.faults.isEmpty)
        }
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "short-bars.png")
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

    /// A finger that rests right on a note of the chosen bars takes the note, and goes on from it.
    @Test func aNoteOfTheChosenBarsIsTaken() async throws {
        let app = try await open(bars: 0..<3)
        #expect(app.state == "Bars 1 to 3")
        try await app.draw(try app.note(1, 1, "left"), try app.note(2, 1, "left"), rests: true)
        #expect(app.state == "3 notes, bars 1 to 2, left hand")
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
        try await app.tap("Done")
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

    /// 2-1 in one tap, others typed by the page or on a keyboard with letters: the note stays chosen, and each has an Undo of its own.
    @Test func fingersOfOneNote() async throws {
        let app = try await open(), place = ["bar 7, right hand, 1"]
        try await app.tap("Fingers")
        try await app.tap(note: 7, 1)
        #expect(app.all.count { $0.label!.hasPrefix("Finger ") && $0.label!.contains(", then ") && $0.isHittable } == 20)
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "fingers.png")
        for (name, finger) in [("Finger 2", "Finger 2"), ("Finger 2, then 1", "Finger 2-1"), ("Finger 4", "Finger 4")] {
            try await app.tap(name)
            #expect(app.here == [finger] && app.isOn(name) && app.chosen == place)
        }
        try await app.tap("Other fingers")
        for _ in 0..<2 { try await app.hand.keyPress(.deleteOrBackspace) }
        try await app.type("3-2-1")
        try await app.tap("Write")
        try await app.wait(5, "the fingers") { app.here == ["Finger 3-2-1"] }
        for key in ["2", "+", "5"] { try await app.type(key); try await app.drawn.settle() }
        #expect(app.here == ["Finger 2+5"] && app.chosen == place)
        try await app.tap("No finger")
        #expect(app.here.isEmpty && app.chosen == place)
        try await app.close()
    }

    /// Of several chosen notes one after the other: it says which one is next, and all stay chosen.
    @Test func fingersOfSeveralNotes() async throws {
        let app = try await open()
        try await app.tap("Fingers")
        try await app.draw(try app.note(7, 1), try app.note(7, 3), rests: true)
        for (name, text) in [("Finger 1", "Next is the finger for E, 2 of 3."), ("Finger 2, then 3", "Next is the finger for F, 3 of 3."), ("Finger 4", "All 3 fingers are there.")] {
            try await app.tap(name)
            #expect(app.said == text && app.state == "3 notes, bar 7, right hand")
        }
        try await app.tap("Done")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(end.work?.sheet.bars[6].voices[0].events.map { $0.pitches[0].finger } == ["1", "2-3", "4", nil])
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
        #expect(app.state == "E5, bar 6, right hand")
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

    /// With option by beat, with command by bar and from hand to hand, with shift all up to there.
    @Test func theArrowsWithOtherKeys() async throws {
        let app = try await open(Self.groups, bars: 1..<2)
        try await app.tap(note: 2, 1)
        for (more, key, state) in [(KeyboardKey.leftGUI, KeyboardKey.arrowLeft, "C5, bar 1, right hand"), (.leftGUI, .arrowRight, "C5, bar 2, right hand"), (.leftAlt, .arrowRight, "D5, bar 2, right hand"), (.leftGUI, .arrowDown, "D3, bar 2, left hand"),
                                   (.leftGUI, .arrowUp, "D5, bar 2, right hand"), (.leftShift, .arrowLeft, "2 notes, bar 2, right hand"), (.leftShift, .arrowLeft, "3 notes, bars 1 to 2, right hand"), (.leftShift, .arrowRight, "2 notes, bar 2, right hand")] {
            try await app.hand.keyDown(more)
            try await app.hand.keyPress(key)
            try await app.hand.keyUp(more)
            try await app.drawn.settle()
            #expect(app.state == state, "\(more) \(key)")
        }
        #expect(!app.canUndo, "nothing has changed")
        try await app.close()
    }

    /// Other keys chosen in the settings: they do it, and those from before do nothing any more.
    @Test func otherKeys() async throws {
        defer { Store.shared.settings = Settings() }
        let app = try await open()
        for (act, key) in [(KeyAct.finger(3), Keystroke("k")), (.undo, .init("u", .command)), (.go(Step(size: .note, isUpright: false, isOn: true), chooses: false), .init("n"))] { Store.shared.settings[typing: act] = [key] }
        try await app.tap(note: 7, 1)
        try await app.type("3"); try await app.drawn.settle()
        #expect(app.here.isEmpty)
        try await app.type("k"); try await app.drawn.settle()
        #expect(app.here == ["Finger 3"])
        for key in [KeyboardKey.letterZ, .letterU] {
            try await app.hand.keyDown(.leftGUI); try await app.hand.keyPress(key); try await app.hand.keyUp(.leftGUI)
            try await app.drawn.settle()
            #expect(app.here == (key == .letterU ? [] : ["Finger 3"]), "\(key)")
        }
        try await app.type("n"); try await app.drawn.settle()
        #expect(app.state == "E5, bar 7, right hand")
        try await app.close()
    }

    // MARK: Groups

    /// A figure of the right hand in each bar and long notes below: bar 1 has a chord and a second voice, bar 4 twelve notes that stand as four triplets under two beams, bars 11 and 12 are in 6/8.
    nonisolated static let groups: Sheet = {
        func run(_ count: Int, _ kind: String, _ octave: Int = 5) -> String { (0..<count).map { "\(["C", "D", "E", "F", "G", "A", "B", "A", "G", "F", "E", "D"][$0 % 12])\(octave):\(kind)" }.joined(separator: " ") }
        let long = "C3:2 G3:2", right = ["C5:4 C5+E5+G5:4 D5:8 E5:8 F5:4", run(4, "4"), run(8, "8"), run(12, "16t") + " C5:2", run(5, "16") + " " + run(3, "4"), run(7, "8") + " " + run(2, "4"), run(22, "32") + " C5:2", run(40, "64") + " C5:2",
                                         run(128, "64"), "C5:4 D5:8 E5:8 F5:8 G5:4 C5:2", run(2, "8") + " C5:4.", run(6, "8")]
        var sheet = Sheet(right.joined(separator: " | "), ["C3:2 C3+G3:2", run(4, "4", 3), long, long, long, long, long, long, "C3:1", long, "C3:2.", "C3:2."].joined(separator: " | "), title: "Groups of any number")
        sheet.bars[0].voices.append(Sheet("A4:2 G4:2", "r:1").bars[0].voices[0])
        for place in 0..<12 { sheet.bars[3].voices[0].events[place].beam = place % 6 != 0 }
        sheet.bars[10].time = Sheet.Time(beats: 6, unit: 8)
        return sheet
    }()

    /// Chooses these notes of a bar with two taps.
    private func choose(_ app: Visit, _ bar: Int, _ first: Int, _ last: Int, to other: Int? = nil) async throws {
        try await app.tap(note: bar, first)
        try await app.tap("From here to…")
        try await app.tap(note: other ?? bar, last)
    }

    /// Notes that are chosen are offered as one group of their number, from plain ones and from those of other groups: one tap, and the bar adds up. Nothing covers anything then.
    @Test(arguments: [(4, 12, "sixteenths", 8), (5, 5, "sixteenths", 4), (6, 7, "eighths", 4), (7, 22, "thirty-seconds", 16), (8, 40, "sixty-fourths", 32), (9, 128, "sixty-fourths", 64), (11, 2, "eighths", 3)])
    func aGroupOfAnyNumber(_ bar: Int, _ count: Int, _ kind: String, _ time: Int) async throws {
        let app = try await open(Self.groups, bars: bar - 1..<bar)
        try await app.tap("Groups")
        try await choose(app, bar, 1, count)
        #expect(app.state?.hasPrefix("\(count) notes, bar \(bar), right hand") == true && app.one("Group of \(count)", .button) != nil)
        try await app.tap("Group")
        #expect(app.said == "One group: \(count) \(kind) in the time of \(time)." && app.state == "\(count) notes, bar \(bar), right hand" && app.isOn("Group"))
        #expect(app.one("\(count) notes in the group") != nil && app.one("\(time) in the time") != nil && app.drawn.faults.isEmpty)
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "group-\(count).png")
        try await app.tap("Done")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(Pieces(folder)["page"]?.sheet.bars[bar - 1].voices[0].events[1].length.groups.map { [$0.actual, $0.normal] } == [[count, time]])
        try await app.close()
    }

    /// One inside another, typed numbers, the time by steps, and plain notes again.
    @Test func groupsByOtherWays() async throws {
        let app = try await open(Self.groups, bars: 9..<10)
        try await app.tap("Groups")
        try await choose(app, 10, 2, 4)
        try await app.tap("Group")
        #expect(app.said == "One group: 3 eighths in the time of 2.")
        try await choose(app, 10, 1, 5)
        for name in ["Group in the group", "Group of 3"] { try await app.tap(name) }
        #expect(app.said == "One group: 3 quarters in the time of 2." && app.state == "5 notes, bar 10, right hand")
        for _ in 0..<2 { try await app.tap("Undo") }
        try await app.tap("Group in the group")
        try await choose(app, 10, 2, 4)
        try await app.tap("Other numbers")
        try await app.type("4 : 3")
        try await app.tap("Write")
        try await app.wait(5, "the group") { app.one("3 in the time") != nil && app.one("4 notes in the group") != nil }
        try await app.tap("More in the time")
        #expect(app.one("4 in the time") != nil)
        try await app.tap("No group")
        #expect(!app.isOn("Group") && app.state?.hasPrefix("3 notes, bar 10") == true)
        try await app.close()
    }

    /// One over a bar line has one bracket, which can go; one note of it stands for all of it.
    @Test func aGroupOverABarLine() async throws {
        var sheet = Sheet("C5:2 C5:4 D5:4 E5:8 | E5:8 F5:4 G5:4 A5:2 | C5:1", "C3:1 | C3:1 | C3:1")
        sheet.bars[0].voices[0].events[3].pitches[0].isTied = true
        let app = try await open(sheet)
        try await app.tap("Groups")
        try await choose(app, 1, 3, 2, to: 2)
        try await app.tap("Group")
        #expect(app.said == "One group: 3 quarters in the time of 2, over the bar line." && app.state == "4 notes, bars 1 to 2, right hand" && app.isOn("Bracket"))
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "over-the-bar-line.png")
        try await app.tap(note: 2, 1)
        #expect(app.isOn("Group") && app.state == "E5, bar 2, right hand")
        try await app.tap("Bracket")
        #expect(!app.isOn("Bracket"))
        try await app.tap("No group")
        #expect(!app.isOn("Group"))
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
        if choosesTheEmptyBar { try await app.tap("Keys change the note", []); #expect(app.state == "Rest, bar 3, right hand") }
        try await app.tap("Done")
        try await app.wait(5, "it is left") { end.isLeft }
        let bars = try #require(end.work).sheet.bars
        #expect(bars.count == 2 && bars[1].voices[0].events.map { $0.pitches.map(\.key) } == [[60, 64], [62], [64], [65]])
        try await app.close()
    }

    // MARK: What is kept

    /// Nothing is kept before Done; then the piece has the correction, also when the app begins anew. Each step is one line of the log, with what stood there and what came.
    @Test func whatIsConfirmedIsKept() async throws {
        let app = try await open(), log = Told()
        try await app.tap(note: 3, 3)
        for _ in 0..<2 { try await app.tap("Sharp") }
        try await app.tap("Tie")
        try await app.tap("Undo")
        #expect(Pieces.shared["page"] == nil)
        try await app.tap("Done")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(Pieces(folder)["page"]?.sheet.bars[2].voices[0].events[2].pitches.map(\.alter) == [1])
        let lines = log.lines.filter { $0.contains(" editor page: ") }.map { String($0.split(separator: " editor page: ", maxSplits: 1).last!) }
        for (line, words) in zip(lines, [["Sharp: bar 3 right", "D5:4", "→", "D#5:4"], ["Sharp: bar 3 right", "D#5:4", "→", "D5:4"], ["Tie did nothing", "A tie needs"], ["Undone: bar 3 right", "→", "D#5:4"], ["Confirm, 10 bars, 1 steps"]]) {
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
        #expect(app.one("Done", .button)!.frame.width > 60)
        for isBeside in [false, true, false] {
            let picture = try #require(app.one("Picture")).frame, note = try app.note(1, 1)
            #expect(isBeside ? note.x > picture.maxX - 1 : note.y > picture.maxY - 1)
            // The last note of bar 1 is a half on the third beat.
            try await app.hand.fingerTap(at: CGPoint(x: picture.minX + 0.21 * picture.width, y: picture.minY + 0.3 * picture.height))
            try await app.wait(5, "a note of the picture") { app.state == "G4, bar 1, right hand" && app.one("Both") == nil }
            try await app.tap(isBeside ? "Picture above the notes" : "Picture beside the notes")
        }
        try await app.close()
    }

    /// On its side the picture stands beside its reading.
    @Test func acrossThePictureIsBesideItsReading() async throws {
        for name in ["editorBesideAcross", "editorBesideUpright"] { UserDefaults.standard.removeObject(forKey: name) }
        let page = Self.page.read(), app = try await open(page.sheet, picture: page.picture, isNew: true, Drawn.across)
        #expect(try app.note(1, 1).x > app.one("Picture")!.frame.maxX - 1 && app.one("Picture above the notes") != nil && app.one("Done", .button)!.frame.width > 60)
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
            try await app.tap("Done")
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

    /// Between the arrows, or below them where the window is narrow, there is room for the whole name of the step.
    @Test(arguments: [320, 375, 507, 744, 820, 1180]) func everyStepShowsItsName(_ width: Double) async throws {
        let app = try await open(Self.page, CGSize(width: width, height: 1000)), all = app.drawn.controls.map(\.frame)
        for (steps, ways) in [(Step.along, ["left", "right"]), (Step.upright, ["up", "down"])] {
            for name in steps.map(\.rawValue) {
                let arrows = try ways.map { way in try #require(app.one("\(name) \(way)"), "\(name) \(way)").frame }, own = arrows[0].union(arrows[1])
                let wide = (name as NSString).size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .callout)]).width
                let below = (all.filter { $0.minY > own.midY && $0.minX < own.maxX && $0.maxX > own.minX && $0.minY >= own.maxY - 1 }.map(\.minY).min() ?? .infinity) - own.maxY
                #expect(arrows[1].minX - arrows[0].maxX >= wide - 1 || below >= UIFont.preferredFont(forTextStyle: .caption1).lineHeight, "\(name): \(arrows), \(below) below")
            }
        }
        #expect(app.drawn.faults.isEmpty)
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "steps-\(Int(width)).png")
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
    var canUndo: Bool { one("Undo", .button)?.traits.contains(.notEnabled) == false }
    /// The notes that are chosen: "bar 3, right hand, 2".
    var chosen: [String] { all.filter { $0.traits.contains(.selected) && $0.label!.contains(" hand, ") }.compactMap { own in own.label!.range(of: ", bar ").map { "bar " + own.label![$0.upperBound...] } } }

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
    /// Presses a button as VoiceOver does it. One in the bar at the top is there twice, and only one of the two answers.
    func activate(_ name: String, _ place: SourceLocation = #_sourceLocation) throws {
        func all(_ one: NSObject) -> [NSObject] { (one.accessibilityLabel == name && one.accessibilityTraits.contains(.button) ? [one] : []) + Drawn.children(one).flatMap(all) }
        let found = all(drawn.window)
        try #require(!found.isEmpty, "\(name) is not there", sourceLocation: place)
        #expect(found.contains { $0.accessibilityActivate() }, "\(name) does nothing", sourceLocation: place)
    }
}
