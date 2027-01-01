import Foundation
import Testing

/// How pieces are learned in cycles and take turns (PieceTurns.swift): each rule by one case, on made-up music. Long times and all scores: tools/check-learning.swift.
@MainActor struct PieceTurnsTests {
    private final class Day { var now = 100, rules = PieceRules() }
    private let day = Day(), turns: PieceTurns

    init() {
        begin()
        turns = PieceTurns.shared
        turns.offers = { [] }
        let day = day
        (turns.today, Speeds.shared.today, turns.rules) = ({ day.now }, { day.now }, { day.rules })
        Returning.shared = Returning(isKept: false)
    }

    /// Bars with a note on each beat for the right hand and one for the left hand on the first.
    @discardableResult private func piece(_ id: String, _ bars: Int = 8, _ time: (Int, Int) = (4, 4), upbeat: Bool = false) -> Work {
        let work = written(id, bars, time, upbeat: upbeat)
        Pieces.shared.save(work)
        return work
    }
    /// The same, not yet among the pieces.
    private func written(_ id: String, _ bars: Int = 8, _ time: (Int, Int) = (4, 4), upbeat: Bool = false) -> Work {
        let beat = "C4:\(time.1)", low = time == (6, 8) ? "C3:4. C3:4." : "C3:\(time.1) " + Array(repeating: "r:\(time.1)", count: time.0 - 1).joined(separator: " ")
        func all(_ beats: String, _ first: String) -> String { ((upbeat ? [first] : []) + Array(repeating: beats, count: bars)).joined(separator: " | ") }
        var own = sheet([(0, all(Array(repeating: beat, count: time.0).joined(separator: " "), beat)), (1, all(low, "r:\(time.1)"))], time: time, pickup: upbeat ? 1920 / time.1 : nil, title: id)
        own.tempo = 100
        return Work(id: id, sheet: own, source: .hand)
    }
    private func offer(_ id: String, _ level: Double, isOwn: Bool = false) -> PieceTurns.Offer { .init(id: id, isOwn: isOwn, read: level, play: level, bars: 8, work: { Pieces.shared[id] ?? written(id) }, open: { piece(id) }) }

    private func next(_ session: [PieceTurns.Step] = [], level: Double = 2) -> PieceTurns.Step? { turns.next(after: session, level: level, Settings()) }
    /// Plays a step: with this share, errors in these bars, in free tempo at this part of the piece's own.
    private func play(_ step: PieceTurns.Step, _ share: Double = 1, errors: Set<Int> = [], pace: Double = 0.7) {
        _ = turns.part(of: step, Settings())
        turns.count(step, .init(share: share, errors: errors, tempos: step.kind == .free ? step.bars.map { _ in 100 * pace } : [], clean: step.kind.bars == nil ? nil : step.tempo))
    }
    /// A cycle of a piece from its first step to its last, on as many days as it takes.
    private func cycle(_ id: String, _ share: Double = 0.9, errors: Set<Int> = []) throws {
        let first = turns.turns[id]?.cycle ?? 1
        while turns.turns[id]?.cycle ?? 1 == first {
            let work = try #require(Pieces.shared[id]), kind = try #require(turns.turn(work).left.first)
            play(turns.step(kind, of: work, Settings()), kind == .metronome ? share : 1, errors: kind == .metronome ? errors : [])
        }
    }

