import Testing

/// What makes a passage hard to play: the names that a few notes get, each with an exercise of Technique.
@MainActor struct FindsTests {
    init() { begin() }

    private func names(_ right: String, _ left: String = "") -> [String] { sheet([(0, right), (1, left)]).finds(0..<1).map(\.name) }

    /// Three notes in the time of a beat against two or four of the other hand. One note, or two in another beat, are against nothing.
    @Test(arguments: [("C4:8t D4:8t E4:8t r:4 r:2", "C3:8 D3:8 r:4 r:2", ["3 against 2"]), ("C4:8t D4:8t E4:8t r:4 r:2", "C3:16 D3:16 E3:16 D3:16 r:4 r:2", ["3 against 4"]), ("r:2 r:4 C4:8t D4:8t E4:8t", "r:2 r:4 C3:8 D3:8", ["3 against 2"]),
                      ("C4:8 D4:8 r:4 r:2", "C3:8t D3:8t E3:8t r:4 r:2", ["3 against 2"]), ("C4:8t D4:8t E4:8t r:4 r:2", "C3:4 r:4 r:2", []), ("C4:8t D4:8t E4:8t r:4 r:2", "r:4 C3:8 D3:8 r:2", []), ("C4:8 D4:8 r:4 r:2", "C3:16 D3:16 E3:16 D3:16 r:4 r:2", [])])
    func beatsDividedDifferently(_ right: String, _ left: String, _ names: [String]) { #expect(self.names(right, left) == names) }

    /// A grace note takes no time of its own: it is no second half of the beat.
    @Test func aGraceNoteDividesNoBeat() { #expect(names("C4:8t D4:8t E4:8t r:4 r:2", "C3:8 D3:8g r:8 r:4 r:2") == []) }

    @Test(arguments: [("C4:16 D4:16 C4:16 D4:16 C4:16 D4:16 C4:16 D4:16 r:2", ["Trill"]), ("C4:16 D4:16 C4:16 D4:16 r:4 r:2", []), ("C4:16 G4:16 C4:16 G4:16 C4:16 G4:16 C4:16 G4:16 r:2", ["Tremolo"]),
                      ("C4+E4:16 D4+F4:16 C4+E4:16 D4+F4:16 C4+E4:16 D4+F4:16 C4+E4:16 D4+F4:16 r:2", ["Trill in thirds", "Thirds in one hand"]), ("C4:8 C4:8 C4:8 C4:8 r:2", ["Repeated notes"]), ("C4:8 C4:8 C4:8 r:8 r:2", []), ("C4:4 C4:4 C4:4 C4:4", [])])
    func notesThatComeBack(_ right: String, _ names: [String]) { #expect(self.names(right) == names) }

    @Test(arguments: [("C4+C5:4 D4+D5:4 E4+E5:4 r:4", ["Octaves"]), ("C4+C5:4 D4+D5:4 r:2", []), ("C4:8 C5:8 D4:8 D5:8 E4:8 E5:8 F4:8 F5:8", ["Broken octaves"]), ("C4+E4:4 D4+F4:4 E4+G4:4 r:4", ["Thirds in one hand"]), ("C4+A4:4 D4+B4:4 E4+C5:4 r:4", ["Sixths in one hand"]),
                      ("C4+E4+G4:4 D4+F4+A4:4 E4+G4+B4:4 r:4", ["Block chords"]), ("C4+E4+G4:2 D4+F4+A4:2", [])])
    func severalKeysInOneHand(_ right: String, _ names: [String]) { #expect(self.names(right) == names) }

    /// The middle finger holds its key while the octaves around it move on.
    @Test func octavesAroundAHeldNote() { #expect(sheet([(0, "C4+C5:4 D4+D5:4 E4+E5:4 r:4"), (0, "G4:1")]).finds(0..<1).map(\.name) == ["Octaves with held notes inside"]) }

    /// Five notes lie under the hand; from the sixth on the thumb goes under.
    @Test(arguments: [("C4:8 D4:8 E4:8 F4:8 r:2", []), ("C4:8 D4:8 E4:8 F4:8 G4:8 r:8 r:4", ["Scale run"]), ("G4:8 F4:8 E4:8 D4:8 C4:8 r:8 r:4", ["Scale run"]), ("C4:8 D4:8 E4:8 F4:8 G4:8 A4:8 B4:8 C5:8", ["Scale run", "Thumb under and hand over"]),
                      ("C4:8 C#4:8 D4:8 D#4:8 E4:8 F4:8 r:4", ["Chromatic run"]), ("C4:8 D4:8 E4:8 F#4:8 G#4:8 A#4:8 r:4", ["Whole-tone run"]), ("C4:8 D4:8 E4:8 D4:8 C4:8 r:8 r:4", [])])
    func runs(_ right: String, _ names: [String]) { #expect(self.names(right) == names) }

    @Test(arguments: [("C4:8 E4:8 G4:8 C5:8 E5:8 G5:8 r:4", ["Arpeggio"]), ("C4:8 G4:8 E4:8 G4:8 C4:8 G4:8 E4:8 G4:8", ["Broken chords"]), ("C4:4 E4:4 G4:4 r:4", []), ("C3:4 C5:4 r:2", ["Leaps"]), ("C4:4 C5:4 r:2", []), ("C3:2. C5:4", [])])
    func tonesOfAChord(_ right: String, _ names: [String]) { #expect(self.names(right) == names) }

    /// Figures of the left hand, which the right one has under another name.
    @Test(arguments: [("C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8", ["Alberti bass", "Broken chords"]), ("C3:8 G3:8 E4:8 G3:8 C3:8 G3:8 E4:8 G3:8", ["Broken tenths", "Broken chords"]), ("C3:8 G3:8 E3:8 G3:8 r:2", ["Broken chords"])])
    func figuresOfTheLeftHand(_ left: String, _ names: [String]) { #expect(self.names("", left) == names) }

    /// The exercise is in the mode of the piece.
    @Test(arguments: [(false, "major"), (true, "harmonic")]) func theExerciseHasTheMode(_ isMinor: Bool, _ material: String) throws {
        var own = sheet([(0, "C4:8 D4:8 E4:8 F4:8 G4:8 r:8 r:4")])
        own.isMinor = isMinor
        let find = try #require(own.finds(0..<1).first)
        #expect(find.material == material && find.form == .run && find.repeats == 1)
    }

    /// Only of the bars that are asked for, and each name once.
    @Test(arguments: [(0..<0, []), (0..<1, []), (1..<2, ["Scale run"]), (0..<3, ["Scale run"])]) func onlyOfTheBarsAskedFor(_ bars: Range<Int>, _ names: [String]) {
        let run = "C4:8 D4:8 E4:8 F4:8 G4:8 r:8 r:4"
        #expect(sheet([(0, "C4:1 | \(run) | \(run)")]).finds(bars).map(\.name) == names)
    }
}
