import Foundation
import Testing

/// Pieces and the passages of them: what comes in the training, how a part is played by itself, what is kept and how it is printed. All music is made up.
@MainActor struct PiecesTests {
    init() { begin() }

    private let twoBars = "C4:4 D4:4 E4:4 F4+A4:4 | G4:8 F4:8 E4:8 D4:8 C4:8 D4:8 E4:8 F4:8"

    private func piece(_ right: String, _ left: String? = nil, title: String = "Little tune") -> Work {
        let own = Work(id: Pieces.newID(), sheet: sheet([(0, right)] + (left.map { [(1, $0)] } ?? []), title: title), source: .hand)
        Pieces.shared.save(own)
        return own
    }

    // MARK: What comes

    /// All of a short piece: in its own key, from memory, then in the other 14. Bars of a longer one come within it as well, at the end.
    @Test func keysOfAPassage() throws {
        let short = piece(twoBars), whole = try #require(Pieces.shared.add(0..<2, of: short.id))
        #expect(Pieces.shared.items.count == 16 && Set(Pieces.shared.items).count == 16)
        #expect(Pieces.shared.items.prefix(2) == ["\(whole.id):7", "\(whole.id):heart"])
        let long = piece(Array(repeating: twoBars, count: 3).joined(separator: " | "), title: "Longer tune"), some = try #require(Pieces.shared.add(1..<5, of: long.id))
        let own = Pieces.shared.items(of: some, long)
        #expect(own.count == 17 && own.last == "\(some.id):in")
        #expect(Pieces.shared.name(own[0]) == "Longer tune, bars 2 to 5 in C", "\(Pieces.shared.name(own[0]) ?? "")")
        // The same bars again are the same passage.
        #expect(Pieces.shared.add(1..<5, of: long.id)?.id == some.id && Pieces.shared[long.id]?.excerpts.count == 1)
    }

    /// The theme in both hands is a passage of its own beside the one as it is written; what is switched off does not come.
    @Test func bothHandsOneOctaveApart() throws {
        let own = piece(twoBars), plain = try #require(Pieces.shared.add(0..<2, of: own.id)), both = try #require(Pieces.shared.add(0..<2, of: own.id, apart: 1))
        #expect(plain.id != both.id)
        #expect(Pieces.shared[own.id]?.name(both) == "Little tune, both hands one octave apart")
        let sheet = try Pieces.shared.sheet("\(both.id):7")
        for bar in sheet.bars {
            let keys = [0, 1].map { staff in bar.voices.filter { $0.staff == staff }.flatMap { $0.events.map { $0.pitches.map(\.key) } } }
            #expect(!keys[0].isEmpty && keys[0] == keys[1].map { $0.map { $0 + 12 } }, "\(keys)")
        }
        #expect(Pieces.shared.items.count == 32)
        var changed = try #require(Pieces.shared[own.id])
        changed.excerpts[0].isOn = false
        Pieces.shared.save(changed)
        #expect(Pieces.shared.items.count == 16 && Pieces.shared.items.allSatisfy { $0.hasPrefix(both.id + ":") })
        let session = Sitting(.passages, with: Settings())
        #expect(session.reader.passages.allSatisfy { $0.caption?.hasPrefix("Little tune, both hands one octave apart") == true }, "\(session.reader.passages.map { $0.caption ?? "" })")
        session.hand.go(Clock.now + 20)
        #expect(try #require(session.reader.accuracy) > 0.8)
        session.reader.stop()
    }

    /// A passage with notes for two hands begins with both; with the right one by itself only where the player wants the hands apart.
    @Test(arguments: [false, true]) func handsTogetherAtFirst(isApart: Bool) throws {
        PieceTurns.shared.rules.apart = isApart
        let own = piece("E4:4 F4:4 G4:4 E4:4 | D4:4 E4:4 F4:4 D4:4 | C4:4 E4:4 G4:4 E4:4 | D4:4 F4:4 C4:2", "C3:2 E3:2 | G2:2 B2:2 | C3:2 E3:2 | G2:2 C3:2")
        try #require(Pieces.shared.add(1..<4, of: own.id))
        let session = Sitting(.passages, with: Settings()), first = try #require(session.reader.passages.first)
        #expect(first.caption?.contains("right hand alone") == isApart && first.hand == (isApart ? 0 : nil), "\(first.caption ?? "")")
        #expect(Set(first.piece.notes.indices.filter { first.isPlayed($0) && first.piece.notes[$0].key > 0 }.map { first.piece.notes[$0].staff }) == (isApart ? [0] : [0, 1]))
        session.hand.go(Clock.now + 30)
        #expect(try #require(session.reader.accuracy) > 0.8)
        session.reader.stop()
    }