    /// The whole freely, the sections in order; then freely, with the metronome, and the sections with errors: none, some, all.
    @Test(arguments: [([], []), ([5], [4..<8]), ([0, 1, 9, 15], [0..<4, 8..<12, 12..<16]), ([3, 4, 8, 12], [0..<4, 4..<8, 8..<12, 12..<16])] as [(Set<Int>, [Range<Int>])])
    func stepsOfACycle(errors: Set<Int>, faulty: [Range<Int>]) throws {
        let work = piece("a", 16)
        play(turns.step(.free, of: work, Settings()))
        var kinds: [PieceTurns.Kind] = []
        while let step = next(), turns.turns["a"]?.cycle == 1 { kinds.append(step.kind); play(step) }
        #expect(kinds == [0..<4, 4..<8, 8..<12, 12..<16].map(PieceTurns.Kind.section))
        // The sections that were played today do not come today and not tomorrow, but the whole does.
        day.now += 1
        #expect(next()?.kind == .free && next()?.cycle == 2)
        play(try #require(next()))
        #expect(next() == nil, "the whole comes in one session a day")
        let free = turns.step(.free, of: work, Settings()), run = try #require(next([free]))
        #expect(run.kind == .metronome)
        play(run, 0.9, errors: errors)
        #expect(turns.turn(work).left == (faulty.isEmpty ? [.free, .metronome] : faulty.map(PieceTurns.Kind.section)))
        #expect(next() == nil, "a section does not come on two days in a row")
        day.now += 1
        kinds = []
        while let step = next(), step.cycle == 2 { kinds.append(step.kind); play(step) }
        #expect(kinds == faulty.map(PieceTurns.Kind.section) && turns.turns["a"]?.cycle == 3 && turns.turns["a"]?.due == nil)
    }

    /// More than 95 % puts it away, for 7 days, then 14, then 28; what is still wrong is practised before.
    @Test func putAwayAndBack() throws {
        piece("a")
        try cycle("a")
        try cycle("a", 0.95)
        #expect(turns.turns["a"]?.due == nil)
        for gap in [7, 14, 28] {
            let work = try #require(Pieces.shared["a"])
            play(turns.step(.free, of: work, Settings()))
            play(turns.step(.metronome, of: work, Settings()), 0.96, errors: [6])
            #expect(turns.turns["a"]?.left == [.section(4..<8)] && turns.turns["a"]?.due == (gap == 7 ? nil : day.now))
            play(turns.step(.section(4..<8), of: work, Settings()))
            #expect(turns.turns["a"]?.due == day.now + gap)
            day.now += gap - 1
            #expect(next() == nil, "\(gap)")
            day.now += 1
            #expect(next()?.kind == .free)
        }
        #expect(next()?.id == "a", "nothing else is there")
    }

    /// What comes back has a part of the time of all practice (`Settings.practiceBack`): beyond it a new piece goes before it.
    @Test func newMusicStaysTheLargerPart() throws {
        piece("a"); piece("b")
        turns.offers = { [self.offer("n", 2)] }
        try cycle("a"); try cycle("a", 1); try cycle("b")
        day.now += 7
        #expect(next()?.id == "a", "nothing came back until now")
        Returning.shared.practised(60, day: "a day")
        Returning.shared.count(isBack: true)
        #expect(next()?.id == "n")
        Returning.shared.practised(600, day: "a day")
        Returning.shared.count(isBack: false)
        #expect(next()?.id == "a")
    }

    /// Never two cycles of one in a row while another can come: it waits for one cycle of another piece, then two, then four, and new ones go on coming.
    @Test func waitsLongerEachTime() throws {
        turns.offers = { (1...40).map { self.offer("n\($0)", 1 + Double($0) / 100) } }
        day.rules.days = 1000
        piece("a")
        try cycle("a")
        var cycles: [String] = []
        for _ in 0..<24 {
            day.now += 2
            let step = try #require(next())
            cycles.append(step.id)
            _ = turns.part(of: step, Settings())
            try cycle(step.id, step.id == "a" ? 0.9 : 1)
        }
        let own = [-1] + cycles.indices.filter { cycles[$0] == "a" }, between = zip(own, own.dropFirst()).map { $1 - $0 - 1 }
        #expect(between.count > 3 && zip(between, [1, 2, 4, 8]).allSatisfy { ($1...$1 + 1).contains($0) }, "\(cycles)")
        #expect(zip(cycles, cycles.dropFirst()).allSatisfy { $0 != $1 } && Set(cycles).count > 8, "\(cycles)")
    }

    /// The run with the metronome is at the tempo just played, no slower than half and no faster than the piece.
    @Test(arguments: [(0.3, 50), (0.5, 50), (0.72, 72), (1, 100), (1.3, 100)]) func tempoOfTheRun(pace: Double, tempo: Int) {
        let work = piece("a")
        play(turns.step(.free, of: work, Settings()), pace: pace)
        #expect(turns.step(.metronome, of: work, Settings()).tempo == tempo)
        #expect(turns.part(of: turns.step(.metronome, of: work, Settings()), Settings())?.tempo == tempo)
    }

    /// Slower than half its tempo, or fewer than 80 % right: it is put back, and an easier one comes. One that holds stays, and so does one that the player chose.
    @Test(arguments: [(0.4, 1, true), (0.5, 1, false), (1, 1, false), (1, 0.79, true), (1, 0.8, false)], [false, true]) func firstReading(_ read: (pace: Double, share: Double, isBack: Bool), isOwn: Bool) throws {
        turns.offers = { [self.offer("a", isOwn ? 6 : 2, isOwn: isOwn), self.offer("b", 1.9), self.offer("c", 1.5), self.offer("d", 2.4)] }
        let first = try #require(next())
        #expect(first.id == "a" && first.kind == .free && Pieces.shared["a"] == nil, "it is opened when it is played")
        play(first, read.share, pace: read.pace)
        #expect(turns.turns["a"]?.isOwn == isOwn && turns.turns["a"]?.isBack == (read.isBack && !isOwn))
        #expect(next()?.id == (read.isBack && !isOwn ? "c" : "a"))
        guard read.isBack, !isOwn else { return }
        // Half a level easier; after one that held the level is the old one again.
        play(try #require(next()))
        try cycle("c")
        #expect(next()?.id == "b")
    }

    /// Short ones up to the level first, the hardest of them before the others; then longer ones, then harder ones.
    @Test func newPiecesNeverRunOut() throws {
        func long(_ id: String, _ level: Double, _ bars: Int, play: Double? = nil) -> PieceTurns.Offer { .init(id: id, isOwn: false, read: level, play: play ?? level, bars: bars, work: { Pieces.shared[id] ?? written(id) }, open: { piece(id) }) }
        turns.offers = { [long("1", 1.2, 20), long("2", 2, 40), long("long", 1.9, 41), long("harder", 2.4, 20), long("harder and long", 2.5, 100), long("hard to play", 2, 20, play: 4.6), long("hard", 7, 300)] }
        day.rules.rest = 1000
        var all: [String] = []
        while let step = next(), all.count < 9, turns.turns[step.id] == nil { all.append(step.id); play(step); try cycle(step.id) }
        #expect(all == ["2", "1", "long", "harder", "hard to play", "harder and long", "hard"], "\(all)")
    }

    // MARK: Sections

    /// Four bars each, an upbeat with the first, one bar at the end with the four before it.
    @Test(arguments: [(3, [0..<3]), (5, [0..<5]), (16, [0..<4, 4..<8, 8..<12, 12..<16]), (17, [0..<4, 4..<8, 8..<12, 12..<17]), (18, [0..<4, 4..<8, 8..<12, 12..<16, 16..<18])] as [(Int, [Range<Int>])])
    func fourBars(bars: Int, sections: [Range<Int>]) {
        #expect(piece("a", bars).sections(of: 4) == sections)
        // With an upbeat every bar has one place more.
        #expect(piece("b", bars, upbeat: true).sections(of: 4) == sections.map { ($0.lowerBound == 0 ? 0 : $0.lowerBound + 1)..<$0.upperBound + 1 })
        var own = piece("c", bars)
        own.way = Way(begins: [0, 2, 2, 99])
        #expect(own.sections(of: 4) == [0..<2, 2..<bars])
    }

    /// Half a bar on either side, of two beats as near to it the later one, only where there is music.
    @Test(arguments: [((2, 4), 480), ((3, 4), 960), ((4, 4), 960), ((6, 8), 720)]) func halfABar(time: (Int, Int), tick: Int) {
        let sheet = piece("a", 12, time).sheet, whole = 1920 / time.1 * time.0
        #expect(sheet.overlap(4..<8, 50) == (tick, tick) && sheet.overlap(0..<4, 50) == (nil, tick) && sheet.overlap(8..<12, 50) == (tick, nil))
        #expect(sheet.overlap(4..<8, 0) == (nil, nil) && sheet.overlap(4..<8, 100) == (0, whole))
        let own = sheet.excerpt(4..<8, from: tick, to: tick)
        #expect(own.bars.indices.map(own.ticks) == [whole - tick] + Array(repeating: whole, count: 4) + [time == (6, 8) ? 720 : tick])
        #expect(own.bars.indices.allSatisfy { own.excess($0) == 0 })
    }

    /// Of the bar beside a section: what begins there, each note as long as it is, no group of three cut, ties to their end.
    @Test(arguments: [
        ("C4:1", "nothing begins in its second half", "", "C4:1"),
        ("C4:4 D4:2 E4:4", "a note goes on over the middle", "E4:4", "C4:4 D4:2"),
        ("C4:2. D4:4", "the first note after the middle", "D4:4", "C4:2."),
        ("C4:4 D4:4~ D4:4 E4:4", "a tie over the middle", "E4:4", "C4:4 D4:4~ D4:4"),
        ("r:2 D4:4 E4:4", "silence before it", "D4:4 E4:4", ""),
        ("C4:2t D4:2t E4:2t F4:4", "a group of three over the middle", "", ""),
    ]) func noNoteIsCut(_ bar: (text: String, what: String, before: String, after: String)) {
        func words(_ sheet: Sheet, _ bar: Int) -> [String] { sheet.bars[bar].voices[0].events.filter { $0.length.type > 0 }.map { "\($0.pitches.map(\.key))\($0.length.ticks)" } }
        func meant(_ text: String) -> [String] { text.isEmpty ? [] : events(text).map { "\($0.pitches.map(\.key))\($0.length.ticks)" } }
        let time = bar.what.hasPrefix("a group") ? (5, 4) : (4, 4), full = Array(repeating: "C4:4", count: time.0).joined(separator: " ")
        let music = sheet([(0, ([full, full, full, bar.text, full, full, full, full, bar.text] + [full, full]).joined(separator: " | "))], time: time), edge = music.overlap(4..<8, 50), own = music.excerpt(4..<8, from: edge.from, to: edge.to)
        guard time.0 == 4 else {
            // Its middle lies in the group: the beat after it is the nearest one where nothing is cut.
            return #expect(edge.from == 1920 && edge.to == 1920 && words(own, 0) == meant("F4:4") && words(own, 5) == meant("C4:2t D4:2t E4:2t"))
        }
        #expect((edge.from == nil) == bar.before.isEmpty && (edge.to == nil) == bar.after.isEmpty, "\(edge)")
        if !bar.before.isEmpty { #expect(words(own, 0) == meant(bar.before)) }
        if !bar.after.isEmpty { #expect(words(own, own.bars.count - 1) == meant(bar.after)) }
    }

    /// A slur over a cut goes from the first note that is left, or to the last one.
    @Test func slursOverTheEdge() {
        let music = sheet([(0, "C4:4( D4:4 E4:4 F4:4) | C4:4 D4:4 E4:4 F4:4 | C4:4( D4:4 E4:4 F4:4)")]), own = music.excerpt(1..<2, from: 960, to: 960)
        #expect(own.slurs.map { [$0.from.bar, $0.from.event, $0.to.bar, $0.to.event] } == [[0, 0, 0, 1], [2, 0, 2, 1]], "\(own.slurs)")
    }

    // MARK: From before

    /// What was read, practised and played through before there were cycles is not asked for again, and nothing of it is lost.
    @Test func goesOnFromBefore() throws {
        var work = piece("a", 12)
        #expect(turns.turn(work).left == [.free, .section(0..<4), .section(4..<8), .section(8..<12)])
        let reading = Way.Reading(day: 90, share: 0.9, slow: 1)
        work.way = Way(readings: [reading], curve: Array(repeating: 60, count: 12))
        let read = turns.turn(work)
        #expect(read.cycle == 1 && read.isBegun && read.left == [.section(0..<4), .section(4..<8), .section(8..<12)] && read.pace == 0.6 && read.isOwn)
        // The first five bars were clean three times in a row: of the second section three are left.
        for bar in 0..<5 { work.plays[bar] = Array(repeating: .init(share: 1), count: 3) }
        #expect(turns.turn(work).left == [.section(4..<8), .section(8..<12)])
        for bar in 5..<12 { work.plays[bar] = Array(repeating: .init(share: 1), count: 3) }
        #expect(turns.turn(work).cycle == 2 && turns.turn(work).left == [.free, .metronome])
        work.way!.wholes = [.init(day: 95, share: 0.9, slow: 0)]
        #expect(turns.turn(work).cycle == 2 && turns.turn(work).due == nil)
        work.way!.wholes.append(.init(day: 96, share: 0.97, slow: 0))
        #expect(turns.turn(work).cycle == 3 && turns.turn(work).due == 103 && turns.turn(work).returns == 1)
        Pieces.shared.save(work)
        #expect(next() == nil && turns.turns.isEmpty, "looking at it keeps nothing")
        day.now = 103
        play(try #require(next()))
        let kept = try #require(Pieces.shared["a"]?.way)
        #expect(kept.readings == [reading] && kept.frees.count == 1 && kept.wholes.count == 2)
    }

    /// Bars that were worked by themselves with the metronome count, one hand alone or another key does not.
    @Test func sectionsFromBefore() {
        var work = piece("a", 12)
        work.way = Way(readings: [.init(day: 90, share: 0.9, slow: 0)])
        for name in ["a/0-6:own:2", "a/6-12:own:0", "a/6-12:3:2"] {
            var climb = Climb(day: 100, start: 60, reads: false, Push())
            _ = climb.count(.clean, Push())
            _ = Speeds.shared.keep(climb, of: name, clean: 60)
        }
        #expect(turns.turn(work).left == [.section(4..<8), .section(8..<12)])
    }

    /// Other sections, or other bars: what was left stays, by its bars.
    @Test func otherSections() throws {
        var work = piece("a", 12)
        play(turns.step(.free, of: work, Settings()))
        play(turns.step(.section(0..<4), of: work, Settings()))
        work = try #require(Pieces.shared["a"])
        work.way!.begins = [0, 2, 6]
        #expect(turns.turn(work).left == [.section(2..<6), .section(6..<12)])
    }

    /// Where each piece stands is there after a new start; the numbers of the rules are those of the settings.
    @Test func readAgain() throws {
        let own = PieceTurns(), work = piece("a")
        own.today = { 100 }
        #expect(own.turns.isEmpty && own.rules() == Settings().pieces && !own.rules().apart)
        own.count(own.step(.free, of: work, Settings()), .init(share: 0.9, tempos: Array(repeating: 70, count: 8)))
        let again = PieceTurns()
        #expect(again.turns == own.turns && again.turns["a"]?.left == [.section(0..<4), .section(4..<8)] && again.turns["a"]?.pace == 0.7)
    }

    /// What was too easy before there were cycles is not asked for again.
    @Test func wasTooEasyBefore() {
        var work = piece("a", 12)
        work.way = Way(known: ["read", "4-8"])
        #expect(turns.turn(work).left == [.section(0..<4), .section(8..<12)] && turns.turn(work).isBegun)
        work.way = Way(known: ["whole"])
        work.plays = [0: [.init(share: 1, day: 98)]]
        #expect(turns.turn(work).due == 105 && turns.turn(work).cycle == 2)
    }

    // MARK: Too easy, too hard

    /// "if something is too easy, treat it as known and go on to the next difficulty increment": the next step of the cycle, in the first one and in the next; after the run with the metronome the piece is put away.
    @Test func tooEasyStepByStep() throws {
        piece("a")
        #expect(turns.know(.free, of: "a") == .section(0..<4) && turns.know(.section(0..<4), of: "a") == .section(4..<8))
        #expect(turns.know(.section(4..<8), of: "a") == nil, "the cycle is over")
        #expect(turns.turns["a"]?.cycle == 2 && turns.turns["a"]?.due == nil)
        #expect(turns.know(.free, of: "a") == .metronome && turns.know(.metronome, of: "a") == nil)
        #expect(turns.turns["a"]?.due == day.now + 7 && turns.turns["a"]?.cycle == 3)
        piece("short", 4)
        #expect(turns.know(.section(0..<4), of: "short") == nil && turns.turns["short"]?.due == day.now + 7)
    }

    /// "if something is too hard, fall back to the previous difficulty increment": in place of a piece that the app chose comes one that is half a level easier. What the player chose, or has read, stays.
    @Test func tooHardAtTheFirstReading() throws {
        turns.offers = { [self.offer("a", 2), self.offer("b", 1.9), self.offer("c", 1.5), self.offer("own", 6)] }
        let first = try #require(next())
        _ = turns.part(of: first, Settings())
        #expect(first.id == "a" && turns.putBack("a") && next()?.id == "c")
        _ = turns.part(of: try #require(next()), Settings())
        play(turns.step(.free, of: try #require(Pieces.shared["c"]), Settings()))
        #expect(!turns.putBack("c"), "it was read")
        piece("mine")
        #expect(!turns.putBack("mine") && turns.turns["mine"] == nil)
    }

    /// What was undone stands as before.
    @Test func undone() throws {
        let work = piece("a")
        play(turns.step(.free, of: work, Settings()))
        let before = turns.turns["a"]
        _ = turns.know(.section(0..<4), of: "a")
        #expect(turns.turns["a"] != before)
        turns.set(before, of: "a")
        #expect(turns.turns["a"] == before)
        turns.set(nil, of: "a")
        #expect(turns.turns["a"] == nil)
    }

    /// Every step is for both hands, with the metronome or free, and the whole as the page prints it, but for the first reading.
    @Test func alwaysBothHands() throws {
        let work = piece("a", 12)
        for kind in [.free, .metronome, .section(4..<8)] as [PieceTurns.Kind] {
            let part = try #require(turns.part(of: turns.step(kind, of: work, Settings()), Settings()))
            #expect(part.hand == nil && part.sharps == nil && part.isFree == (kind == .free) && part.pushes == (kind.bars != nil) && part.asPrinted == (kind == .metronome))
            #expect(part.bars == (kind.bars ?? 0..<12) && turns.step(kind, of: work, Settings()).seconds > 5)
        }
    }
}
