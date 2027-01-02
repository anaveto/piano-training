import Testing

/// Notes that are hidden until they are played: a ledger line that is there for one of them is hidden with it, or it would tell where the note is.
@MainActor struct HiddenSignsTests {
    init() { begin() }

    /// Of each ledger line, from the left and from above, the place of the hidden note that it goes with among all notes of its key.
    private func owners(_ right: String, _ left: String = "", hidden: (Piece) -> [Int]) throws -> [Int?] {
        let piece = try sheet([(0, right), (1, left)]).engraved(theEngraver).piece, line = piece.lines[0], secret = Set(hidden(piece))
        let strokes = line.strokes.filter(line.isLedger).sorted { (min($0.x1, $0.x2), $0.y1) < (min($1.x1, $1.x2), $1.y1) }
        return strokes.map { stroke in piece.hidden(under: stroke, in: line, line.heads, secret).map { note in piece.notes.indices.filter { piece.notes[$0].key == piece.notes[note].key }.firstIndex(of: note)! } }
    }
    private func notes(_ piece: Piece, _ key: Int) -> [Int] { piece.notes.indices.filter { piece.notes[$0].key == key } }

    /// The same note twice, on one ledger line each: only the line of the hidden one goes, whether the seen one stands before it or after it.
    @Test(arguments: [([], [nil, nil]), ([0], [0, nil]), ([1], [nil, 1]), ([0, 1], [0, 1])] as [([Int], [Int?])]) func theLineOfTheSameNoteStays(_ hidden: [Int], _ owners: [Int?]) throws {
        #expect(try self.owners("A5:4 B4:4 A5:4 B4:4") { piece in hidden.map { notes(piece, 81)[$0] } } == owners)
    }

    /// Two lines above the staff, one below it, and the left hand's above and below.
    @Test(arguments: [("C6:4 B4:4 B4:2", "", 84, 2), ("C4:4 B4:4 B4:2", "", 60, 1), ("B4:1", "C4:4 D3:4 D3:2", 60, 1), ("B4:1", "C2:4 D3:4 D3:2", 36, 2), ("F5:4 B4:4 B4:2", "", 77, 0)])
    func allLinesOfANoteGoWithIt(_ right: String, _ left: String, _ key: Int, _ count: Int) throws {
        #expect(try owners(right, left) { notes($0, key) } == Array(repeating: 0, count: count))
        #expect(try owners(right, left) { notes($0, 71) + notes($0, 50) } == Array(repeating: nil, count: count), "another note is hidden")
    }

    /// A note of the chord that is seen needs the line too: it stays. The line above it is there for the hidden one alone.
    @Test func aLineThatASeenNoteNeedsStays() throws { #expect(try owners("A5+C6:4 B4:4 B4:2") { notes($0, 84) } == [0, nil]) }

    /// A ledger line is level, short, of no note, and lies whole spaces above or below a staff.
    @Test(arguments: [("the first one above", -180, 0, 300, -1, true), ("the first one below", 900, 0, 300, -1, true), ("under two notes side by side", 900, 0, 700, -1, true), ("the third one above", -540, 0, 300, -1, true),
                      ("half a space off, a dash or a bracket", -90, 0, 300, -1, false), ("a little off", 905, 0, 300, -1, false), ("slanted", 900, 30, 300, -1, false), ("long", 900, 0, 720, -1, false), ("of a note", 900, 0, 300, 0, false)])
    func whatIsALedgerLine(_ what: String, _ below: Int, _ slant: Int, _ long: Int, _ note: Int, _ isOne: Bool) throws {
        let line = try sheet([(0, "B4:1")]).engraved(theEngraver).piece.lines[0]
        for top in line.staves { #expect(line.isLedger(.init(note: note, x1: 1000, y1: top + below, x2: 1000 + long, y2: top + below + slant, width: 20)) == isOne) }
    }

    /// Stems and bar lines are no ledger lines, whatever is hidden.
    @Test func otherStrokesAreNone() throws {
        let piece = try sheet([(0, "A5:4 B4:4 A5:4 B4:4")]).engraved(theEngraver).piece, line = piece.lines[0], others = line.strokes.filter { !line.isLedger($0) }
        #expect(!others.isEmpty && others.allSatisfy { piece.hidden(under: $0, in: line, line.heads, Set(piece.notes.indices)) == nil })
    }
}
