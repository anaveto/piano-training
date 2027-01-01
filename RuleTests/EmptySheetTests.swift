import Testing

/// A sheet on which nothing was played, and an edit at a place where no note stands: until 1 January 2027 both ended the program.
@MainActor struct EmptySheetTests {
    init() { begin() }

    private static let empty = Sheet([[], []], time: Sheet.Time(), key: MusicKey(rawValue: 0), tempo: 60)

    @Test func aSheetWithNothingPlayedHasOneEmptyBar() {
        #expect(Self.empty.bars.map { $0.voices.flatMap(\.events).flatMap(\.pitches).count } == [0])
    }

    /// Behind the last note of its bar.
    @Test func anEditWhereNoNoteStandsChangesNothing() {
        var sheet = Self.empty
        let nowhere = Sheet.Spot(bar: 0, voice: 0, event: 9, pitch: nil)
        sheet.move(nowhere, steps: 1)
        sheet.set(nowhere, keys: [60])
        #expect(sheet == Self.empty)
    }
}
