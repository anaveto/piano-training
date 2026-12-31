import Foundation
import Testing

/// Music that is not made for the exercise: a rhythm in real pieces, a page that is played in another key, and a learned piece that comes back.
@MainActor struct RealMusicTests {
    init() { begin() }

    /// The hand plays a staccato short: held for its whole length it is too long, and real pieces have some.
    private func sitting(_ subject: Subject, _ saved: String) throws -> Sitting {
        let own = try Sitting(subject, saved)
        own.hand.change = { [unowned own] number, tick, key, hit in isShort(own.reader.passages[number], key, tick) ? [Hit(key: key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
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

    /// A week after it was played it comes back: its hard spots first, each until it is right once or was tried three times, then the whole of it.
    @Test func aLearnedPieceComesBack() throws {
        let bar = "C4:4 E4:4 G4:4 E4:4", today = Date.days(since: 2026), day = today - 7
        var piece = Work(id: Pieces.newID(), sheet: sheet([(0, Array(repeating: bar, count: 8).joined(separator: " | "))]), source: .hand)
        piece.way = Way(readings: Array(repeating: .init(day: day - 9, share: 1, slow: 0), count: 2), wholes: [.init(day: day, share: 1, slow: 0)])
        /// What each try of a bar was.
        func plays(_ shares: Double...) -> [Work.Play] { shares.map { .init(share: $0, day: day) } }
        piece.plays = Dictionary(uniqueKeysWithValues: (0..<8).map { ($0, plays(1, 1, 1)) })
        (piece.plays[1], piece.plays[2], piece.plays[5]) = (plays(0, 0, 1), plays(0, 0, 1), plays(0, 1, 1))
        Pieces.shared.save(piece)
        #expect(!piece.isBack(on: today - 1))
        #expect(piece.isBack(on: today) && piece.spots == [1..<3, 5..<6])
        func play(_ bars: Range<Int>, isRight: Bool = true) throws -> Work.Stage {
            let own = Sitting(.passages, with: Settings(), .init(id: piece.id, bars: bars, tempo: 100))
            if !isRight { own.hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] } }
            own.hand.go(Clock.now + 120) { own.reader.phase == .stopped }
            #expect(own.reader.phase == .stopped)
            return try #require(Pieces.shared[piece.id]).next(on: today)
        }
        #expect(piece.next(on: today) == .spot(1..<3))
        #expect(try play(1..<3) == .spot(5..<6))
        #expect(try play(5..<6, isRight: false) == .spot(5..<6))
        #expect(try play(5..<6, isRight: false) == .spot(5..<6))
        #expect(try play(5..<6, isRight: false) == .whole)
        _ = try play(0..<8)
        #expect(Pieces.shared[piece.id]?.isBack(on: today) == false)
    }
}