    // MARK: A part by itself

    private func play(_ own: Work, isFree: Bool = false, pushes: Bool = false, _ seconds: Double, until isDone: (SightReader) -> Bool) -> Sitting {
        let session = Sitting(.passages, with: Settings(), .init(id: own.id, bars: own.sheet.bars.indices, tempo: 80, isFree: isFree, pushes: pushes))
        session.hand.go(Clock.now + seconds) { isDone(session.reader) }
        return session
    }

    /// Once with the metronome: it ends by itself and says how it went.
    @Test func onceWithTheMetronome() throws {
        let own = piece(twoBars), session = play(own, 40) { $0.phase == .stopped }
        #expect(session.reader.phase == .stopped)
        #expect(try #require(session.reader.accuracy) > 0.9)
        #expect(Pieces.shared[own.id]?.plays.keys.sorted() == [0, 1])
        #expect(session.reader.report?.isEmpty == false && session.reader.report?.hasPrefix("Free tempo") == false, "\(session.reader.report ?? "nothing")")
    }

    /// Pushed: after a clean one it goes on faster, and the fastest clean tempo is kept.
    @Test func fasterWhenItWasClean() throws {
        let own = piece(twoBars), session = play(own, pushes: true, 60) { $0.report?.contains("clean at 80, now 86") == true }
        #expect(session.reader.report?.contains("clean at 80, now 86") == true, "\(session.reader.report ?? "nothing")")
        session.reader.stop()
        let part = SightReader.Part(id: own.id, bars: 0..<2, tempo: 80, pushes: true)
        #expect(Speeds.shared.best[part.speed + ":0"]?.tempo == 80, "\(Speeds.shared.best)")
    }

    // MARK: Exercises of a few bars

    /// Some bars of a piece are an exercise of their own: it stands in Technique, its minutes count there, and what happens to one changes nothing in the other.
    @Test func exerciseOfAFewBars() throws {
        let own = piece(Array(repeating: twoBars, count: 3).joined(separator: " | ")), few = own.exercise(1..<4), other = own.exercise(0..<1)
        [few, other].forEach(Pieces.shared.save)
        #expect(few.title == "Bars 2 to 4 of Little tune" && other.title == "Bar 1 of Little tune", "\(few.title), \(other.title)")
        #expect(few.sheet.bars.map(\.notes) == own.sheet.bars[1..<4].map(\.notes) && few.excerpts.map(\.bars) == [0..<3])
        #expect(Pieces.shared.listed.map(\.id) == [own.id] && Set(Pieces.shared.exercises.map(\.id)) == [few.id, other.id])

        let passage = try #require(few.excerpts.first).id, whole = try #require(Pieces.shared.add(1..<4, of: own.id)).id
        #expect(Area(subject: .passages, part: passage).home == .technique && Area(subject: .passages, part: whole).home == .passages)

        Pieces.shared.delete(few.id)
        #expect(Pieces.shared.exercises.map(\.id) == [other.id] && Pieces.shared[own.id]?.sheet == own.sheet)
    }

    /// Pieces, passages and exercises are there after a new start.
    @Test func readAgain() throws {
        let folder = scratch.appending(path: UUID().uuidString)
        Pieces.shared = Pieces(folder)
        let own = piece(twoBars)
        Pieces.shared.add(0..<1, of: own.id, apart: 2)
        Pieces.shared.save(own.exercise(1..<2))
        Pieces.shared.keep(Data("4".utf8), "fingers", of: own.id)
        Pieces.shared.flush()
        let again = Pieces(folder)
        #expect(Set(again.all.map(\.id)) == Set(Pieces.shared.all.map(\.id)) && again.all.count == 2)
        #expect(again[own.id] == Pieces.shared[own.id] && again.items == Pieces.shared.items)
        #expect(again.kept(own.id, "fingers") == Data("4".utf8))
        again.delete(own.id); again.flush()
        #expect(Pieces(folder).listed.isEmpty && Pieces(folder).kept(own.id, "fingers") == nil)
    }

    // MARK: Print

