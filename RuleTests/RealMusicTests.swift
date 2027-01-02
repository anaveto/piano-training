import Foundation
import Testing

/// Music that is not made for the exercise: a rhythm and the pattern of an exercise in real pieces, a page that is played in another key, and a learned piece that comes back.
@MainActor struct RealMusicTests {
    init() { begin() }

    /// The hand plays a staccato short: held for its whole length it is too long, and real pieces have some.
    private func sitting(_ subject: Subject, _ saved: String) throws -> Sitting {
        let own = try Sitting(subject, saved)
        own.letsGo()
        return own
    }

    // MARK: Rhythm

    /// By itself a rhythm comes on simple notes, with the beat in the other hand, and in real pieces.
    @Test(.enabled(if: !RhythmBook.things.isEmpty, "this copy of the app has no pieces with them"), arguments: [
        ("3v2:1", "3 against 2"), ("3v2:4", "3 against 2, in real pieces"), ("quarters:5", "Quarters and halves"), ("quarters:4", "Quarters and halves, in real pieces"),
        ("slower:4", "Ritardando, in real pieces"), ("changing:4", "Changing metres, in real pieces")
    ]) func aRhythmInPieces(_ item: String, _ name: String) throws {
        let own = try sitting(.rhythm, #"{"gap":4,"gapSame":4,"rhythm":{"practice":"Off"},"rhythmOrder":["\#(item)"]}"#)
        #expect(own.names.first?.hasPrefix(name) == true, "\(own.names)")
        let report = try own.report("% right")
        #expect(report.hasPrefix(name) && report.contains(": 100% right"), "\(report), \(own.reader.passages.map(\.id))")
        own.reader.stop()
    }

    /// Chosen by hand: the hand that has the rhythm plays it, and the app the other one; or both play.
    @Test(.enabled(if: !RhythmBook.things.isEmpty, "this copy of the app has no pieces with them"), arguments: [
        (#""hands":"Left","skills":["eighths"]"#, "Eighths, in real pieces", 1), (#""hands":"Both","skills":["triplets"]"#, "Triplets, in real pieces", nil),
        (#""hands":"Both","pair":"Right","kind":"Polyrhythm","ratio":{"right":3,"left":2,"beats":1}"#, "3 against 2, in real pieces", 0)
    ]) func oneHandOfAPiece(_ chosen: String, _ name: String, _ hand: Int?) throws {
        let own = try sitting(.rhythm, #"{"gap":4,"gapSame":4,"autoRhythm":false,"rhythm":{"practice":"Off","on":"In real pieces","tempo":50,\#(chosen)}}"#), first = own.reader.passages[0]
        #expect(own.names == [name])
        let staves = Set(first.piece.notes.indices.filter { first.isPlayed($0) && first.piece.notes[$0].key > 0 }.map { first.piece.notes[$0].staff })
        #expect(staves == hand.map { [$0] } ?? [0, 1])
        #expect(first.caption?.contains("right hand") == (hand == 0) && first.caption?.contains("left hand") == (hand == 1), "\(first.caption ?? "")")
        let report = try own.report("% right")
        #expect(report.hasPrefix("\(name): 100% right"), "\(report), \(first.id)")
        own.reader.stop()
    }

    // MARK: Scales and exercises

    /// Bars of a real piece in Scales and exercises: after the first exercise that is fast enough, as Automatic practice has them, or chosen by hand in place of the exercises.
    enum Chooser: CaseIterable { case byItself, byHand }

    private nonisolated static func chosen(_ forms: String = #""Scale or arpeggio""#, timing: Int = 100) -> String {
        #"{"autoTechnique":false,"gap":4,"gapSame":4,"timing":\#(timing),"technique":{"materials":["major"],"forms":[\#(forms)],"inPieces":true}}"#
    }

    /// Whole scores of the pieces that have a scale, in each of which every extract begins at this tempo.
    private func scores(at tempo: Double) throws -> Library {
        let library = Library.shared, all = Dictionary(grouping: Figures.book.all("major:run").map(\.extract)) { library.work($0).id }
        return try WholePiecesTests.library(all.map { work, extracts in .init(id: work, tempos: ["0": tempo], numbers: Set(extracts.map { library.extracts[$0].bar }).sorted().map { [$0, 0] }) })
    }

    /// With its first real piece on the page, and the number of its first round. The pieces go at 120.
    private func patterns(_ way: Chooser) throws -> (own: Sitting, first: Int) {
        Library.given = try scores(at: 120)
        let own = try sitting(.technique, way == .byItself ? "{}" : Self.chosen())
        func found() -> Int? { own.reader.passages.firstIndex { $0.caption?.contains(" in a real piece\n") == true } }
        try own.until(3600) { _ in found() != nil }
        return (own, found()!)
    }
    /// Its rounds until it is put away and another thing stands after them: in free tempo, or the tempo of the beat.
    private func rounds(_ own: Sitting, from first: Int) throws -> [Int?] {
        let reader = own.reader, id = reader.passages[first].id
        func last() -> Int? { reader.passages.indices.first { $0 > first && reader.passages[$0].id != id } }
        try own.until(3600) { _ in last().map { reader.answered >= $0 } == true }
        return reader.passages[first..<last()!].map { $0.isFree ? nil : $0.tempo }
    }

    /// "The target tempo is the piece's tempo plus 20%. so e.g. an extract with a 120bpm real tempo would target 144."
    @Test(arguments: [(120, 144), (60, 72), (100, 120), (63, 76), (72, 86), (180, 216)]) func aFifthMoreThanThePiece(_ tempo: Int, _ goal: Int) { #expect(Figures.goal(tempo) == goal) }

    /// The tempo is that of the piece where the extract begins: the 120 that these scores have on their first page, or what is known beside the page, also the 80 that a sheet has of itself. Without its score there is none.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [(["0": 120, "4": 90], 3, 120), (["0": 120, "4": 90], 5, 90), (["0": 80], 0, 80), (nil, 0, 120)] as [([String: Double]?, Int, Int)])
    func theTempoOfThePiece(_ tempos: [String: Double]?, _ place: Int, _ tempo: Int) throws {
        let row = try #require(Figures.book.all("major:run").first), library = Library.shared, work = library.work(row.extract).id
        Library.given = try WholePiecesTests.library([.init(id: work, tempos: tempos, numbers: [[library.extracts[row.extract].bar, place]])])
        #expect(Figures.own(row) == tempo)
        Library.given = try WholePiecesTests.library([.init(id: "another")])
        #expect(Figures.own(row) == nil)
    }

    /// "The extracts get changed to start being treated like exercises are": free tempo first, then the metronome, from the tempo of the piece on faster while it is clean. "It would start at the extract's actual tempo of 120bpm", and at
    /// 144 it is put away for the day.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: Chooser.allCases) func barsWithAPatternAreWorkedAsAnExercise(_ way: Chooser) throws {
        let (own, first) = try patterns(way), reader = own.reader, figure = try #require(reader.passages[first].item.flatMap(Drill.split).flatMap { Figures.name($0.group) })
        let all = try rounds(own, from: first), timed = all.compactMap(\.self)
        #expect(all.first == .some(nil) && timed.count == all.count - 1, "\(all)")
        #expect(timed.first == 120 && timed.last == 144 && timed == Set(timed).sorted(), "\(timed)")
        #expect(reader.course.pieceLevel(figure: figure) > 1)
        reader.stop()
    }

    /// With every third moment left out the first time with the beat, four rounds in free tempo follow and then two thirds of the tempo, as with an exercise. It is no reason for harder ones.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: Chooser.allCases) func afterAMistakeTheyGoOnAsAnExerciseDoes(_ way: Chooser) throws {
        let (own, first) = try patterns(way), reader = own.reader, figure = try #require(reader.passages[first].item.flatMap(Drill.split).flatMap { Figures.name($0.group) })
        let plays = own.hand.change, moments = Set(reader.passages[first].piece.notes.filter { $0.key > 0 }.map(\.start)).sorted()
        own.hand.change = { number, tick, key, hit in number == first + 1 && moments.firstIndex(of: tick)! % 3 == 2 ? [] : plays(number, tick, key, hit) }
        try own.until(3600) { _ in reader.answered > first + 1 && reader.passages.count > first + 6 }
        #expect(reader.report?.contains("4 in free tempo, then") == true, "\(reader.report ?? "nothing")")
        #expect(reader.passages[first...(first + 6)].map { $0.isFree ? nil : $0.tempo } == [nil, 120, nil, nil, nil, nil, 80])
        #expect(Set(reader.passages[first...(first + 6)].map(\.id)).count == 1)
        #expect(reader.course.pieceLevel(figure: figure) == 1)
        reader.stop()
    }

    /// Put away, they come again on the next day, from the tempo of the piece on, and on the same day other ones come.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [0, 1]) func theSameBarsOnTheNextDay(_ later: Int) throws {
        let (own, first) = try patterns(.byHand), id = own.reader.passages[first].id, day = Speeds.shared.today()
        _ = try rounds(own, from: first)
        own.reader.stop()
        Speeds.shared.today = { day + later }
        // What was begun and not put away goes on first.
        let next = try sitting(.technique, Self.chosen()), came = next.reader.passages
        #expect((came[0].id == id) == (later == 1), "\(id), then \(came[0].id)")
        #expect(came.first { !$0.isFree }?.tempo == 120)
        next.reader.stop()
    }

    /// A setting that is changed on the way leaves the bars on the page.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [chosen(timing: 80), chosen(#""Scale or arpeggio","Broken chords""#)])
    func barsWithAPatternStayThroughNewSettings(_ changed: String) throws {
        let (own, first) = try patterns(.byHand), reader = own.reader, was = reader.passages[first + 1]
        try own.until { _ in reader.playing > first && Clock.now > was.start + 1 }
        reader.adopt(try Settings(saved: Data(changed.utf8)))
        #expect(reader.passages[first + 1].id == was.id && reader.passages[first + 1].tempo == 120 && reader.passages[first + 1].strict != nil, "\(reader.report ?? "nothing")")
        #expect(reader.guide?.title == "Scales and exercises: in a real piece")
        reader.stop()
    }

    /// The piece gives the tempo and is always worked up from there: what would say otherwise is grey.
    @Test(arguments: [(false, false, []), (true, false, ["Tempo", "Get faster when perfect"]), (true, true, ["Get faster when perfect"])] as [(Bool, Bool, [String])]) func whatThePieceGivesIsGrey(_ inPieces: Bool, _ isFree: Bool, _ grey: [String]) {
        let menu = OpenMenu { ($0.autoTechnique, $0.technique.inPieces, $0.technique.isFree) = (false, inPieces, isFree) }
        #expect(menu.start(TechniqueTempo()).filter(\.isGrey).map(\.name) == grey)
    }

    /// Asked for once more they are still bars of a real piece; and at the next start an exercise in their place is one.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises")) func whatIsSaidOfThemGoesWithThem() throws {
        let (own, first) = try patterns(.byHand), reader = own.reader
        try own.until { _ in reader.playing > first && Clock.now > reader.passages[reader.playing].start + 1 }
        reader.pause()
        reader.onceMore(reader.passages[first])
        #expect(reader.passages[reader.playing].id == reader.passages[first].id && reader.guide?.title == "Scales and exercises: in a real piece")
        reader.stop()
        var settings = own.settings
        settings.technique.inPieces = false
        reader.start(settings, waiting: false)
        #expect(reader.guide.map { $0.title != "Scales and exercises: in a real piece" } == true)
        reader.stop()
    }

    /// "(In the technique focus area specifically)": in Rhythm bars of a real piece that were below the range still come again in free tempo and then at the same tempo, which does not grow.
    @Test(.enabled(if: !RhythmBook.things.isEmpty, "this copy of the app has no pieces with them")) func outsideOfTechniqueNothingChanges() throws {
        let own = try sitting(.rhythm, #"{"gap":4,"gapSame":4,"autoRhythm":false,"rhythm":{"practice":"Off","on":"In real pieces","tempo":50,"hands":"Both","skills":["eighths"]}}"#), reader = own.reader, plays = own.hand.change
        let moments = Set(reader.passages[0].piece.notes.filter { $0.key > 0 }.map(\.start)).sorted()
        own.hand.change = { number, tick, key, hit in number == 0 && moments.firstIndex(of: tick)! % 3 == 2 ? [] : plays(number, tick, key, hit) }
        try own.until { _ in reader.answered > 0 && reader.passages.count > 2 }
        #expect(reader.report?.contains("in free tempo, then once more in time") == true, "\(reader.report ?? "nothing")")
        try own.until { _ in reader.answered > 2 && reader.passages.count > 3 }
        #expect(reader.passages[0...2].map { $0.isFree ? nil : $0.tempo } == [50, nil, 50])
        #expect(reader.report?.contains("on to the next one") == true, "\(reader.report ?? "nothing")")
        let music = reader.passages[0...3].map { $0.piece.notes.map { [$0.key, $0.start] } }
        #expect(music.map { $0 == music[0] } == [true, true, true, false])
        reader.stop()
    }

    // MARK: Transposing

    /// A tune that was never played comes as it is written, and after it on the same page in another key.
    @Test func firstAsItIsWritten() throws {
        let own = try sitting(.transposing, "{}"), first = own.reader.passages[0], second = own.reader.passages[1]
        #expect(first.target == nil && first.caption?.contains(": first as it is written") == true, "\(first.caption ?? "")")
        #expect(first.piece.notes.map(\.key) == second.piece.notes.map(\.key))
        let target = try #require(second.target)
        #expect(try own.report("% right · in ").hasPrefix("100% right · in \(target.name)"))
        own.reader.stop()
    }

    /// The keys of the page are wrong where another key is asked for.
    @Test func theKeysOfThePageAreWrong() throws {
        let own = try sitting(.transposing, "{}"), reader = own.reader
        own.hand.change = { number, _, _, hit in [Hit(key: hit.key - reader.passages[number].shift, on: hit.on, off: hit.off)] }
        let report = try own.report("% right · in ")
        #expect(Int(report.prefix { $0.isNumber }).map { $0 < 50 } == true, "\(report)")
        reader.stop()
    }

    /// Chosen by hand: one line, each time a whole step down.
    @Test func alwaysAWholeStepDown() throws {
        let own = try sitting(.transposing, #"{"autoTransposing":false,"transposing":{"music":["line"],"far":[2],"way":"Down"}}"#), reader = own.reader
        for _ in 0..<2 { #expect(try own.report("% right · in ").hasPrefix("100% right · in ")) }
        #expect(reader.passages.count > 2)
        for passage in reader.passages {
            #expect(passage.shift == -2)
            #expect(passage.caption?.contains(" to read in ") == true, "\(passage.caption ?? "")")
        }
        reader.stop()
    }

    // MARK: A learned piece

    /// A week after it was put away it comes back: the whole in free tempo, then with the metronome. Without a mistake it is put away for twice as long; after one in the fifth bar the section with that bar comes, and the piece stays.
    @Test(arguments: [true, false]) func aLearnedPieceComesBack(_ isRight: Bool) throws {
        let today = Date.days(since: 2026), turns = PieceTurns.shared
        var now = today - 1, steps: [PieceTurns.Step] = []
        (turns.today, Speeds.shared.today) = ({ now }, { now })
        var piece = Work(id: Pieces.newID(), sheet: sheet([(0, Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 8).joined(separator: " | "))]), source: .hand)
        piece.sheet.tempo = 100
        piece.way = Way(readings: [.init(day: today - 16, share: 1, slow: 0)], wholes: [.init(day: today - 7, share: 1, slow: 0)])
        Pieces.shared.save(piece)
        func next() -> PieceTurns.Kind? { turns.next(after: steps, level: nil, Settings())?.kind }
        func play() throws {
            let step = try #require(turns.next(after: steps, level: nil, Settings())), before = try #require(Pieces.shared[piece.id]).plays
            let own = Sitting(.passages, with: Settings(), try #require(turns.part(of: step, Settings())))
            if !isRight, step.kind == .metronome { own.hand.change = { _, tick, key, hit in [Hit(key: tick / 1920 == 4 ? key + 1 : key, on: hit.on, off: hit.off)] } }
            own.hand.go(Clock.now + 120) { own.reader.phase == .stopped }
            #expect(own.reader.phase == .stopped)
            turns.finish(step, since: before, Settings())
            steps.append(step)
        }
        #expect(next() == nil)
        now = today
        #expect(next() == .free)
        try play()
        #expect(next() == .metronome)
        try play()
        #expect(next() == (isRight ? nil : .section(4..<8)))
        #expect(turns.turns[piece.id]?.due == today + (isRight ? 14 : 0))
    }
}
