import Foundation
import Testing

/// Progressions: which chords stand above the music and in which form, in which keys they come, and what is said of them. Chords that were played once, and a left hand taken from a piece.
@MainActor struct HarmonyTests {
    init() { begin() }

    /// What stands above the staves of an exercise.
    private func symbols(_ own: Sitting, _ number: Int = 0) -> [String] { own.reader.passages[number].tapping?.symbols.map(\.name) ?? [] }

    /// From the easiest on: one chord, of it the lowest note alone, in the key in which most songs have it.
    @Test func oneChordFirst() throws {
        let own = try Sitting(.harmony, "{}")
        #expect(own.names == ["One chord: I"])
        #expect(own.reader.guide?.task == "Left hand: only the bass note of each symbol, not the chord: D for Dm7. Keep the bass note low, and near the one before. No beat: take the time you need.")
        #expect(Set(symbols(own)) == ["G"], "\(own.reader.course.learning)")
        #expect(Set(own.reader.passages[0].piece.notes.filter { $0.key > 0 }.map { $0.key % 12 }) == [7])
        #expect(try own.report("% right").hasPrefix("One chord in G: 100% right"))
    }

    /// By chord symbols, whose notes come up afterwards.
    @Test func chordSymbols() throws {
        let own = try Sitting(.harmony, #"{"autoHarmony":false,"harmony":{"progressions":["ii7-V7-Imaj7*2"],"voicings":["rootless"]}}"#), first = own.reader.passages[0]
        #expect(own.names == ["ii7 V7 Imaj7"])
        #expect(Array(symbols(own).prefix(3)) == ["Dm7", "G7", "Cmaj7"])
        #expect(first.secret == Set(first.piece.notes.indices))
        // The first chord shows where to begin.
        #expect(first.piece.notes.indices.filter { first.piece.notes[$0].key > 0 }.allSatisfy { first.isSeen($0) == (first.piece.notes[$0].start == 0) })
        #expect(try own.report("% right").hasPrefix("ii7 V7 Imaj7 in C: 100% right"))
        // Those of the last bar when the last key is up.
        own.hand.go(Clock.now + 1)
        #expect(first.piece.notes.indices.allSatisfy(first.isSeen))
        try own.until { $0.reader.passages.last?.piece.key.name == "F" }
        #expect(Array(symbols(own, own.reader.passages.count - 1).prefix(3)) == ["Gm7", "C7", "Fmaj7"])
    }

    /// By numerals, in a pattern: each chord on the first beat, and half a beat before the third.
    @Test func numeralsInAPattern() throws {
        let own = try Sitting(.harmony, #"{"autoHarmony":false,"harmony":{"progressions":["ii7-V7-Imaj7*2"],"voicings":["rootless"],"shown":"Numerals","pattern":"Charleston"}}"#)
        #expect(Array(symbols(own).prefix(3)) == ["ii7", "V7", "Imaj7"])
        #expect(Set(own.reader.passages[0].piece.notes.filter { $0.key > 0 && $0.start < 1920 }.map(\.start)) == [0, 720])
        #expect(try own.report("% right").hasPrefix("ii7 V7 Imaj7 in C: 100% right"))
    }

    /// A progression in minor comes in the minor keys.
    @Test func minor() throws {
        let own = try Sitting(.harmony, #"{"autoHarmony":false,"harmony":{"progressions":["iiø7-V7♭9-i7*2"]}}"#)
        #expect(own.names == ["iiø7 V7♭9 i7"])
        #expect(Array(symbols(own).prefix(3)) == ["Dm7♭5", "G7♭9", "Cm7"])
        let report = try own.report("% right")
        #expect(report.hasPrefix("iiø7 V7♭9 i7 in Cm: 100% right"))
    }

    /// With the metronome they take turns, one a day, and a new one comes once each had its turn since the last new one, although none gets beyond 60 beats a minute.
    @Test func aNewOneWhenEachHadItsTurn() throws {
        var day = 0, turns: [String] = []
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }
        var settings = Settings(); settings.harmony.isFree = false
        let course = Course(.harmony, settings, scratch.appending(path: UUID().uuidString)), push = settings.push
        course.today = { day }; course.hasOneKey = true
        while day < 40 {
            course.begin()
            let group = Harmony.group(course.next()), id = Course.id(harmony: group)
            var climb = try #require(course.climb(harmony: group), "\(group) on day \(day)"), rounds = 0
            while !climb.isOver, rounds < 100 {
                var turn = Climb.Turn.free
                if case .graded(let tempo) = climb.round { turn = tempo <= 60 ? .clean : .mistake }
                rounds += 1
                _ = climb.count(turn, push)
                _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? climb.clean.last : nil)
            }
            course.played(harmony: "\(group):\(climb.key)", share: 1, climb: climb)
            turns.append(group)
            day += 1
        }
        let new = turns.indices.filter { !turns[..<$0].contains(turns[$0]) }
        for (last, next) in zip(new, new.dropFirst() + [turns.count]) { #expect(next - last <= Set(turns[...last]).count, "after day \(last): \(turns)") }
        for (number, own) in turns.enumerated() {
            guard let last = turns[..<number].lastIndex(of: own) else { continue }
            #expect(Set(turns[..<last]).subtracting(turns[last..<number]).isEmpty, "\(own) on day \(number) before others: \(turns)")
        }
    }

    // MARK: One's own

    /// Chords that were played: each has its name, the last ones are taken back and played again, and then they come in one key after the other.
    @Test func ownChordsInEveryKey() throws {
        var own = OwnChords()
        func play(_ chords: [[Int]]) {
            for keys in chords {
                for key in keys { own.key(key, true, Clock.now) }
                for key in keys { own.key(key, false, Clock.now + 0.2) }
                Clock.now += 0.7
            }
        }
        #expect(own.isEmpty && !own.isExercise && own.told == "Play two or more chords, one after the other, as fast as they should go.")
        play([[48, 64, 67, 70], [41, 63, 69, 72], [46, 62, 65, 69]])
        #expect(own.names == ["C7", "F7", "B♭maj7"])
        own.removeLast(); own.removeLast()
        #expect(own.names == ["C7"] && own.told == "C7" && !own.isEmpty && !own.isExercise)
        play([[41, 63, 69, 72], [46, 62, 65, 69]])
        #expect(own.names == ["C7", "F7", "B♭maj7"] && own.told == "C7   F7   B♭maj7" && own.isExercise)
        let work = own.work(every: true)
        Pieces.shared.save(work)
        #expect(work.excerpts.map(\.name) == ["as played", "1st position on", "2nd position on"])
        #expect(Pieces.shared.items.count >= 3 * 15)
        let session = try Sitting(.passages, "{}")
        #expect(session.names.first?.contains("C7 F7 B♭maj7") == true, "\(session.names)")
        #expect(try session.report("% right").contains("100% right"))
        try session.until { Set($0.reader.passages.map(\.piece.key)).count > 1 }
        #expect(session.reader.accuracy == 1)
    }

    /// The left hand of a bar that was written goes under the chords of a progression.
    @Test func leftHandOfABar() throws {
        let bar = sheet([(1, "C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8")], title: "Mine")
        let own = try #require(Accompaniment(bar, bar: 0, id: "mine/0"))
        var settings = try Settings(saved: Data(#"{"autoHarmony":false,"harmony":{"progressions":["I-V-vi-IV"],"voicings":["close"]}}"#.utf8))
        settings.harmony.own.append(own)
        settings.harmony.chosenOwn = own.id
        let session = Sitting(.harmony, with: settings), first = session.reader.passages[0]
        #expect(first.caption?.contains("left hand as in Mine, bar 1") == true, "\(first.caption ?? "")")
        // The root, the fifth, the third, the fifth under the first chord.
        let left = first.piece.notes.filter { $0.staff == 1 && $0.key > 0 && $0.start < 1920 }.sorted { $0.start < $1.start }
        #expect(left.map { $0.key - left[0].key } == [0, 7, 4, 7, 0, 7, 4, 7] && left[0].key % 12 == 0)
        #expect(try session.report("% right").contains("100% right"))
    }

    /// In the first steps and in each progression, voicing and key the left hand stays under all that the right one has in the same bar.
    @Test func handsKeepTheirPlace() {
        for progression in Progression.all { for voicing in Voicing.allCases where voicing.suits(progression) { for key in progression.keys {
            guard let own = HarmonyExercise(progression, voicing, in: key, tempo: 60, rounds: 1) else { Issue.record("\(progression.title), \(voicing), \(key.name): none"); continue }
            #expect(barWhereHandsMeet(own.sheet) == nil, "\(progression.title), \(voicing), \(key.name)")
        } } }
        for stage in FirstSteps.Stage.allCases { for key in (0..<30).map({ MusicKey(rawValue: $0) }) { for seed in 0..<5 {
            let own = FirstSteps(level: (Double(stage.rawValue) + 0.5) / Double(FirstSteps.Stage.allCases.count), key: key, seed: seed)
            #expect(barWhereHandsMeet(own.sheet) == nil, "\(own.id)")
        } } }
    }

    /// "I can't play this" to everything ends the check-up, in progressions and in lead sheets.
    @Test(arguments: [Subject.harmony, .leads]) func checkUpWithoutAnAnswer(_ subject: Subject) throws {
        guard Subject.there.contains(subject) else { return }
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try Sitting(subject, #"{"heard":{}}"#)
        #expect(own.reader.isCheckUp)
        var taps = 0
        while own.reader.isCheckUp, own.reader.phase != .stopped, taps < 25 { own.reader.pass(); taps += 1; own.hand.go(Clock.now + 1) }
        #expect((1..<25).contains(taps))
        #expect(!own.reader.isCheckUp)
    }

    // MARK: The notes of a chord in the left hand

    /// On C, from the bottom, while the app plays the root: the 9 in its place, an 11 or 13 in that of the fifth. A plain 11 is heard without the third, which rubs against it; a minor one keeps it.
    @Test(arguments: [
        ("m11", "D E♭ F B♭"), ("m11♭5", "D E♭ F B♭"), ("11", "D F G B♭"), ("maj11", "D F G B"), ("7♯11", "C E F♯ B♭"), ("9", "D E G B♭"), ("m9", "D E♭ G B♭"), ("7♭9", "D♭ E G B♭"), ("13", "D E A B♭"), ("9sus4", "D F G B♭"),
        // Nothing above the seventh: as it is.
        ("7", "C E G B♭"), ("", "C E G")
    ]) func whatTheSymbolNamesAboveTheSeventhIsThere(_ kind: String, _ notes: String) throws {
        let chord = Numeral(letter: 0, semitones: 0, type: try #require(ChordType(rawValue: kind))), hands = try #require(Voicing.left.voiced([chord], in: MusicKey(rawValue: 7)))
        #expect(hands[0][1].map { Chord.name(Written(step: $0.step, alter: $0.alter)) }.joined(separator: " ") == notes)
    }
    /// Any of its notes can be the lowest. Under a tune of all kinds of chords it is the plain seventh chord.
    @Test func eachNoteOfAChordCanBeTheLowest() throws {
        let kind = try #require(ChordType(rawValue: "m11"))
        #expect(Voicing.left.forms(kind) == ["9-3-11-7", "3-11-7-9", "11-7-9-3", "7-9-3-11"] && Voicing.close.forms(kind) == ["1 | 9-3-11-7", "1 | 3-11-7-9", "1 | 11-7-9-3", "1 | 7-9-3-11"])
        #expect(Voicing.left.forms(kind, mixed: true) == ["1-3-5-7", "3-5-7-1", "5-7-1-3", "7-1-3-5"])
    }
}

/// The first bar in which the left hand comes up to the lowest key of the right one or over it, at whatever moment of the bar.
func barWhereHandsMeet(_ sheet: Sheet) -> Int? {
    sheet.bars.indices.first { bar in
        func keys(_ staff: Int) -> [Int] { sheet.bars[bar].voices.filter { $0.staff == staff }.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }
        guard let right = keys(0).min(), let left = keys(1).max() else { return false }
        return left >= right
    }
}
