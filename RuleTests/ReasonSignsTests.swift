import Foundation
import Testing

/// The signs beside yellow and red notes: what they say, where they find room, and what a tap among them means.
@MainActor struct ReasonSignsTests {
    init() { begin() }

    typealias Row = SightReader.Row
    typealias Entry = SightReader.Row.Entry

    // MARK: Where a sign stands

    /// Two staves, 40 high each, in a line of music of 300 by 1000 points with a little room above and below it.
    private static let page = CGRect(x: 0, y: -10, width: 1000, height: 320), upper = CGRect(x: 0, y: 100, width: 1000, height: 40), lower = CGRect(x: 0, y: 200, width: 1000, height: 40)

    private func entry(_ at: Double, _ slips: [Passage.Slip] = [.late], staff: Int = 0, place: Int? = 0, mark: Mark = .off, _ info: String = "late") -> Entry {
        Entry(slips: slips, info: [info], mark: mark, staff: staff, left: at - 6, right: at + 6, place: place)
    }
    private func signs(_ entries: [Entry], among obstacles: [CGRect] = [], staves: [Double] = [100, 200]) -> [Row.Sign] {
        Row.signs(entries, high: 15, among: obstacles, staves: staves, staff: 40, in: Self.page)
    }
    /// From top to bottom of the page, or a part of it.
    private func wall(_ from: Double, _ to: Double, top: Double = -10, bottom: Double = 310) -> CGRect { CGRect(x: from, y: top, width: to - from, height: bottom - top) }

    /// Of the right hand close above its staff, of the left one close below.
    @Test func aSignStandsOverOrUnderItsNote() throws {
        let up = try #require(signs([entry(500)]).first), down = try #require(signs([entry(500, staff: 1)]).first)
        #expect(up.box.midX == 500 && up.box.maxY < 100 && up.box.maxY > 95 && up.box.height == 15 && up.last == nil)
        #expect(down.box.midX == 500 && down.box.minY > 240 && down.box.minY < 245)
    }
    @Test func itKeepsClearOfWhatIsWritten() throws {
        let stem = CGRect(x: 495, y: 60, width: 10, height: 40), box = try #require(signs([entry(500)], among: [stem]).first).box
        #expect(box.maxY < 60 && box.maxY > 50 && box.midX == 500)
    }
    /// A word over the note, and above it no room: a little to the side is better than far away.
    @Test func itGoesALittleToTheSide() throws {
        let box = try #require(signs([entry(500)], among: [wall(504, 540, bottom: 100)]).first).box
        #expect(box.maxX <= 503 && box.minX > 480 && box.maxY < 100)
    }
    @Test(arguments: [3.0, 998]) func itStaysOnThePage(_ at: Double) throws {
        let box = try #require(signs([entry(at)]).first).box
        #expect(box.minX >= 0 && box.maxX <= 1000)
    }
    @Test func severalReasonsStandSideBySide() throws {
        let own = try #require(signs([entry(500, [.late, .loud])]).first), boxes = own.slips.map(\.box)
        #expect(own.slips.map(\.slip) == [.late, .loud] && boxes[0].minY == boxes[1].minY && boxes[0].maxX < boxes[1].minX && own.box.midX == 500)
    }
    @Test func whereThatIsTooWideTheyStandOverEachOther() throws {
        let boxes = try #require(signs([entry(500, [.late, .loud])], among: [wall(0, 488), wall(512, 1000)]).first).slips.map(\.box)
        #expect(boxes.count == 2 && boxes[0].minX == boxes[1].minX && boxes[0].maxY < boxes[1].minY && boxes[1].maxY < 100)
    }
    /// The words name both.
    @Test func whereOnlyOneHasRoomTheFirstStandsForBoth() throws {
        let own = try #require(signs([entry(500, [.late, .loud])], among: [wall(0, 488), wall(512, 1000), wall(488, 512, top: -10, bottom: 75), wall(488, 512, top: 100)]).first)
        #expect(own.slips.map(\.slip) == [.late] && own.info == ["late"])
    }
    /// Above it there is none: then in the gap between the staves, and only at last on the lines.
    @Test func withoutRoomOnItsSideItStandsBetweenTheStaves() throws {
        let up = try #require(signs([entry(500)], among: [wall(0, 1000, bottom: 99)]).first).box, down = try #require(signs([entry(500, staff: 1)], among: [wall(0, 1000, top: 241)]).first).box
        #expect(up.minY > 140 && up.maxY < 200 && down.minY > 140 && down.maxY < 200)
    }
    @Test func atLastItStandsOnTheLines() throws {
        let box = try #require(signs([entry(500)], among: [wall(0, 1000, bottom: 99), wall(0, 1000, top: 141)], staves: [100]).first).box
        #expect(Self.upper.contains(box))
    }
    /// A gap a little farther off is better than the lines.
    @Test func itStandsOnTheLinesOnlyWhereThereIsNoGap() throws {
        let box = try #require(signs([entry(500)], among: [wall(0, 1000, bottom: 99), wall(0, 1000, top: 141, bottom: 185), wall(0, 1000, top: 205)], staves: [100]).first).box
        #expect(box.minY > 185 && box.maxY < 205)
    }
    @Test func inANarrowGapItIsSmaller() throws {
        let box = try #require(signs([entry(500, [.extra])], among: [wall(0, 492.5), wall(507.5, 1000)]).first).box
        #expect(box.height == 12 && box.minX >= 492.5 && box.maxX <= 507.5)
    }
    @Test func twoSignsDoNotLieOnEachOther() {
        let boxes = signs([entry(500, [.late]), entry(504, [.loud], place: 1), entry(508, [.late], staff: 1)]).map(\.box)
        #expect(boxes.count == 3 && !boxes[0].intersects(boxes[1]) && boxes[1].maxY < 100 && boxes[2].minY > 240)
    }

