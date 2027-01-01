import Testing

/// A page that was read beside the score of its piece: what the score may change, and what stays as printed.
@MainActor struct KnownPieceTests {
    init() { begin() }

    private static let begins = "C5:4 D5:4 E5:4 F5:4", middle = "G5:4 F5:4 E5:4 D5:4", left = "C3:1 | G3:1 | C3:1"
    /// Three bars over long notes.
    private func music(_ first: String = begins, _ second: String = middle, left: String = left) -> Sheet { sheet([(0, "\(first) | \(second) | C5:1"), (1, left)]) }
    private func compared(_ read: Sheet, _ known: Sheet, hasLengths: Bool = true, others: [KnownPiece.Witness] = []) -> (changes: [ScanRepair.Change], doubts: [ScanRepair.Change]) {
        KnownPiece.compared(read, with: known, [], first: 1, hasLengths: hasLengths, others: others)
    }

    /// The second bar was read with an eighth for a quarter and is too short: the hand gets the lengths of the piece, and keeps the finger and the dot that were read.
    @Test func aBarThatDoesNotAddUpGetsItsLengths() throws {
        var read = music(Self.begins, "G5:4' F5:8 E5:4 D5:4")
        read.bars[1].voices[0].events[2].pitches[0].finger = "3"
        let found = compared(read, music()), change = try #require(found.changes.first), now = try #require(change.swap?.now.first)
        #expect(found.changes.count == 1 && found.doubts.isEmpty && change.bars == 1...1 && change.staff == 0 && change.text == "The lengths in bar 2, as the piece is known.")
        #expect(now.voices[0].events.map(\.length.ticks) == [480, 480, 480, 480] && now.voices[0].events.map(\.pitches[0].key) == [79, 77, 76, 74])
        #expect(now.voices[0].events[0].marks == ["staccato"] && now.voices[0].events[2].pitches[0].finger == "3")
        #expect(now.voices[1] == read.bars[1].voices[1] && change.swap?.was == [read.bars[1]])
    }

    /// Without lengths of its own the piece has none to give. A bar that adds up stays as printed, and so does one that only lacks a rest at its end.
    @Test(arguments: [("G5:4 F5:8 E5:4 D5:4", middle, false), ("G5:4. F5:8 E5:4 D5:4", middle, true), ("G5:4 F5:4 E5:4", "G5:4 F5:4 E5:4 r:4", true), (middle, middle, true)])
    func lengthsThatStay(_ own: String, _ piece: String, _ hasLengths: Bool) {
        let found = compared(music(Self.begins, own), music(Self.begins, piece), hasLengths: hasLengths)
        #expect(found.changes.isEmpty && found.doubts.isEmpty)
    }

    /// The left hand begins the bar on the upper staff: a voice that goes through both hands stays as it was read.
    @Test func aVoiceThroughBothHandsStays() {
        func crossed(_ second: String) -> Sheet {
            var own = music(Self.begins, second, left: "C3:1 | C4:4 G3:4 E3:4 G3:4 | C3:1")
            own.bars[1].voices[1].events[0].pitches[0].isAcross = true
            return own
        }
        let found = compared(crossed("G5:4 F5:8 E5:4 D5:4"), crossed(Self.middle))
        #expect(found.changes.isEmpty && found.doubts.isEmpty)
    }

    /// One note of twelve is otherwise in another edition, two are another arrangement, which decides nothing.
    @Test(arguments: [(begins, 1), ("C5:4 D5:4 E5:4 A5:4", 1), ("C5:4 D5:4 A5:4 B5:4", 0)]) func anotherArrangementDecidesNothing(_ first: String, _ count: Int) {
        #expect(compared(music(Self.begins, "G5:4 F5:8 E5:4 D5:4"), music(first)).changes.count == count)
    }

    /// A note that is printed plainly stays, and a mark says what the score has, unless another score or recording has it as printed.
    @Test func anotherNoteIsOnlyMarked() {
        let read = music("C5:4 D5:4 G5:4 F5:4"), found = compared(read, music())
        #expect(found.changes.isEmpty && found.doubts.map(\.text) == ["The score of the piece has E for G in bar 1."])
        #expect(found.doubts.first?.swap?.was == [read.bars[0]] && found.doubts.first?.swap?.now.first?.voices[0].events.map(\.pitches[0].key) == [72, 74, 76, 77])
        #expect(compared(read, music(), others: [.init(sheet: read, places: [[0, 960]], isTyped: false)]).doubts.isEmpty)
        #expect(compared(read, music(), others: [.init(sheet: read, places: [[0, 480]], isTyped: false)]).doubts.count == 1, "it says nothing of that chord")
    }
}
