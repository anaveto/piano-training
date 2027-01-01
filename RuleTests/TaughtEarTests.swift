import Foundation
import Testing

/// What transposing by ear, the questions on tunes and free play teach, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
@MainActor struct TaughtEarTests {
    init() { begin() }
    private static let cMajor = MusicKey(rawValue: 7), cMinor = MusicKey(rawValue: 19)

    private func name(_ note: Written) -> String { ["C", "D", "E", "F", "G", "A", "B"][note.step % 7] + String(repeating: note.alter < 0 ? "♭" : "♯", count: abs(note.alter)) }

    /// Strikes the keys together: whether that is the right answer.
    private func isRight(_ question: Question, _ keys: [Int]) -> Bool {
        var attempt = Attempt(question, exact: false), last = Attempt.Verdict.open
        for key in keys { last = attempt.key(key, true); if last == .wrong { return false } }
        return last == .complete && attempt.advance() == .right
    }

    // MARK: By ear

    /// Open Music Theory, "Minor Scales": the harmonic minor scale has a raised leading note, B in C minor, F♯ in G minor, C♯ in D minor, E in F minor. Keys by their signature: 22 is A minor.
    @Test(arguments: [(19, 59, "B"), (20, 66, "F♯"), (21, 61, "C♯"), (18, 64, "E"), (6, 71, "B")])
    func theFirstNotesAreOfTheKey(_ key: Int, _ note: Int, _ written: String) { #expect(Question.begins([(note, 0)], [(36, 480)], in: MusicKey(rawValue: key)).map(name) == [written]) }
    /// Where both hands begin together, both stand there, the lower one first.
    @Test func bothHandsBeginTogether() { #expect(Question.begins([(67, 0)], [(47, 0)], in: Self.cMinor).map(name) == ["B", "G"]) }

    /// Wikipedia, "Nashville Number System": "1/5 means the 1 chord with a 5 bass note", a number of the key. C/E, G/B and F/G in C major, Cm/E♭ in C minor; a bass note that is the root is not named.
    @Test(arguments: [("I", 2, 4, "I over 3"), ("V", 6, 11, "V over 7"), ("IV", 4, 7, "IV over 5"), ("i", 2, 3, "i over ♭3"), ("V7", 4, 7, "V7")])
    func theBassHasItsNumber(_ numeral: String, _ letter: Int, _ semitones: Int, _ name: String) { #expect(Shift.number(Numeral(numeral), over: (letter, semitones)) == name) }
    /// Open Music Theory, "Roman Numerals": V+ is augmented. Wikipedia, "Sixth chord": an added sixth and a first inversion share the 6, which in a numeral is the inversion.
    @Test(arguments: [(0, 0, "6", "I(add6)"), (3, 5, "m6", "iv(add6)"), (4, 7, "aug", "V+"), (4, 7, "7", "V7"), (6, 10, "", "♭VII"), (1, 2, "m7", "ii7")])
    func aChordHasItsNumber(_ letter: Int, _ semitones: Int, _ type: String, _ name: String) throws { #expect(Shift.number(Numeral(letter: letter, semitones: semitones, type: try #require(ChordType(rawValue: type)))) == name) }
    /// On the page of a whole tune, too: its numbers tell each bass note that is not the root.
    @Test(.enabled(if: LeadBook.isThere)) func aTuneTellsItsBassNotes() throws {
        let tune = try #require(LeadBook.shared.tunes.first { tune in !tune.minor && tune.song?.changes.contains { $0.chord.bass.map { $0.semitones == 4 } == true && $0.chord.semitones == 0 } == true })
        #expect(try #require(WholeTune(tune, in: Self.cMajor, isNumbered: true)).chords.contains { $0.name.hasPrefix("I") && $0.name.hasSuffix(" over 3") && $0.bass.key % 12 == 4 })
    }

    /// C F G C, a bar each, with a tune that has the third of every chord; two notes a second.
    private static let bars: [(tune: [Int], bass: Int, left: [Int])] = [([72, 76, 79, 76], 48, [52, 55]), ([77, 81, 84, 81], 41, [45, 48]), ([79, 83, 86, 83], 43, [47, 50]), ([84, 79, 76, 72], 48, [52, 55])]
    private func heard(bass: Bool = true, left: Bool) -> (Question, Recall.Heard) {
        var want = Recall.Want(phrases: [0], bars: 4), strokes: [Recall.Stroke] = []
        for (number, bar) in Self.bars.enumerated() {
            want.chords.append((1920 * number, 1920 * number + 1920, "", bar.bass % 12, [(bar.bass + 4) % 12]))
            for (place, key) in bar.tune.enumerated() {
                want.line.append((key, 1920 * number + 480 * place))
                strokes.append(.init(key: key, on: Double(4 * number + place) / 2, off: Double(4 * number + place) / 2 + 0.4))
            }
            for key in (bass ? [bar.bass] : []) + (left ? bar.left : []) { strokes.append(.init(key: key, on: Double(2 * number), off: Double(2 * number) + 1.9)) }
        }
        var question = Question(item: "backed:x", kind: .backed, key: Self.cMajor)
        question.want = want
        return (question, Recall.listen(strokes, to: want))
    }
    @Test func theTuneWithItsChordsIsRight() { #expect(heard(left: true).1.isRight) }
    /// It is told what was missing, and nothing that was there.
    @Test(arguments: [(true, false, "The tune and its bass are there. Chords with their third or seventh only in the tune: 4 of 4"), (false, true, "The tune is there. Chords without their bass note or third: 4 of 4")])
    func whatWasMissingIsTold(_ bass: Bool, _ left: Bool, _ words: String) {
        let (question, own) = heard(bass: bass, left: left)
        #expect(!own.isRight && question.told(own) == words)
    }

    /// Two bars for both hands, ten notes over four: with the bass and seven of them it is the tune, but too little of it; without the bass that is said.
    @Test(arguments: [(7, true, "Too few notes of the upper line: 7 of 10"), (10, false, "The upper line is there, the bass is not")])
    func ofBothHandsToo(_ count: Int, _ bass: Bool, _ words: String) {
        let line = [72, 74, 76, 77, 79, 77, 76, 74, 72, 71], low = [48, 43, 48, 43]
        var question = Question(item: "hands:5", kind: .hands, key: Self.cMajor)
        let want = Recall.Want(line: line.enumerated().map { ($1, 360 * $0) }, phrases: [0], low: low.enumerated().map { ($1, 960 * $0) }, bars: 2)
        question.want = want
        let strokes = line.prefix(count).enumerated().map { Recall.Stroke(key: $1, on: Double(360 * $0) / 960, off: nil) } + (bass ? low : []).enumerated().map { Recall.Stroke(key: $1, on: Double($0), off: nil) }
        let own = Recall.listen(strokes, to: want)
        #expect(!own.isRight && question.told(own) == words)
    }
    /// As the guide says it: three of four chords, and of two or three chords one may lack something.
    @Test(arguments: [(1, 0), (2, 1), (3, 1), (4, 1), (8, 2), (12, 3)]) func soManyChordsMayBeOff(_ count: Int, _ spare: Int) {
        #expect(Recall.Want(chords: (0..<count).map { ($0, $0 + 1, "", 0, []) }).spare == spare)
    }

    // MARK: Questions on tunes and passages

    /// Open Music Theory, "Chord Symbols": the most common addition to a triad is a seventh; a seventh chord has one of them. C major after Dm7 and G7, where the tune has C or Cmaj7.
    @Test(arguments: [([60, 64, 67, 71], [60, 64, 67], true), ([60, 64, 67, 71], [60, 64, 67, 71], true), ([60, 64, 67, 71], [60, 64, 67, 70], false), ([60, 64, 67, 71], [60, 64, 67, 70, 71], false),
                      ([60, 64, 67], [60, 64, 67], true), ([60, 64, 67], [60, 64, 67, 71], true), ([60, 64, 67], [60, 64, 67, 70, 71], false), ([57, 60, 64, 67], [57, 60, 64], true), ([57, 60, 64, 67], [57, 60, 64, 68], false)] as [([Int], [Int], Bool)])
    func theGoalIsRightWithItsSeventhAndWithout(_ goal: [Int], _ keys: [Int], _ right: Bool) {
        var question = Question(item: "aims:major:I", kind: .aims, key: Self.cMajor)
        question.lead(to: goal.map { Written(key: $0) })
        question.says = "ii–V of I in C major"
        #expect(isRight(question, keys) == right)
    }

    /// "Roman Numerals": a capital for a major third, a small one for a minor third. iii in C major is no E major.
    @Test(arguments: [("iii", "m7", true), ("iii", "", false), ("V", "", true), ("V", "m", false), ("♭VI", "maj7", true), ("♭VI", "m", false), ("i", "m", true), ("i", "", false)])
    func aGoalIsTheChordThatIsNamed(_ name: String, _ type: String, _ isIt: Bool) {
        #expect(ExampleBook.reaches(.init(id: "x", level: 1, isMinor: false, from: 0, to: 4, more: [2, 4, type, name]), name) == isIt)
        #expect(ExampleBook.reaches(.init(id: "x", level: 1, isMinor: false, from: 0, to: 4, more: [name, 8, [[0, 0, "", "I"], [6, 11, "7", "V7/\(name)"], [2, 4, type, name]] as [[Any]]]), name) == isIt)
    }

    /// Open Music Theory, "Seventh Chords": one seventh, major or minor. Mulholland and Hojnacki, Harmony 2: ♭9 on a dominant. In half steps over the root.
    @Test(arguments: [("", "I", [2, 9, 11]), ("", "V", [1, 2, 9, 10]), ("7", "V7", [1, 2, 9]), ("7", "♭VI7", [2, 9]), ("maj7", "IVmaj7", [2, 9]), ("m", "ii", [2, 10]), ("m7", "ii7", [2])] as [(String, String, Set<Int>)])
    func whatMayBeAdded(_ type: String, _ name: String, _ added: Set<Int>) throws { #expect(Question.added(to: try #require(ChordType(rawValue: type)), name) == added) }

    /// Puget Sound, Music Theory for the 21st-Century Classroom, 27.4: in vii°7 the sixth note of the key is the seventh of the chord, and goes to the fifth; 27.3: the seventh of V7 goes down.
    @Test(.enabled(if: ExampleBook.isThere), arguments: [("goes:minor:ninth", "the seventh of vii"), ("goes:minor:seventh", "the seventh of V"), ("goes:major:seventh", "the seventh of V")])
    func aNoteIsNamedByItsChord(_ item: String, _ words: String) throws {
        for _ in 0..<12 { #expect(try #require(Question.theory(item, in: item.contains("minor") ? Self.cMinor : Self.cMajor, tempo: 90)).says.contains(words)) }
    }

    /// What the judging takes as right stands under "What counts": one octave for a line, doubled notes and the ninth for chords, the seventh of a goal.
    @Test(arguments: [(Subject.shift, "phrase:2", "in any octave that you stay in"), (.shift, "row", "may be doubled in another octave. The ninth of V7 may be added."), (.theory, "aims:major:I", "with its seventh or without"), (.byEar, "melody:3", "drawn in the nearest octave that has room"),
                      (.theory, "onward:major:2", "on a V chord ♭9 too"), (.theory, "suits:major:V7/ii", "in any octave that you stay in"), (.theory, "ornament:trill", "in any octave that you stay in"), (.theory, "goes:major:leading", "The right answer.")])
    func whatCountsIsSaid(_ subject: Subject, _ item: String, _ words: String) throws {
        let item = item == "row" ? try #require(Shift.items.first { $0.hasPrefix("row:") }) : item
        #expect(try #require(Guide.of(subject, item, Settings())).rows.first { $0.head == "What counts" }?.text.contains(words) == true)
    }

    // MARK: Own playing and free play

    /// A note that came as near to its time as the right ones, and is red, was not too late: its trill was left out, or the player marked it. One that came much later was.
    @Test(.enabled(if: !Library.shared.extracts.isEmpty, "this copy of the app has no music"), arguments: [(12, nil), (-20, nil), (400, "late"), (-400, "early")] as [(Int, String?)])
    func aRedNoteIsNotAlwaysLate(_ came: Int, _ word: String?) throws {
        let library = Library.shared, names = Dictionary(grouping: library.extracts.indices.filter { library.extracts[$0].layout == .two && library.extracts[$0].swing == 0 }, by: library.id).values.filter { $0.count == 1 }.map { $0[0] }.sorted()
        let take = try #require(names.lazy.compactMap { index -> OwnPlaying.Take? in
            guard let music = try? library.music(index) else { return nil }
            let key = music.sharps + 7 + (library.extracts[index].isMinor ? 15 : 0)
            guard let piece = try? library.piece(index, in: MusicKey(rawValue: key)), let slips = Slips(piece, hand: nil, tempo: 80), slips.right.count > 7 else { return nil }
            let notes = slips.right.enumerated().map { [$1.tick, $1.key, $1.staff, $0 == 3 ? 0 : 2, $0 == 3 ? came : $0 == 5 ? 30 : 0, -1, 60] }
            return .init(at: 0, kind: "reading", exercise: library.id(index), key: key, tempo: 80, beat: 480, hand: nil, notes: notes, wrong: [])
        }.first)
        #expect(Slipped.own(take)?.mistakes.map { $0.words.components(separatedBy: " ").last } == word.map { [$0] })
    }

    /// Open Music Theory, "Minor Scales": G minor has B♭ and, before G, F♯; C minor E♭ and B. F, F♯, A and B are no chord and stay as they are: no E♯.
    @Test(arguments: [([66, 67, 69, 70, 72], "F♯  G  A  B♭  C"), ([71, 72, 74, 75, 77], "B  C  D  E♭  F"), ([65, 66, 69, 71], "F  F♯  A  B"), ([60, 61, 62], "C  C♯  D"), ([69, 70, 72], "A  B♭  C")])
    func keysInMinorHaveTheirNames(_ keys: [Int], _ names: String) {
        var play = FreePlay()
        for key in keys { play.key(key, true, at: 1) }
        #expect(play.names == names)
    }
    /// Open Music Theory, "Seventh Chords": a minor triad with a major seventh is F♯ A C♯ E♯. Where that name stands, its notes have their names in it.
    @Test func aChordsNotesHaveItsNames() {
        var play = FreePlay()
        for key in [65, 66, 69] { play.key(key, true, at: 1) }
        #expect(play.chord?.symbol == "F♯m(maj7)/E♯" && play.names == "E♯  F♯  A", "\(play.chord?.symbol ?? "none") \(play.names)")
    }
}
