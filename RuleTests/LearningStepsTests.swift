import Foundation
import Testing

/// Learning a piece step by step: what each row of its page says, which step is next, what is played for it, and what it leaves with the piece.
@MainActor struct LearningStepsTests {
    typealias Play = Work.Play
    init() {
        begin()
        Speeds.shared = Speeds(isKept: false)
        Pieces.shared.freely = nil
    }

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
    private func steps(_ piece: Work, today: Int = 0) -> LearningSteps { LearningSteps(piece: piece, today: today) }
    private func right(_ days: Int...) -> [Play] { days.map { Play(share: 1, day: $0) } }

    // MARK: The rows

    @Test func aNewPieceBeginsWithItsFirstReading() {
        let own = steps(piece())
        #expect(own.back.isEmpty && own.hard.isEmpty && own.tempos == nil)
        #expect(own.readings.map(\.title) == ["First reading", "Second reading"] && own.readings.map(\.text) == ["Your own tempo, as you like: you say when you are done", "Once more, to compare with the first"])
        #expect(own.readings.map(\.isNext) == [true, false] && own.readings.allSatisfy { $0.hold == nil })
        #expect(own.whole.map(\.text) == ["When the sections are secure", "Without a beat: the music follows you"] && own.whole.allSatisfy { $0.hold == nil && !$0.isNext })
    }

    @Test(arguments: [(0, "90% of the notes right"), (1, "90% of the notes right, stopped in 1 bar"), (3, "90% of the notes right, stopped in 3 bars")]) func theFirstReadingTellsWhatItBrought(_ slow: Int, _ words: String) {
        let own = steps(piece([:], way([one(0.9, slow: slow)]))).readings
        #expect(own[0].text == words && own[0].hold == .done && !own[0].isNext)
        #expect(own[1].text == "Once more, to compare with the first" && own[1].hold == nil && own[1].isNext)
    }

    @Test func theSecondReadingIsComparedWithTheFirst() {
        let own = steps(piece([:], way([one(0.8, slow: 2), one(0.95)]))).readings
        #expect(own[1].text == "95% of the notes right; the first time 80% of the notes right, stopped in 2 bars" && own[1].hold == .done)
    }

    /// Each with the way into the next one.
    @Test func theSectionsStandInTheirOrder() {
        let rows = steps(piece([:], way([one(1), one(1)]))).sections
        #expect(rows.map(\.title) == ["bars 1 to 8", "Into the next section, bars 8 to 9", "bars 9 to 16"] && rows.map(\.stage) == [.section(0..<8), .join(7..<9), .section(8..<16)])
        #expect(rows.map(\.text) == ["Not begun", "Not begun", "Not begun"] && rows.map(\.isNext) == [true, false, false])
    }