    private func printed(_ paper: PrintedScore.Paper = .a4, _ size: Double = PrintedScore.size, fingers: [String: String] = [:], numbers: BarNumbers = .lines, times: Int = 48) throws -> PrintedScore {
        let right = Array(repeating: twoBars, count: times).joined(separator: " | "), left = Array(repeating: "C3:2 G3:2 | E3:2 C3:2", count: times).joined(separator: " | ")
        return try PrintedScore(sheet([(0, right), (1, left)], title: "Little tune").written(over: nil), title: "Little tune", composer: "", paper: paper, size: size, fingers: fingers, numbers: numbers)
    }

    /// Every bar is on the pages of each paper; a small staff needs fewer of them than a large one, and the booklet lays them two on a side.
    @Test func papersAndSizes() throws {
        for paper in PrintedScore.Paper.allCases {
            let own = try printed(paper)
            #expect(own.missing.isEmpty && own.lines.reduce(0) { $0 + $1.bars.count } == 96 && own.pages.joined().count == own.lines.count, "\(paper)")
            #expect(own.sides.allSatisfy { $0.count == (paper == .booklet ? 2 : 1) } && Set(own.sides.joined().compactMap { $0 }) == Set(own.pages.indices), "\(paper): \(own.sides)")
            #expect(try own.pdf().prefix(5) == Data("%PDF-".utf8))
        }
        func staves(_ size: Double) throws -> Set<Double> { Set(try printed(.a4, size).lines.flatMap { line in line.rows.map { (Double(($0.upperBound - $0.lowerBound) * line.scale) * 10).rounded() / 10 } }) }
        #expect(try printed(.a4, 5).pages.count < printed(.a4, 10).pages.count)
    }

    /// Each size that can be chosen is printed as high as it says, whatever was printed before it, and no line is wider than the page.
    @Test func everyStaffSize() throws {
        let sizes = Array(stride(from: PrintedScore.sizes.lowerBound, through: PrintedScore.sizes.upperBound, by: 0.5)), width = PrintedScore.Paper.a4.page.width - 2 * PrintedScore.side
        #expect(sizes.count == 11)
        for size in sizes + sizes.reversed() {
            let own = try printed(.a4, size, times: 12), staves = Set(own.lines.flatMap { line in line.rows.map { (Double(($0.upperBound - $0.lowerBound) * line.scale) * 10).rounded() / 10 } })
            #expect(staves == [size] && own.missing.isEmpty)
            #expect(own.lines.allSatisfy { $0.staves[1] > $0.staves[0] && $0.bars.last!.upperBound * $0.scale < 1.01 * width && $0.bars.last!.upperBound * $0.scale > 0.95 * width }, "\(size) mm: \(own.lines.map { $0.bars.last!.upperBound * $0.scale }) of \(width)")
        }
    }

    /// A finger that is written to a note stands in print, at that note.
    @Test func fingeringInPrint() throws {
        func count(_ score: PrintedScore) -> Int { score.lines.reduce(0) { $0 + $1.groups.count { $0.kind == "fing" } } }
        let plain = try printed(), line = try #require(plain.pages[0].first), box = try #require(plain.lines[line.line].marks.first { plain.lines[line.line].groups[$0.group].kind == "notehead" }?.box), scale = plain.lines[line.line].scale
        let at = CGPoint(x: PrintedScore.side + box.midX * scale, y: line.y + box.midY * scale), note = try #require(plain.note(at: at, on: 0))
        #expect(note.place.hasPrefix("0:0:"), "\(note.place)")
        #expect(plain.note(at: CGPoint(x: 5, y: 5), on: 0) == nil)
        #expect(count(plain) == 0)
        #expect(try count(printed(fingers: [note.place: "4"])) == 1)
    }

    /// The numbers of the bars in print: of each line but the first, of every bar, none.
    @Test func numbersInPrint() throws {
        func numbers(_ kind: BarNumbers) throws -> [Int] { try printed(numbers: kind).lines.flatMap { $0.groups.filter { $0.kind == "mNum" && !$0.words.isEmpty } }.compactMap { Int($0.words) } }
        let lines = try printed().lines, begins = lines.dropLast().reduce(into: [1]) { $0.append($0.last! + $1.bars.count) }
        #expect(lines.count > 2)
        #expect(try numbers(.lines) == Array(begins.dropFirst()))
        #expect(try numbers(.bars).count > 75)
        #expect(try numbers(.none).isEmpty)
    }
}
