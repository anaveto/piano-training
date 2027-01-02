import Foundation
import Testing

/// What is to be played is known before the first note, and the exercise is worth its time: "what is the point of a lead sheet that asks you to play literally one note. and why doesn't it have the instructions? i assumed G7 meant play G7 yet i was
/// marked wrong", "how is that level 1.0 to read there's literalyl a single note you're asked to play?"
@MainActor struct BeforeTheFirstNoteTests {
    init() { begin() }

    // MARK: Tunes made for this

    /// Eight bars in C, a half note E and one G in each, with these chords: the bar, and the letter, semitones and kind of each.
    private func tune(_ id: String, _ chords: [(bar: Int, letter: Int, semitones: Int, kind: String)], busy: Bool = false) -> String {
        let bar = busy ? Array(repeating: "[30,0,8,0,1,1,0]", count: 8).joined(separator: ",") : "[30,0,2,0,1,1,0],[32,0,2,0,1,1,0]"
        let bars = (0..<8).map { number in "{\"n\":[\(bar)],\"c\":[\(chords.filter { $0.bar == number }.map { "[0,\($0.letter),\($0.semitones),\"\($0.kind)\"]" }.joined(separator: ","))]}" }.joined(separator: ",")
        return #"{"id":"\#(id)","title":"\#(id)","by":"","styles":[],"from":"made for this test","minor":false,"extracts":[{"time":[4,4],"sharps":0,"level":5,"number":1,"bars":[\#(bars)]}]}"#
    }
    private func book(_ tunes: [String]) throws -> LeadBook {
        let file = scratch.appending(path: UUID().uuidString + ".leads")
        try (Data("[\(tunes.joined(separator: ","))]".utf8) as NSData).compressed(using: .lzma).write(to: file)
        return LeadBook([file])
    }
    private let one = [(bar: 0, letter: 4, semitones: 7, kind: "7")], two = [(bar: 0, letter: 4, semitones: 7, kind: "7"), (4, 4, 7, "m7")], three = [(bar: 0, letter: 0, semitones: 0, kind: ""), (3, 3, 5, ""), (6, 4, 7, "7")]
    private func exercise(_ book: LeadBook, _ tune: Int, _ way: LeadWay) throws -> LeadExercise { try #require(LeadExercise(book.tunes[tune], book.music(book.all[tune]), way, sharps: 0, tempo: 80)) }

    /// One symbol for the whole page: its first bar is written out. With more, up to the second symbol.
    @Test(arguments: [(0, 1920), (1, 4 * 1920), (2, 3 * 1920)]) func theFirstNoteStandsThere(_ number: Int, _ ends: Int) throws {
        #expect(try exercise(book([tune("one", one), tune("two", two), tune("three", three)]), number, .bass).opening == ends)
    }

    /// Of one chord from beginning to end nothing is left to find while the app plays the tune; G7 and Gm7 have one bass note, and are two chords.
    @Test(arguments: [(0, false, false), (1, false, true), (2, true, true)]) func whatHasSomethingToFind(_ number: Int, _ basses: Bool, _ chords: Bool) throws {
        let own = try book([tune("one", one), tune("two", two), tune("three", three)]), place = own.all[number]
        #expect(own.changes(place, .bass) == basses && own.changes(place, .block) == chords)
    }

    /// The level says how hard the user's part is: one symbol is next to nothing whatever the tune has, more symbols are more, and a whole chord is more than its bass note.
    @Test func theLevelIsThatOfThePart() throws {
        let own = try book([tune("one", one), tune("three", three), tune("one busy", one, busy: true), tune("three busy", three, busy: true)])
        func level(_ number: Int, _ way: LeadWay) -> Double { own.part(own.all[number], way) }
        #expect(own.level(own.all[0]) == 5)
        #expect(level(0, .bass) < 0.5 && level(0, .block) < 1, "\(level(0, .bass)), \(level(0, .block))")
        #expect(level(0, .bass) < level(1, .bass) && level(1, .bass) < level(1, .block))
        #expect(level(0, .bass) == level(2, .bass) && level(1, .block) == level(3, .block))
    }

    // MARK: In words

    /// Every item of every training says above the music what is to be played; in a check-up and in free tempo, too.
    @Test(arguments: [Guide.Facts(), .init(isCheckUp: true), .init(waits: true)]) func everythingSaysWhatToPlay(_ facts: Guide.Facts) {
        let silent = SourcesTests.items.flatMap { subject, items in items.filter { Guide.of(subject, $0, Settings(), facts).map { $0.task.trimmingCharacters(in: .whitespaces).count < 8 } ?? true }.map { "\(subject.rawValue) \($0)" } }
        #expect(silent.isEmpty, "\(silent)")
        #expect(SourcesTests.items.count > 12)
    }

    /// "i assumed G7 meant play G7": the line names the note of the first symbol there, says that the chord is not asked for, and who plays the tune.
    @Test func theNoteAndNotTheChord() throws {
        let example = try exercise(book([tune("three", three)]), 0, .bass).example
        #expect(example == "C for C")
        let own = try #require(Guide.of(.leads, "bass:0", Settings(), .init(example: "B♭ for B♭7")))
        #expect(own.task == "Left hand: only the bass note of each symbol, not the chord: B♭ for B♭7. Keep the bass note low, and near the one before. The app plays the tune.")
        #expect(own.rows.first { $0.head == "What the app plays" }?.text.hasPrefix("The tune. You accompany it, as you would a singer.") == true)
    }

    // MARK: While it is played

    private func harmony(_ progression: String, _ voicing: Voicing) -> Sitting {
        var settings = Settings()
        (settings.autoHarmony, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys, settings.harmony.isFree) = (false, [progression], [voicing], [MusicKey(rawValue: 7)], false)
        return Sitting(.harmony, with: settings)
    }
    private func moments(_ passage: Passage) -> [Int] { Set(passage.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start)).sorted() }
    /// The first round is in free tempo and does not count: what is played at the second chord of the one after it.
    private func atTheSecondChord(_ own: Sitting, _ play: @escaping (Hit) -> [Hit]) {
        own.hand.change = { [unowned own] number, tick, _, hit in
            number == own.reader.passages.firstIndex { !$0.isFree } && tick == moments(own.reader.passages[number])[1] ? play(hit) : [hit]
        }
    }

    /// The user's "Spain": B, D and F over G7 were red without a word. They belong to the chord, and only its bass note is asked for.
    @Test func theRestOfTheChordIsToldAsSuch() throws {
        let own = harmony("ii7-V7-Imaj7*2", .root)
        atTheSecondChord(own) { hit in [hit] + [59, 62, 65].map { Hit(key: $0, on: hit.on, off: hit.off, vel: hit.vel) } }
        let report = try own.report("% right"), passage = try #require(own.reader.passages.first { !$0.isFree }), info = passage.reasons.flatMap(\.info)
        #expect(info.filter { $0.contains("it belongs to G7, and only the bass note is asked for here") }.count == 3, "\(info)")
        #expect(report.contains("bar 2 of 8: B belongs to G7, and only the bass note is asked for; bar 2 of 8: D belongs to G7, and only the bass note is asked for; 1 more"), "\(report)")
        #expect(passage.loss?.contains("3 notes of the chords too many: only the bass notes are asked for") == true, "\(passage.loss ?? "nothing")")
        own.reader.stop()
    }

    /// "i played d3, the app says D2, yet it was green": what was right in another octave is drawn where it was played; what was wrong shows where it belongs.
    @Test(arguments: [(12, true), (24, false)]) func whatWasPlayedIsDrawn(_ up: Int, _ isRight: Bool) throws {
        let own = harmony("I-V-vi-IV", .root)
        atTheSecondChord(own) { hit in [Hit(key: hit.key + up, on: hit.on, off: hit.off, vel: hit.vel)] }
        _ = try own.report("% right")
        let passage = try #require(own.reader.passages.first { !$0.isFree }), second = moments(passage)[1], note = try #require(passage.piece.notes.indices.first { passage.piece.notes[$0].start == second && passage.piece.notes[$0].key > 0 })
        #expect(passage.piece.notes[note].key == 43 && passage.marks[note] == (isRight ? .right : .wrong))
        #expect(passage.elsewhere(note) == (isRight ? 55 : nil))
        let drawn = own.reader.rows.filter { $0.passage === passage }.flatMap { $0.elsewhere(colored: true) }
        #expect(drawn.map(\.key.key) == (isRight ? [55] : []) && drawn.allSatisfy { $0.mark == .right })
        own.reader.stop()
    }

    // MARK: The check-up

    /// A symbol names its bass note by its letter, the same in every key: the check-up asks for it once.
    @Test func bassNotesAreAskedForOnce() {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let course = Course(.leads, Settings(), scratch.appending(path: UUID().uuidString))
        course.begin()
        let item = course.next()
        #expect(course.isPlacing && course.kind(of: item) == "bass")
        course.played(harmony: item, share: 1)
        #expect(course.placement?.kinds?["bass"]?.verdict == 2 && course.kind(of: course.next(not: item)) != "bass")
    }
}