    /// A long piece, all of it secure: its rows are there about as soon as its sections are found once, whatever their number.
    @Test func theRowsOfALongPieceComeAtOnce() {
        var piece = piece([:], way([one(1), one(1)]))
        piece.sheet = sheet([(0, Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 200).joined(separator: " | "))])
        (piece.way!.begins, piece.plays) = (nil, Dictionary(uniqueKeysWithValues: (0..<200).map { ($0, right(0, 0, 0, 1)) }))
        func seconds(_ work: () -> Int) -> Double {
            (0..<3).map { _ in
                let from = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                #expect(work() > 20)
                return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - from) / 1e9
            }.min()!
        }
        let once = seconds { piece.sections.count }, rows = seconds { let own = steps(piece, today: 1); return own.readings.count + own.sections.count + own.whole.count }
        #expect(rows < 30 * once, "\(rows) s for the rows, \(once) s for the sections")
    }

    @Test func aSectionTellsHowFirmItIs() {
        var plays = every(right(0))
        for bar in 0..<8 { plays[bar] = right(0, 0, 0, 1) }
        #expect(steps(piece(plays)).sections.map(\.text) == ["Done", "Begun", "Begun"])
        for bar in 0..<8 { plays[bar] = right(0, 0, 0) }
        let rows = steps(piece(plays, way([one(1), one(1)]))).sections
        #expect(rows.map(\.text) == ["Secure; play it again another day", "Begun", "Begun"] && rows.map(\.hold) == [.firm, .begun, .begun] && rows.map(\.isNext) == [false, false, true])
    }

    @Test func aSectionThatHadItsTurnTodaySaysSo() {
        let own = piece()
        UserDefaults.standard.set(Data(#"{"\#(own.id)/0-8:own:2:0":{"tempo":88,"day":\#(Speeds.shared.today()),"isOver":true}}"#.utf8), forKey: "lastSpeeds")
        Speeds.shared = Speeds()
        defer { Speeds.shared = Speeds(isKept: false) }
        #expect(steps(own).sections.map(\.text) == ["Not begun; it had its turn today and comes at a steady tempo", "Not begun", "Not begun"])
        let part = steps(own).part(.section(0..<8))
        #expect(part.tempo == 88 && !part.pushes && part.repeats)
    }

    /// Below nine tenths, or stopped in, twice of the last three times.
    @Test func hardSpotsTellWhatGoesWrong() {
        var plays = every(right(0, 0, 0))
        plays[2] = [.init(share: 0.5), .init(share: 0.5), .init(share: 1)]
        plays[9] = [.init(share: 0.9, isSlow: true), .init(share: 1, isSlow: true), .init(share: 1)]
        let rows = steps(piece(plays)).hard
        #expect(rows.map(\.title) == ["bar 3", "bar 10"] && rows.map(\.text) == ["Goes wrong again and again", "The notes are right, but you stop there"] && rows.map(\.stage) == [.section(2..<3), .section(9..<10)] && rows.allSatisfy { !$0.isNext && $0.hold == nil })
    }

    @Test(arguments: [(0.94, nil), (0.95, Work.Hold.done)]) func theWholePieceIsDoneWithTheMetronome(_ share: Double, _ hold: Work.Hold?) {
        let rows = steps(piece([:], way(wholes: [one(share), one(0.5)], frees: [one(0.7)]))).whole
        #expect(rows.map(\.text) == ["50% of the notes right", "70% of the notes right"] && rows.map(\.hold) == [hold, .done] && rows.map(\.stage) == [.whole, .free])
    }

    // MARK: A piece that comes back

    /// Played on day 0: a week later, not a day before.
    @Test(arguments: [(6, 0), (7, 2)]) func aLearnedPieceComesBackAfterAWeek(_ today: Int, _ count: Int) {
        var plays = every(right(0))
        plays[3] = [.init(share: 0.5, day: 0)]
        #expect(steps(piece(plays, way(wholes: [one(0.96)])), today: today).back.count == count)
    }

    @Test func itBeginsWithTheBarsThatWereTheHardest() {
        var plays = every(right(0))
        plays[3] = [.init(share: 0.5, day: 0)]
        let rows = steps(piece(plays, way(wholes: [one(0.96)])), today: 7).back
        #expect(rows.map(\.title) == ["bar 4", "The whole piece with the metronome"] && rows.map(\.text) == ["Once right, or three tries", "The last time 96% of the notes right"] && rows.map(\.isNext) == [true, false] && rows[0].hold == nil)
        plays[3]!.append(contentsOf: right(7))
        let after = steps(piece(plays, way(wholes: [one(0.96)])), today: 7).back
        #expect(after.map(\.text) == ["Played today", "The last time 96% of the notes right"] && after.map(\.isNext) == [false, true] && after[0].hold == .firm)
    }

    /// It was too easy: reached, without a result of its own, and the next one comes.
    @Test func whatWasTooEasyIsReached() {
        var own = piece()
        own.set(.firstReading, known: true, on: 0)
        #expect(steps(own).readings.map(\.hold) == [.firm, .firm] && steps(own).readings.map(\.text) == steps(piece()).readings.map(\.text))
        #expect(steps(own).sections.map(\.hold) == [.new, .new, .new] && steps(own).sections[0].isNext)
        own.set(.section(0..<8), known: true, on: 0)
        #expect(steps(own).sections.map(\.hold) == [.firm, .new, .new])
        own.set(.whole, known: true, on: 0)
        #expect(steps(own).whole.map(\.hold) == [.firm, nil])
        own.set(.free, known: true, on: 0)
        #expect(steps(own).whole.map(\.hold) == [.firm, .firm])
    }

    // MARK: What is played

    @Test(arguments: [(Work.Stage.firstReading, true, false), (.secondReading, true, false), (.free, true, true), (.whole, false, true)])
    func aReadingIsTheWholePieceAtItsTempo(_ stage: Work.Stage, _ isFree: Bool, _ asPrinted: Bool) {
        let own = piece(), part = steps(own).part(stage)
        #expect(part == .init(id: own.id, bars: 0..<16, tempo: 100, isFree: isFree, asPrinted: asPrinted, stage: stage))
    }

    /// `tempo`: of the piece. None is slower than ten beats a minute.
    @Test(arguments: [(Work.Stage.section(8..<16), 100, 60, true), (.join(7..<9), 100, 60, true), (.spot(3..<4), 100, 100, false), (.section(0..<8), 12, 10, true)])
    func aSectionBeginsWellBelowTheTempoAndASpotAtIt(_ stage: Work.Stage, _ tempo: Int, _ begins: Int, _ pushes: Bool) {
        let part = steps(piece(tempo: tempo)).part(stage)
        #expect(part.tempo == begins && part.pushes == pushes && !part.isFree && !part.asPrinted)
    }

    @Test func aSectionHasItsOwnBars() { #expect(steps(piece()).part(.section(8..<16)).bars == 8..<16 && steps(piece()).part(.spot(3..<4)).bars == 3..<4) }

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
    private func after(_ stage: Work.Stage, _ plays: [Int: [Play]], before: Int = 0, _ way: Way = Way()) throws -> Way {
        let own = piece(plays, way)
        Pieces.shared.save(own)
        Pieces.shared.finish(own.id, stage, plays.mapValues { Array($0.prefix(before)) })
        return try #require(Pieces.shared[own.id]?.way)
    }

    @Test func theFirstReadingIsKept() throws {
        var plays = every(right(0))
        plays[0] = [.init(share: 0.5, isSlow: true)]
        #expect(try after(.firstReading, plays).readings == [.init(day: Date.days(since: 2026), share: 15.5 / 16, slow: 1)])
    }

    /// A bar with more notes counts for more.
    @Test func eachNoteCountsAlike() throws {
        var own = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | C4:1")]), source: .hand)
        own.plays = [0: [.init(share: 0.5)], 1: [.init(share: 1)]]
        Pieces.shared.save(own)
        Pieces.shared.finish(own.id, .firstReading, [:])
        #expect(try #require(Pieces.shared[own.id]?.way).readings.map(\.share) == [0.6])
    }

    /// Played twice before the page was left: of a first reading the first time counts, of all else the last.
    @Test func playedTwice() throws {
        let plays = every([.init(share: 1), .init(share: 0.5), .init(share: 0.75)])
        #expect(try after(.firstReading, plays, before: 1).readings.map(\.share) == [0.5])
        #expect(try after(.whole, plays, before: 1).wholes.map(\.share) == [0.75])
    }

    @Test(arguments: [(8, 0), (9, 1)]) func itCountsWithMoreThanHalfOfTheBars(_ bars: Int, _ count: Int) throws {
        #expect(try after(.firstReading, every(right(0)).filter { $0.key < bars }).readings.count == count)
    }

    @Test func leftWithoutANoteItLeavesNothing() throws {
        #expect(try after(.firstReading, every(right(0)), before: 1) == after(.section(0..<8), [:]))
    }

    @Test func theSecondReadingStandsBesideTheFirst() throws {
        #expect(try after(.secondReading, every(right(0)), way([one(0.8), one(0.9)])).readings.map(\.share) == [0.8, 1])
        #expect(try after(.secondReading, every(right(0))).readings.map(\.share) == [1])
        #expect(try after(.firstReading, every(right(0)), way([one(0.8)])).readings.map(\.share) == [0.8, 1])
    }

    @Test func theLastTenTimesAreKept() throws {
        let old = (1...10).map { one(Double($0) / 100) }, own = try after(.whole, every(right(0)), way(wholes: old, frees: old))
        #expect(own.wholes.map(\.share) == [0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.1, 1] && own.frees == old)
        #expect(try after(.free, every(right(0)), way(wholes: old, frees: old)).frees.map(\.share) == [0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.1, 1])
    }

    @Test(arguments: [Work.Stage.section(0..<16), .join(7..<9), .spot(0..<16)]) func aSectionIsNoReading(_ stage: Work.Stage) throws {
        let own = try after(stage, every(right(0)))
        #expect(own.readings.isEmpty && own.wholes.isEmpty && own.frees.isEmpty)
    }

    /// `first`: the bar with which it began.
    @Test(arguments: [(true, 0, [90.0, 100]), (false, 0, nil), (true, 4, nil)]) func theOwnTempoIsKeptOfThisPieceFromItsBeginning(_ isIts: Bool, _ first: Int, _ curve: [Double?]?) throws {
        let own = piece(every(right(0)))
        Pieces.shared.save(own)
        Pieces.shared.freely = (isIts ? own.id : "another", first, [90, 100])
        Pieces.shared.finish(own.id, .free, [:])
        let way = try #require(Pieces.shared[own.id]?.way)
        #expect(way.curve == curve && way.frees.count == 1)
    }

    @Test func aPieceThatWasTakenAwayLeavesNothing() {
        let count = Pieces.shared.all.count
        Pieces.shared.finish("gone", .firstReading, [:])
        #expect(Pieces.shared.all.count == count)
    }

    // MARK: What stands before a row, and the page that it opens

    @Test(arguments: [(Work.Hold?.none, false, "circle", false), (nil, true, "play.circle.fill", false), (.new, false, "circle", false), (.begun, true, "play.circle.fill", false), (.begun, false, "circle", false),
                      (.firm, false, "checkmark.circle", true), (.firm, true, "checkmark.circle", true), (.done, true, "checkmark.circle.fill", true)])
    func theSignBeforeARow(_ hold: Work.Hold?, _ isNext: Bool, _ image: String, _ isReached: Bool) {
        let row = LearningSteps.Row(title: "", text: "", isNext: isNext, hold: hold, stage: .whole)
        #expect(row.image == image && row.isReached == isReached)
    }

    @Test func whatAStepBroughtIsKeptOnceItsPageIsClosed() throws {
        var own = piece(), turn = LearningTurn()
        Pieces.shared.save(own)
        func readings() throws -> Int { try #require(Pieces.shared[own.id]).way?.readings.count ?? 0 }
        turn.finish(own.id)
        turn.begin(.firstReading, of: own)
        #expect(turn.part?.bars == 0..<16 && turn.part?.isFree == true)
        own.plays = every(right(0))
        Pieces.shared.save(own)
        turn.finish(own.id)
        #expect(try readings() == 0, "its page is open")
        turn.part = nil
        turn.finish(own.id)
        #expect(try readings() == 1)
        turn.finish(own.id)
        #expect(try readings() == 1, "once")
    }

    /// "Too easy" and "Too hard" went on to another step on the same page: what was played then is of that one, or, slower than the step or with one hand, of none.
    @Test(arguments: [(Work.Stage.whole, 0, 1), (nil, 0, 0)] as [(Work.Stage?, Int, Int)]) func afterAnotherStepOnTheSamePage(_ stage: Work.Stage?, _ readings: Int, _ wholes: Int) throws {
        var own = piece(), turn = LearningTurn()
        Pieces.shared.stepped = (.free, [:])
        turn.begin(.firstReading, of: own)
        #expect(Pieces.shared.stepped == nil, "what an earlier page left")
        own.plays = every(right(0))
        Pieces.shared.save(own)
        Pieces.shared.stepped = (stage, [:])
        turn.part = nil
        turn.finish(own.id)
        let way = Pieces.shared[own.id]?.way
        #expect(way?.readings.count == readings && way?.wholes.count == wholes && Pieces.shared.stepped == nil)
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
        let suggested = own.sections
        #expect(try steps(now()).isAsSuggested)
        Pieces.shared.setSections([4, 6], of: own.id)
        #expect(try now().sections.map(\.lowerBound) == [0, 4, 6] && !steps(now()).isAsSuggested)
        Pieces.shared.setSections(nil, of: own.id)
        #expect(try now().sections == suggested && steps(now()).isAsSuggested)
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
