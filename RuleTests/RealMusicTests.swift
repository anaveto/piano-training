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

    /// With its first real piece on the page, and the number of that.
    private func patterns(_ way: Chooser) throws -> (own: Sitting, first: Int) {
        let own = try sitting(.technique, way == .byItself ? "{}" : Self.chosen())
        func found() -> Int? { own.reader.passages.firstIndex { $0.caption?.contains(" in a real piece\n") == true } }
        try own.until(3600) { _ in found() != nil }
        return (own, found()!)
    }

    /// "It didn't trigger a replay, it just continued on to the next one": below the range that is aimed at the same bars come again, in free tempo and then in time, and once that was right the next exercise comes. How hard the
    /// next ones are the first time alone tells: it was no reason for harder ones.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: Chooser.allCases) func barsWithAPatternStay(_ way: Chooser) throws {
        let (own, first) = try patterns(way), reader = own.reader, group = try #require(reader.passages[first].item.flatMap(Drill.split)?.group), figure = try #require(Figures.name(group))
        let plays = own.hand.change, moments = Set(reader.passages[first].piece.notes.filter { $0.key > 0 }.map(\.start)).sorted()
        // Of every three moments the last one is left out, in the first round alone.
        own.hand.change = { number, tick, key, hit in number == first && moments.firstIndex(of: tick)! % 3 == 2 ? [] : plays(number, tick, key, hit) }
        try own.until { _ in reader.answered > first }
        #expect(reader.report?.contains("in free tempo, then once more in time") == true, "\(reader.report ?? "nothing")")
        #expect(reader.guide?.rows.first { $0.head == "How it goes on" }?.text.contains("Otherwise it stays") == true)
        try own.until { _ in reader.answered > first + 2 && reader.passages.count > first + 3 }
        let came = reader.passages[first...(first + 3)]
        #expect(came.map(\.id).map { $0 == reader.passages[first].id } == [true, true, true, false] && came.prefix(3).map(\.isFree) == [false, true, false], "\(came.map(\.id))")
        #expect(reader.report?.contains("on to the next one") == true, "\(reader.report ?? "nothing")")
        #expect(reader.course.pieceLevel(figure: figure) == 1)
        reader.stop()
    }

    /// With one moment left out it is within the range or above it: the next exercise comes at once.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: Chooser.allCases) func barsWithAPatternComeOnceWhenTheyGoWell(_ way: Chooser) throws {
        let (own, first) = try patterns(way), reader = own.reader, plays = own.hand.change, last = try #require(reader.passages[first].piece.notes.filter { $0.key > 0 }.map(\.start).max())
        own.hand.change = { number, tick, key, hit in number == first && tick == last ? [] : plays(number, tick, key, hit) }
        try own.until { _ in reader.answered > first && reader.passages.count > first + 1 }
        #expect(reader.passages[first].score.points < Double(reader.passages[first].score.count) && reader.passages[first + 1].id != reader.passages[first].id)
        reader.stop()
    }

    /// A setting that is changed on the way leaves the bars on the page, and they are judged as music that is read, not as strictly as an exercise.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [chosen(timing: 80), chosen(#""Scale or arpeggio","Broken chords""#)])
    func barsWithAPatternStayThroughNewSettings(_ changed: String) throws {
        let (own, first) = try patterns(.byHand), reader = own.reader, was = reader.passages[first]
        try own.until { _ in Clock.now > was.start + 1 }
        reader.adopt(try Settings(saved: Data(changed.utf8)))
        #expect(reader.passages[first].id == was.id && reader.passages[first].strict == nil, "\(reader.report ?? "nothing")")
        #expect(reader.guide?.title == "Scales and exercises: in a real piece")
        reader.stop()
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