    // MARK: Notes that share a sign

    @Test func notesWithTheSameReasonShareOneSign() throws {
        let all = signs([entry(100, place: 0, "1"), entry(200, place: 1, "2"), entry(300, place: 2, "3")]), own = try #require(all.first)
        #expect(all.count == 1 && own.last == 306 && own.info == ["1", "2", "3"] && own.box.maxX < 115)
        #expect(own.whole.maxX == 306 && own.whole.minX == own.box.minX)
    }
    @Test func otherReasonsAnotherHandOrAGapEndTheLine() {
        #expect(signs([entry(100), entry(200, [.early], place: 1)]).count == 2)
        #expect(signs([entry(100), entry(200, place: 1, mark: .wrong)]).count == 2)
        #expect(signs([entry(100), entry(200, staff: 1, place: 1)]).count == 2)
        #expect(signs([entry(100), entry(200, place: 2)]).count == 2)
        #expect(signs([entry(100), entry(200, place: nil)]).count == 2)
        #expect(signs([entry(100, place: nil), entry(200, place: nil)]).count == 2)
    }
    /// Between two notes off the beat lies one on it, which is right.
    @Test func evenInPlaceOfSwungGoesOverTheNotesOnTheBeat() {
        #expect(signs([entry(100, [.even]), entry(200, [.even], place: 2)]).count == 1)
        #expect(signs([entry(100, [.even]), entry(200, [.even], place: 3)]).count == 2)
    }
    @Test func whereTheLineHasNoRoomEachNoteHasItsSign() {
        let all = signs([entry(100, place: 0, "1"), entry(200, place: 1, "2")], among: [wall(145, 155)])
        #expect(all.map(\.info) == [["1"], ["2"]] && all.allSatisfy { $0.last == nil })
    }
    /// Nothing is left unsaid: the sign beside it says it too, if there is one that of the same hand.
    @Test func whatHasNoRoomAtAllIsSaidBesideIt() {
        let first = entry(100, [.late], "1"), other = entry(200, [.loud], staff: 1, "2"), none = entry(700, [.early], place: 5, "3")
        #expect(signs([first, other, none], among: [wall(400, 1000)]).map(\.info) == [["1", "3"], ["2"]])
        #expect(signs([other, none], among: [wall(400, 1000)]).map(\.info) == [["2", "3"]])
        #expect(signs([none], among: [wall(400, 1000)]).isEmpty)
    }
    @Test func withoutMistakesThereIsNoSign() { #expect(signs([]).isEmpty) }

    // MARK: How a reason looks

    @Test(arguments: [(Passage.Slip.late, 1.2), (.upEarly, 1.4), (.extra, 1), (.key("C", isSign: false), 1), (.key("C♯", isSign: false), 1.3), (.key("C♯", isSign: true), 1)]) func howWideASignIs(_ slip: Passage.Slip, _ width: Double) { #expect(slip.width == width) }
    /// Two naturals of a chord are one sign, two letters are two.
    @Test func whatLooksAlikeIsOneSign() {
        #expect(Passage.Slip.key("C♮", isSign: true).look == Passage.Slip.key("F♮", isSign: true).look && Passage.Slip.key("C♮", isSign: true).look != Passage.Slip.key("C♯", isSign: true).look)
        #expect(Passage.Slip.key("C♯", isSign: false).look != Passage.Slip.key("F♯", isSign: false).look && Passage.Slip.late.look == .late)
    }
    @Test func nineReasonsAreSaidInSevenLines() {
        func sign(_ count: Int) -> Row.Sign { .init(slips: [], mark: .off, staff: 0, last: nil, info: (1...count).map(String.init)) }
        #expect(sign(7).lines == ["1", "2", "3", "4", "5", "6", "7"] && sign(7).more == nil)
        #expect(sign(9).lines == ["1", "2", "3", "4", "5", "6"] && sign(9).more == "and 3 more")
    }

    // MARK: On a page that was played

    /// A piece of two bars as the hand has played it: some keys otherwise, the rest as written.
    private func played(_ right: String = "C5:4 D5:4 E5:4 F5:4 | G5:1", _ change: @escaping (_ key: Int, _ hit: Hit) -> [Hit]) -> Row {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, right), (1, "C3:2 G3:2 | C3:1")]), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<work.sheet.bars.count, tempo: 60)), first = own.reader.passages[0]
        own.hand.change = { _, _, key, hit in change(key, hit) }
        own.hand.go(Clock.now + 200) { own.reader.phase == .stopped }
        return row(first, first.piece.lines[0])
    }
    private func row(_ passage: Passage, _ line: Piece.Line) -> Row {
        Row(id: 0, passage: passage, line: line, drawing: Drawing(line, of: passage.piece), edges: line.edges)
    }
    private func note(_ key: Int, _ row: Row) throws -> Int { try #require(row.passage.piece.notes.firstIndex { $0.key == key }) }
    /// Points in a unit of the engraving.
    private let scale = 0.05
    private func wide(_ row: Row) -> Double { (row.drawing.heads.values.map(\.x).max() ?? 0) + 2000 }

    @Test func aWrongKeyHasItsSignAtTheNoteAndARightOneNone() throws {
        let row = played { key, hit in key == 74 ? [Hit(key: 76, on: hit.on, off: hit.off)] : [hit] }, all = row.reasons(scale), own = try #require(all.first)
        let x = try #require(row.drawing.heads[note(74, row)]).x
        #expect(all.count == 1 && own.staff == 0 && own.mark == .wrong && own.info.joined().contains("E"), "\(all)")
        #expect(own.left < scale * (400 + x) && own.right > scale * (400 + x) && own.place == 1)
        #expect(row.signs(scale, scale * (400 + wide(row))).count == 1)
        #expect(played { _, hit in [hit] }.reasons(scale).isEmpty)
    }
    @Test func theLeftHandHasItsOwn() throws {
        let all = played { key, hit in key == 55 || key == 76 ? [Hit(key: key + 1, on: hit.on, off: hit.off)] : [hit] }.reasons(scale)
        #expect(all.map(\.staff) == [0, 1] && all.map(\.place) == [2, 1])
    }
    /// A chord that comes late is late once, and not once for each of its notes.
    @Test func ofAChordEachReasonStandsOnce() throws {
        let all = played("C4+E4+G4:4 D5:4 E5:4 F5:4 | G5:1") { key, hit in [60, 64, 67].contains(key) ? [Hit(key: key, on: hit.on + 0.3, off: hit.off + 0.3)] : [hit] }.reasons(scale)
        #expect(all.map(\.slips) == [[.late]] && all.first?.place == 0)
    }
    /// A wrong key in the first bar and one in the last: each has its sign in its own line.
    @Test func eachLineHasItsOwnSigns() throws {
        let plain = Array(repeating: "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8", count: 10), text = (["A5:4 r:4 r:2"] + plain + ["r:2 r:4 B5:4"]).joined(separator: " | ")
        let first = played(text) { key, hit in key == 81 || key == 83 ? [Hit(key: key + 2, on: hit.on, off: hit.off)] : [hit] }, lines = first.passage.piece.lines
        try #require(lines.count > 1)
        let counts = lines.map { row(first.passage, $0).reasons(scale).count }
        #expect(counts == [1] + Array(repeating: 0, count: lines.count - 2) + [1], "\(counts)")
    }
    /// The player says first how it went.
    @Test func beforeTheOwnVerdictThereIsNoSign() {
        let row = played { key, hit in key == 72 ? [Hit(key: 73, on: hit.on, off: hit.off)] : key == 76 ? [hit, Hit(key: 90, on: hit.on + 0.5, off: hit.on + 0.6)] : [hit] }
        #expect(row.reasons(scale).count == 2)
        row.passage.isWithheld = true
        #expect(row.reasons(scale).isEmpty)
    }
    /// By ear they would tell the answer, also of the first note, which stands there from the beginning.
    @Test func byEarNoSignStandsThere() throws {
        let own = try Sitting(.byEar, #"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:6"],"tempo":120,"isFree":false,"first":"Always"}}"#)
        own.hand.change = { _, _, key, hit in [Hit(key: key + 1, on: hit.on, off: hit.off)] }
        own.hand.go(Clock.now + 200) { own.reader.report != nil }
        let passage = try #require(own.reader.passages.first { !$0.reasons.isEmpty })
        #expect(try #require(passage.tapping).shown > 0)
        #expect(row(passage, passage.piece.lines[0]).reasons(scale).isEmpty)
    }
    /// Two keys at once are one mistake to the eye; they belong to no note.
    @Test func keysTooManyStruckTogetherAreOneSign() throws {
        let all = played { key, hit in key == 76 ? [hit, Hit(key: 90, on: hit.on + 0.5, off: hit.on + 0.6), Hit(key: 90 + 1, on: hit.on + 0.51, off: hit.on + 0.6)] : [hit] }.reasons(scale).filter { $0.place == nil }
        #expect(all.count == 1, "\(all)")
    }

    // MARK: Taps

    /// The line of music stands 50 from the left and 300 from the top.
    private func told(_ row: Row) -> (told: Told, id: UUID, signs: [CGRect]) {
        let told = Told(), id = UUID(), frame = CGRect(x: 50, y: 300, width: scale * (400 + wide(row)), height: 200)
        told.lines[id] = (row, wide(row), frame)
        told.marked[id] = (row, wide(row), frame)
        return (told, id, row.signs(scale, frame.width).map { $0.whole.offsetBy(dx: 50, dy: 300) })
    }
    private func twoMistakes() -> Row { played { key, hit in key == 72 || key == 77 ? [Hit(key: key + 1, on: hit.on, off: hit.off)] : [hit] } }

    @Test func aTapOpensASignAndTheNextOneClosesIt() throws {
        let (told, _, signs) = told(twoMistakes())
        try #require(signs.count == 2)
        func tap(_ box: CGRect) { told.tap(CGPoint(x: box.midX, y: box.midY)) }
        tap(signs[0])
        #expect(told.open?.sign.box.offsetBy(dx: 50, dy: 300) == signs[0])
        tap(signs[1])
        #expect(told.open?.sign.box.offsetBy(dx: 50, dy: 300) == signs[1])
        tap(signs[1])
        #expect(told.open == nil)
        tap(signs[0])
        told.close()
        #expect(told.open == nil)
    }
    /// The same mistake at the same place of another line is another sign.
    @Test func aSignOfAnotherLineOpensInItsPlace() throws {
        let row = twoMistakes(), (told, _, signs) = told(row), other = UUID(), box = try #require(signs.first)
        told.lines[other] = (row, wide(row), CGRect(x: 50, y: 700, width: scale * (400 + wide(row)), height: 200))
        told.tap(CGPoint(x: box.midX, y: box.midY))
        told.tap(CGPoint(x: box.midX, y: box.midY + 400))
        #expect(told.open?.line == other)
    }
    /// A finger is not a needle.
    @Test(arguments: [(21.0, true), (23, false)]) func aTapBesideASignIsMeantForIt(_ far: Double, _ opens: Bool) throws {
        let (told, _, signs) = told(twoMistakes()), box = try #require(signs.first)
        told.tap(CGPoint(x: box.midX, y: box.minY - far))
        #expect((told.open != nil) == opens)
    }
    @Test func aTapElsewhereClosesWhatIsOpen() throws {
        let (told, _, signs) = told(twoMistakes()), box = try #require(signs.first)
        told.tap(CGPoint(x: box.midX, y: box.midY))
        told.tap(CGPoint(x: box.midX, y: box.midY - 200))
        #expect(told.open == nil)
    }
    @Test func theWordsGoWithTheMusicThatIsScrolled() throws {
        let (told, id, signs) = told(twoMistakes()), to = CGRect(x: 50, y: 100, width: 600, height: 200)
        told.move(id, to)
        #expect(told.open == nil)
        told.tap(CGPoint(x: signs[0].midX, y: signs[0].midY))
        told.move(UUID(), to)
        #expect(told.open?.frame.minY == 300)
        told.move(id, to)
        #expect(told.open?.frame == to)
    }

    // MARK: The player points out the mistakes

    private func asked(marking: Bool = true) -> OwnVerdict {
        let verdict = OwnVerdict()
        verdict.ask(.passages, Settings(), .init(places: { _ in [] }, judge: { .init(isCorrect: false, mistakes: []) }, goOn: {}))
        if marking { verdict.act(.left) }
        return verdict
    }
    /// Where a place of the engraving lies on the page.
    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 50 + scale * (400 + x), y: 300 + scale * y) }

    @Test func aTapOnANoteMarksItAndAnotherOneTakesTheMarkAway() throws {
        let row = twoMistakes(), (told, _, _) = told(row), verdict = asked(), number = try note(76, row), head = try #require(row.drawing.heads[number])
        #expect(told.marks(point(head.x + 60, head.y), for: verdict) && verdict.marks == [.init(note: number, tick: 960, staff: 0)])
        #expect(told.marks(point(head.x, head.y), for: verdict) && verdict.marks.isEmpty && told.open == nil)
    }
    /// Where one hand played alone, the notes of the other one were no mistake of the player: a tap on them marks none of them.
    @Test(arguments: [(nil, 76, true), (nil, 48, true), (0, 76, true), (0, 48, false), (1, 76, false), (1, 48, true)] as [(Int?, Int, Bool)]) func onlyANoteThatWasToBePlayedIsMarked(_ hand: Int?, _ key: Int, _ isMarked: Bool) throws {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, "C5:4 D5:4 E5:4 F5:4"), (1, "C3:2 G3:2")]), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<1, tempo: 60, hand: hand)), first = own.reader.passages[0], row = row(first, first.piece.lines[0])
        let (told, _, _) = told(row), verdict = asked(), number = try note(key, row), head = try #require(row.drawing.heads[number])
        #expect(told.marks(point(head.x, head.y), for: verdict))
        #expect(verdict.marks.compactMap(\.note) == (isMarked ? [number] : []))
    }
    /// A mark is taken away by a tap near it, also where a note is a little nearer.
    @Test func aMarkThatStandsThereComesFirst() throws {
        let row = twoMistakes(), (told, _, _) = told(row), verdict = asked(), head = try #require(row.drawing.heads[note(74, row)]), extra = OwnVerdict.Place(note: nil, tick: 480, staff: 0)
        let at = try #require(row.middle(of: extra)), near = CGPoint(x: head.x, y: head.y + 0.45 * (at.y - head.y))
        verdict.mark(extra)
        #expect(told.marks(point(near.x, near.y), for: verdict) && verdict.marks.isEmpty)
    }
    /// Far from every note: a key too many, in the staff that is nearest, at its moment.
    @Test(arguments: [0, 1]) func aTapBesideTheNotesIsAKeyTooMany(_ staff: Int) throws {
        let row = twoMistakes(), (told, _, _) = told(row), verdict = asked()
        let from = try #require(row.drawing.heads[note(staff == 0 ? 74 : 48, row)]), to = try #require(row.drawing.heads[note(staff == 0 ? 76 : 55, row)])
        #expect(told.marks(point((from.x + to.x) / 2, Double(row.line.staves[staff]) + (staff == 0 ? -700 : 1500)), for: verdict))
        let place = try #require(verdict.marks.first)
        #expect(place.note == nil && place.staff == staff && place.tick > (staff == 0 ? 480 : 0) && place.tick < 960)
        #expect(row.middle(of: place) != nil)
    }
    @Test func beyondTheMusicATapMarksNothing() {
        let (told, _, _) = told(twoMistakes()), verdict = asked()
        #expect(told.marks(CGPoint(x: 100, y: 900), for: verdict) && verdict.marks.isEmpty)
    }
    /// Then it is meant for a sign.
    @Test func beforeThePlayerMarksATapIsNoMark() {
        let row = twoMistakes(), (told, _, _) = told(row)
        #expect(!told.marks(point(1000, 1000), for: asked(marking: false)) && !told.marks(point(1000, 1000), for: OwnVerdict()))
    }
    /// A mark of another line is not drawn in this one.
    @Test func aMarkStandsInItsLineAlone() throws {
        let row = twoMistakes(), number = try note(76, row), head = try #require(row.drawing.heads[number])
        #expect(row.middle(of: .init(note: number)) == CGPoint(x: 400 + head.x, y: head.y) && row.middle(of: .init(note: 999)) == nil)
        #expect(row.middle(of: .init(note: nil, tick: Int(row.line.end))) == nil)
        let up = try #require(row.middle(of: .init(note: nil, tick: 480, staff: 0))), down = try #require(row.middle(of: .init(note: nil, tick: 480, staff: 1)))
        #expect(up.x == down.x && up.y < Double(row.line.staves[0]) && down.y > Double(row.line.staves.last!) + 720)
    }
}
