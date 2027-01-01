import Foundation
import Testing

/// The page on which a piece is learned in cycles: what each row says, which step is next, what is played for it, and what it leaves with the piece.
@MainActor struct LearningStepsTests {
    typealias Play = Work.Play
    init() {
        begin()
        Pieces.shared.freely = nil
        (turns.today, Speeds.shared.today) = ({ 0 }, { 0 })
    }
    private var turns: PieceTurns { .shared }

    /// Sixteen bars of four notes at 100, in two sections of eight, with these plays and this way.
    private func piece(_ plays: [Int: [Play]] = [:], _ way: Way = Way(), tempo: Int = 100) -> Work {
        var piece = Work(id: Pieces.newID(), sheet: sheet([(0, Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 16).joined(separator: " | "))]), source: .hand)
        (piece.sheet.tempo, piece.plays, piece.way) = (tempo, plays, way)
        piece.way!.begins = [8]
        return piece
    }
    private func every(_ plays: [Play]) -> [Int: [Play]] { Dictionary(uniqueKeysWithValues: (0..<16).map { ($0, plays) }) }
    private func one(_ share: Double, slow: Int = 0) -> Way.Reading { .init(day: 0, share: share, slow: slow) }
    private func way(_ readings: [Way.Reading] = [], wholes: [Way.Reading] = [], frees: [Way.Reading] = []) -> Way {
        var way = Way()
        (way.readings, way.wholes, way.frees) = (readings, wholes, frees)
        return way
    }
    private func steps(_ piece: Work) -> LearningSteps { LearningSteps(piece: piece) }
    /// The next step of the cycle is played, with this share, errors in these bars, and the tempo of each bar.
    private func play(_ piece: Work, _ share: Double = 1, errors: Set<Int> = []) throws {
        let now = try #require(Pieces.shared[piece.id]), step = turns.step(try #require(turns.turn(now).left.first), of: now, Settings())
        turns.count(step, .init(share: share, errors: errors, tempos: step.kind == .free ? now.sheet.bars.map { _ in 70 } : [], clean: step.kind.bars == nil ? nil : step.tempo))
    }
    private func right(_ days: Int...) -> [Play] { days.map { Play(share: 1, day: $0) } }

    // MARK: The rows

    @Test func aNewPieceBeginsWithTheWholeInFreeTempo() {
        let own = steps(piece())
        #expect(own.standing == "Cycle 1" && own.hard.isEmpty && own.tempos == nil)
        #expect(own.whole.map(\.title) == ["The whole piece in free tempo", "The whole piece with the metronome"] && own.whole.map(\.text) == ["Your own tempo, as you like: you say when you are done", "Once, at the tempo that you played in free tempo"])
        #expect(own.sections.map(\.title) == ["Bars 1 to 8", "Bars 9 to 16"] && own.sections.map(\.text) == ["Not practised yet", "Not practised yet"] && own.sections.map(\.kind) == [.section(0..<8), .section(8..<16)])
        #expect((own.whole + own.sections).map(\.isNext) == [true, false, false, false] && (own.whole + own.sections).allSatisfy { !$0.isDone })
    }

    @Test(arguments: [(0, "90% of the notes right"), (1, "90% of the notes right, stopped in 1 bar"), (3, "90% of the notes right, stopped in 3 bars")]) func theFirstReadingTellsWhatItBrought(_ slow: Int, _ words: String) {
        let own = steps(piece([:], way([one(0.9, slow: slow)])))
        #expect(own.whole[0].text == words && own.whole[0].isDone && !own.whole[0].isNext && own.sections.map(\.isNext) == [true, false])
    }

    /// Through a cycle: what was played has its mark, what comes next its sign, the sections with errors say so.
    @Test func theRowsGoThroughACycle() throws {
        let own = piece()
        Pieces.shared.save(own)
        func now() throws -> LearningSteps { steps(try #require(Pieces.shared[own.id])) }
        func signs() throws -> [String] { let now = try now(); return (now.whole + now.sections).map(\.image) }
        try play(own)
        #expect(try signs() == ["checkmark.circle.fill", "circle", "play.circle.fill", "circle"])
        try play(own)
        #expect(try signs() == ["checkmark.circle.fill", "circle", "checkmark.circle.fill", "play.circle.fill"])
        try play(own)
        #expect(try now().standing == "Cycle 2, after 1 cycle of other pieces" && signs() == ["play.circle.fill", "circle", "circle", "circle"])
        try play(own)
        try play(own, 0.9, errors: [9])
        #expect(try signs() == ["checkmark.circle.fill", "checkmark.circle.fill", "checkmark.circle.fill", "play.circle.fill"])
        #expect(try now().whole[1].text == "90% of the notes right" && now().sections.map(\.text) == ["Not practised yet", "Mistakes with the metronome"])
    }

    /// Over 95 % with the metronome it is put away for a week; the day before it says so, and on its day.
    @Test(arguments: [(0, "Put away for now, back in 7 days"), (6, "Put away for now, back in 1 day"), (7, "Put away for now, back today")]) func aPieceThatIsPutAway(_ day: Int, _ words: String) throws {
        let own = piece()
        Pieces.shared.save(own)
        for _ in 0..<5 { try play(own, 0.96) }
        turns.today = { day }
        #expect(steps(try #require(Pieces.shared[own.id])).standing == words)
    }

    /// Another piece has its turn first.
    @Test func itWaitsForOtherPieces() throws {
        let own = piece()
        Pieces.shared.save(own)
        for _ in 0..<3 { try play(own) }
        #expect(turns.turns[own.id]?.rest == 1)
        #expect(steps(try #require(Pieces.shared[own.id])).standing == "Cycle 2, after 1 cycle of other pieces")
    }

    /// A piece as short as a section has no row for the whole, and the section says where the piece stands.
    @Test func aShortPieceIsOneSection() {
        var own = piece()
        (own.sheet, own.way) = (sheet([(0, Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 5).joined(separator: " | "))]), nil)
        #expect(steps(own).whole.isEmpty && steps(own).sections.map(\.kind) == [.section(0..<5)] && steps(own).sections[0].isNext)
    }

    /// A long piece: its rows are there about as soon as its sections are found once, whatever their number.
    @Test func theRowsOfALongPieceComeAtOnce() {
        var piece = piece([:], way([one(1)]))
        piece.sheet = sheet([(0, Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 200).joined(separator: " | "))])
        (piece.way!.begins, piece.plays) = (nil, Dictionary(uniqueKeysWithValues: (0..<200).map { ($0, right(0, 0, 0, 1)) }))
        func seconds(_ work: () -> Int) -> Double {
            (0..<3).map { _ in
                let from = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                #expect(work() > 20)
                return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - from) / 1e9
            }.min()!
        }
        #expect(seconds { let own = steps(piece); return own.sections.count + own.whole.count } < 0.25)
    }

    @Test func aSectionThatHadItsTurnTodaySaysSo() throws {
        let own = piece()
        UserDefaults.standard.set(Data(#"{"\#(own.id)/0-8:own:2:0":{"tempo":88,"day":\#(Speeds.shared.today()),"isOver":true}}"#.utf8), forKey: "lastSpeeds")
        Speeds.shared = Speeds()
        Speeds.shared.today = { 0 }
        defer { Speeds.shared = Speeds(isKept: false) }
        #expect(steps(own).sections[0].text.hasSuffix("; it had its turn today and comes at a steady tempo") && !steps(own).sections[1].text.contains("today"))
        Pieces.shared.save(own)
        let part = try #require(turns.part(of: turns.step(.section(0..<8), of: own, Settings()), Settings()))
        #expect(part.tempo == 88 && !part.pushes && part.repeats)
    }

    /// Below nine tenths, or stopped in, twice of the last three times.
    @Test func hardSpotsTellWhatGoesWrong() {
        var plays = every(right(0, 0, 0))
        plays[2] = [.init(share: 0.5), .init(share: 0.5), .init(share: 1)]
        plays[9] = [.init(share: 0.9, isSlow: true), .init(share: 1, isSlow: true), .init(share: 1)]
        let rows = steps(piece(plays)).hard
        #expect(rows.map(\.title) == ["Bar 3", "Bar 10"] && rows.map(\.text) == ["Goes wrong again and again", "The notes are right, but you stop there"] && rows.map(\.kind) == [.section(2..<3), .section(9..<10)] && rows.allSatisfy { !$0.isNext && !$0.isDone })
    }

    // MARK: What is played

    /// A section begins at 60 % of the piece's tempo and goes up to it. None is slower than ten beats a minute.
    @Test(arguments: [(100, 60), (12, 10)]) func aSectionBeginsWellBelowTheTempo(_ tempo: Int, _ begins: Int) {
        let part = turns.part(8..<16, of: piece(tempo: tempo))
        #expect(part.tempo == begins && part.most == tempo && part.pushes && !part.isFree && !part.asPrinted && part.bars == 8..<16)
    }

    // MARK: The own tempo

    /// From half to twice the usual one; a bar without a tempo has no point.
    @Test func theOwnTempoStandsBesideTheUsualOne() throws {
        var own = piece()
        own.way!.curve = [100, nil, 20, 90, 300, 110]
        let tempos = try #require(steps(own).tempos)
        #expect(tempos.usual == 100 && tempos.points.map(\.bar) == [1, 3, 4, 5, 6] && tempos.points.map(\.tempo) == [100, 50, 90, 200, 110])
    }

    @Test(arguments: [([100, nil, 90], false), ([100, 90, 80], true)]) func twoBarsAreNoLine(_ curve: [Double?], _ isThere: Bool) {
        var own = piece()
        own.way!.curve = curve
        #expect((steps(own).tempos != nil) == isThere)
    }

    // MARK: Where the sections begin

    @Test(arguments: [(4, [0, 4, 8]), (8, [0])]) func aTapOnABarSetsOrRemovesABeginning(_ bar: Int, _ begins: [Int]) { #expect(steps(piece()).begins(turning: bar) == begins) }

    // MARK: What a step leaves with the piece

    /// It has these plays now, and had `before` of each bar when the step began.
    private func after(_ kind: PieceTurns.Kind, _ plays: [Int: [Play]], before: Int = 0, _ way: Way = Way()) throws -> Way {
        let own = piece(plays, way)
        Pieces.shared.save(own)
        turns.finish(turns.step(kind, of: own, Settings()), since: plays.mapValues { Array($0.prefix(before)) }, Settings())
        return try #require(Pieces.shared[own.id]?.way)
    }

    /// A bar with more notes counts for more.
    @Test func eachNoteCountsAlike() throws {
        var own = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | C4:1")]), source: .hand)
        (own.plays, own.way) = ([0: [.init(share: 0.5)], 1: [.init(share: 1)]], Way(begins: [1]))
        Pieces.shared.save(own)
        turns.finish(turns.step(.free, of: own, Settings()), since: [:], Settings())
        #expect(try #require(Pieces.shared[own.id]?.way).readings.map(\.share) == [0.6])
    }

    /// Played twice before the page was left: of a first reading the first time counts, of all else the last.
    @Test func playedTwice() throws {
        let plays = every([.init(share: 1), .init(share: 0.5), .init(share: 0.75)])
        #expect(try after(.free, plays, before: 1).readings.map(\.share) == [0.5])
        #expect(try after(.metronome, plays, before: 1).wholes.map(\.share) == [0.75])
    }

    @Test(arguments: [(8, 0), (9, 1)]) func itCountsWithMoreThanHalfOfTheBars(_ bars: Int, _ count: Int) throws {
        #expect(try after(.free, every(right(0)).filter { $0.key < bars }).readings.count == count)
    }

    @Test func leftWithoutANoteItLeavesNothing() throws { #expect(try after(.free, every(right(0)), before: 1).readings.isEmpty) }

    @Test func theLastTenTimesAreKept() throws {
        let old = (1...10).map { one(Double($0) / 100) }, own = try after(.metronome, every(right(0)), way([one(1)], wholes: old, frees: old))
        #expect(own.wholes.map(\.share) == [0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.1, 1] && own.frees == old)
        #expect(try after(.free, every(right(0)), way([one(1)], wholes: old, frees: old)).frees.map(\.share) == [0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.1, 1])
    }

    /// `first`: the bar with which it began. Nothing of another piece, and none for the bars that were not played.
    @Test(arguments: [(true, 0, [90.0, 100]), (false, 0, nil), (true, 2, [nil, nil, 90, 100])] as [(Bool, Int, [Double?]?)]) func theOwnTempoIsKeptOfThisPiece(_ isIts: Bool, _ first: Int, _ curve: [Double?]?) throws {
        let own = piece(every(right(0)))
        Pieces.shared.save(own)
        Pieces.shared.freely = (isIts ? own.id : "another", first, [90, 100])
        turns.finish(turns.step(.free, of: own, Settings()), since: [:], Settings())
        #expect(try #require(Pieces.shared[own.id]?.way).curve == curve)
    }

    // MARK: The page that a row opens

    @Test func whatAStepBroughtIsKeptOnceItsPageIsClosed() throws {
        var own = piece(), turn = LearningTurn()
        Pieces.shared.save(own)
        func readings() throws -> Int { try #require(Pieces.shared[own.id]).way?.readings.count ?? 0 }
        turn.finish(Settings())
        turn.begin(.free, of: own, Settings())
        #expect(turn.part?.bars == 0..<16 && turn.part?.isFree == true)
        own.plays = every(right(0))
        Pieces.shared.save(own)
        turn.finish(Settings())
        #expect(try readings() == 0, "its page is open")
        turn.part = nil
        turn.finish(Settings())
        #expect(try readings() == 1)
        turn.finish(Settings())
        #expect(try readings() == 1, "once")
    }

    /// "Too easy" and "Too hard" went on to another step on the same page: what was played then is of that one, or, slower than the step or with one hand, of none.
    @Test(arguments: [(PieceTurns.Kind.metronome, 1), (nil, 0)] as [(PieceTurns.Kind?, Int)]) func afterAnotherStepOnTheSamePage(_ kind: PieceTurns.Kind?, _ wholes: Int) throws {
        var own = piece(), turn = LearningTurn()
        Pieces.shared.save(own)
        Pieces.shared.stepped = (.metronome, [:])
        turn.begin(.free, of: own, Settings())
        #expect(Pieces.shared.stepped == nil, "what an earlier page left")
        own.plays = every(right(0))
        Pieces.shared.save(own)
        Pieces.shared.stepped = (kind, [:])
        turn.part = nil
        turn.finish(Settings())
        let way = Pieces.shared[own.id]?.way
        #expect(way?.readings.count == 0 && way?.wholes.count == wholes && Pieces.shared.stepped == nil)
    }

    // MARK: Where the sections begin

    @Test func theBarsAmongWhichSectionsAreSet() {
        let bars = steps(piece()).bars
        #expect(bars.map(\.name) == (1...16).map(String.init) && bars.indices.filter { bars[$0].begins } == [0, 8] && bars.indices.filter { bars[$0].isFirst } == [0])
        #expect(bars[1].spoken == "bar 2" && bars[8].spoken == "bar 9, a section begins")
    }
    @Test func anUpbeatIsNamed() {
        var own = piece()
        own.sheet.bars[0].ticks = 480
        #expect(steps(own).bars.prefix(3).map(\.name) == ["Upbeat", "1", "2"])
    }
    @Test func sectionsOfOnesOwnAndTheSuggestedOnes() throws {
        var own = piece()
        own.way = nil
        Pieces.shared.save(own)
        func now() throws -> Work { try #require(Pieces.shared[own.id]) }
        let suggested = own.sections(of: 4)
        #expect(try steps(now()).isAsSuggested)
        Pieces.shared.setSections([4, 6], of: own.id)
        #expect(try now().sections(of: 4).map(\.lowerBound) == [0, 4, 6] && !steps(now()).isAsSuggested)
        Pieces.shared.setSections(nil, of: own.id)
        #expect(try now().sections(of: 4) == suggested && steps(now()).isAsSuggested)
    }
    /// What was played of it stays.
    @Test func otherSectionsLeaveTheReadings() throws {
        let own = piece([:], way([one(0.9)]))
        Pieces.shared.save(own)
        Pieces.shared.setSections([4], of: own.id)
        #expect(Pieces.shared[own.id]?.way?.readings == [one(0.9)])
        let count = Pieces.shared.all.count
        Pieces.shared.setSections([4], of: "gone")
        #expect(Pieces.shared.all.count == count)
    }
}
