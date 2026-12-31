import Foundation
import Testing

/// What stands on the page of an exercise and of a question, and the steps by which a piece is learned.
@MainActor struct ShownTests {
    init() { begin() }

    private static let signs: [(name: String, subject: Subject, json: String, isThere: (Passage) -> Bool)] = [
        ("the pedal joins chords", .technique, technique("cadence", "Chords joined by the pedal"), hasPedal),
        ("the pedal under broken chords", .technique, technique("cadence", "Broken chords in the pedal"), hasPedal),
        ("the pedal holds the bass", .technique, technique("cadence", "Bass notes held by the pedal"), hasPedal),
        ("the highest note of a chord louder", .technique, technique("M", "Block chords", #""loudness":"Highest note of each chord louder""#), { $0.shade != nil || $0.caption?.contains("ighest note") == true }),
        ("held by the third finger", .technique, technique("major", "One note held", #""holder":3"#), { $0.caption?.contains("one note held by the 3rd finger") == true }),
        ("ritardando", .rhythm, #""autoRhythm":false,"rhythm":{"skills":["atempo"]}"#, { $0.tapping?.bends.isEmpty == false && $0.tapping?.isSparse == false }),
        ("by oneself", .rhythm, #""autoRhythm":false,"rhythm":{"skills":["alone"]}"#, { $0.tapping?.bends.isEmpty == false && $0.tapping?.isSparse == true }),
        ("a falling bass by symbols", .harmony, #""autoHarmony":false,"harmony":{"progressions":["I-V/3-vi-I/5-IV-I/3-ii-V"]}"#, { $0.symbols.filter { $0.name.contains("/") }.count == 3 }),
        ("a falling bass by numerals", .harmony, #""autoHarmony":false,"harmony":{"progressions":["I-V/3-vi-I/5-IV-I/3-ii-V"],"shown":"Numerals"}"#, { $0.symbols.filter { $0.name.hasPrefix("I") || $0.name.hasPrefix("V") }.count >= 5 }),
        ("a falling bass by numbers", .harmony, #""autoHarmony":false,"harmony":{"progressions":["I-V/3-vi-I/5-IV-I/3-ii-V"],"shown":"Numerals","numbers":true}"#, { $0.symbols.filter { "1456".contains($0.name.prefix(1)) }.count >= 5 })]
    nonisolated private static func technique(_ material: String, _ form: String, _ drill: String = "") -> String { "\"autoTechnique\":false,\"technique\":{\"materials\":[\"\(material)\"],\"forms\":[\"\(form)\"],\"drill\":{\(drill)}}" }
    nonisolated private static let hasPedal: (Passage) -> Bool = { own in MainActor.assumeIsolated { [Piece.Sign.Kind.down, .up].allSatisfy { kind in own.piece.signs.contains { $0.kind == kind } } } }

    /// Each has something to play, and the sign that it is chosen for.
    @Test(arguments: signs.indices) func signOf(_ number: Int) throws {
        let own = Self.signs[number], settings = try Settings(saved: Data("{\(own.json)}".utf8)), (reader, _, _, _) = session(own.subject, settings)
        reader.start(settings, waiting: false)
        // The round before it has no beat, so nothing in it that bends the beat.
        let first = try #require(reader.passages.first { !$0.isPractice }, "\(own.name): nothing to play")
        #expect(own.isThere(first), "\(own.name): \(first.caption ?? "") \(first.symbols.map(\.name)) \(first.piece.signs) \(first.piece.lines.flatMap(\.words).map { "\($0)" })")
        reader.stop()
    }

    /// Rows by ear: right as they were heard, on staves that reach as far as their notes.
    @Test(arguments: [([24, 28, 31, 96, 100, 103], 6), ([60, 64, 67], 14)]) func rowsByEar(_ keys: [Int], _ count: Int) throws {
        var settings = Settings()
        (settings.autoNotes, settings.count, settings.spacing, settings.duration) = (false, count, 1.2, 0.2)
        let (reader, _, _, hand) = session(.notes, settings), row = nextQuestion(from: keys, count: count, after: [])
        reader.ask(Question(row: row), settings, isNew: false)
        hand.go(Clock.now + 120) { reader.phase == .stopped || reader.score.answers > 0 }
        #expect(reader.score.answers == 1 && reader.score.right == 1)
        let own = try #require(reader.passages.first { $0.tapping?.isHeard != true })
        #expect(own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.key) == row)
        for line in own.piece.lines {
            let heads = line.heads.map(\.y)
            #expect(!heads.isEmpty && heads.allSatisfy { $0 >= 0 && $0 <= line.height }, "\(heads) of \(line.height)")
            #expect(line.staves.allSatisfy { $0 >= 0 && $0 + 4 * Engraver.space <= line.height })
        }
        reader.stop()
    }

    /// The question names the key and not how many signs it has.
    @Test(arguments: [("signature:signs17", "Play the sharps or flats of B♭ minor in their order, then B♭", "B♭ E♭ A♭ D♭ G♭"), ("scale:halfWhole", "Play .*diminished scale.*", "([A-G].? ?){9}")])
    func theory(_ item: String, _ asks: String, _ says: String) async throws {
        let settings = try Settings(saved: Data("{\"autoTheory\":false,\"theory\":{\"isTheory\":true,\"kinds\":[\"\(Quiz.kind(item)!.rawValue)\"],\"chosen\":[\"\(item)\"],\"spacing\":2.5}}".utf8))
        let folder = scratch.appending(path: UUID().uuidString), asker = Asker(Player(), Statistics(folder.appending(path: "statistics")), Course(.theory, settings, folder.appending(path: "course")))
        asker.enter()
        asker.start(settings)
        await go(20) { asker.phase == .answering }
        let own = try #require(asker.question), text = try #require(own.asks)
        #expect(try own.item == item && text.wholeMatch(of: try Regex(asks)) != nil, "\(text)")
        #expect(text.firstMatch(of: /[0-9]/) == nil)
        for moment in own.answer {
            for note in moment { asker.key(note.key, true) }
            await go(0.2)
            for note in moment { asker.key(note.key, false) }
            await go(0.1)
        }
        await go(2) { asker.score.answers > 0 }
        #expect(asker.score.answers == 1 && asker.score.right == 1)
        #expect(own.says.wholeMatch(of: try Regex(says)) != nil, "\(own.says)")
        asker.stop()
    }

    /// Read freely, then a section with the metronome well below its tempo, at last all of it freely: each leaves what it brought with the piece.
    @Test func piecesByTheirSteps() throws {
        let bar = "C4:4 E4:4 G4:4 E4:4", close = "D4:4 F4:4 C4:2"
        var piece = Work(id: Pieces.newID(), sheet: sheet([(0, (0..<4).flatMap { _ in [bar, bar, bar, close] }.joined(separator: " | "))]), source: .hand)
        piece.sheet.tempo = 100
        Pieces.shared.save(piece)
        let id = piece.id, all = 0..<16
        #expect(piece.next == .firstReading)
        func play(_ bars: Range<Int>, isFree: Bool, pushes: Bool, _ seconds: Double) -> SightReader {
            let (reader, _, _, hand) = session(.passages, Settings())
            reader.start(Settings(), waiting: false, part: .init(id: id, bars: bars, tempo: pushes ? 60 : 100, isFree: isFree, repeats: false, pushes: pushes))
            hand.go(Clock.now + seconds) { isFree && reader.phase == .stopped }
            reader.stop()
            return reader
        }
        let first = play(all, isFree: true, pushes: false, 240)
        #expect(first.report?.hasPrefix("Free tempo · ") == true, "\(first.report ?? "nothing")")
        let read = try #require(Pieces.shared[id])
        #expect(all.allSatisfy { read.plays[$0]?.count == 1 && read.plays[$0]?.last?.share == 1 })

        let section = try #require(read.sections.first)
        #expect(read.sections.count > 1 && section.lowerBound == 0)
        let pushed = play(section, isFree: false, pushes: true, 75)
        #expect(pushed.passages.allSatisfy { $0.tempo >= 60 } && pushed.passages.contains { $0.tempo > 60 })
        let after = try #require(Pieces.shared[id])
        #expect(section.allSatisfy { (after.plays[$0]?.count ?? 0) > 1 } && after.hold(section) >= .begun)
        #expect((section.upperBound..<16).allSatisfy { after.plays[$0]?.count == 1 })

        let last = play(all, isFree: true, pushes: false, 240)
        #expect(last.report?.hasPrefix("Free tempo · ") == true)
        let curve = try #require(Pieces.shared.freely)
        #expect(curve.id == id && curve.first == 0 && curve.tempos.compactMap(\.self).count >= 14, "\(curve.tempos)")
    }
}
