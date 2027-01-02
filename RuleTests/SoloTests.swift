import Foundation
import Testing

/// Improvisation: when the app plays alone, what is copied and what is one's own, and what is said at the end.
@MainActor struct SoloTests {
    init() { begin() }

    /// First the app plays alone, then the line is copied, then comes one's own; the pedal stops it and begins it again.
    @Test func listenCopyOwn() async throws {
        let own = try Soloing("tones", "I-V-vi-IV")
        #expect(own.solo.phase == .ready)
        own.solo.toggle()
        #expect(own.solo.phase == .playing)
        #expect(own.solo.takesTurns)
        // Four beats at 60 are twelve at 180 before the user's part; then the line goes along with the user, then there is none.
        await own.until { $0.solo.turn == .soon(12) }
        #expect(own.solo.beat == -12)
        #expect(own.turns == [.listen, .soon(12)])
        // Nothing was counted before the app's line.
        #expect(own.player.clicks.count <= 1, "\(own.player.clicks)")
        await own.until { $0.stage == .copy }
        #expect(own.solo.beat == 0 && own.solo.turn == .play)
        #expect(own.settings.solo.along)
        await own.until { $0.stage == .own }
        let exercise = try #require(own.solo.exercise)
        #expect(own.solo.beat == exercise.copied && exercise.round > 0)
        await own.until { $0.solo.phase == .said }
        let said = try #require(own.solo.report)
        #expect(own.says(": [0-9]+% right · the line: [0-9]+ of [0-9]+ notes · .*notes fit"), "\(said)")
        // Each fourth key was wrong.
        #expect(!said.contains(": 100% right"))
        await own.until { $0.solo.phase == .playing && $0.solo.beat > 4 }
        own.solo.toggle()
        #expect(own.solo.phase == .ready && own.solo.turn == nil)
        // A round in free tempo begins anew, one in time goes on with its bar.
        let next = try #require(own.solo.exercise)
        #expect(own.solo.beat < (own.solo.isFree ? next.first : 1), "\(own.solo.beat)")
        own.solo.stop()
    }

    /// Played by the rules of each way: the line copied and the same once more, and it is all right.
    @Test(arguments: [
        ("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7", ": 100% right · the line: ([0-9]+) of \\1 notes · your own without a gap · .* notes fit"),
        ("guide", "ii7-V7-Imaj7*2", ": 100% right · the line: ([0-9]+) of \\1 notes · your own without a gap · "),
        ("motif", "vi-IV-I-V", ": ([89][0-9]|100)% right · the line: ([0-9]+) of \\2 notes")
    ]) func byTheRules(_ way: String, _ progression: String, _ report: String) async throws {
        let own = try Soloing(way, progression)
        own.isExact = true
        own.solo.toggle()
        await own.until { $0.solo.phase == .said }
        #expect(own.says(report), "\(own.solo.report ?? "nothing")")
        own.solo.stop()
    }

    /// A line that went wrong stays: in free tempo until the player is done with it, then with the beat until it is perfect.
    @Test func wrongThenInFreeTempo() async throws {
        let own = try Soloing("tones", "I-V-vi-IV"), solo = own.solo
        solo.toggle()
        await own.until { $0.solo.phase == .said }
        let line = try #require(solo.exercise).line
        #expect(own.says("in free tempo, then once more in time$"), "\(solo.report ?? "nothing")")
        await own.until { $0.solo.asksDone }
        #expect(solo.isFree && solo.exercise?.line == line)
        own.isExact = true
        solo.done()
        #expect(solo.report == "Now in time" && !solo.isFree && solo.exercise?.line == line)
        await own.until { $0.solo.phase == .said && $0.solo.report != "Now in time" }
        #expect(own.says(": 100% right · .*perfect, on to the next one$"), "\(solo.report ?? "nothing")")
        solo.stop()
    }

    /// Trading fours: four bars of the app, at once and without a count, and four of one's own, with the beats of four seconds before them on the sign.
    @Test func tradingFours() async throws {
        let own = try Soloing("fours", "ii7-V7-Imaj7*2")
        own.isExact = true
        let begun = Clock.now
        own.solo.toggle()
        await own.until { $0.solo.beat == 0 }
        #expect(own.solo.turn == .listen && own.stage == .app)
        #expect(Clock.now - begun < 1 && own.player.clicks.isEmpty, "\(Clock.now - begun) s, \(own.player.clicks.count) ticks")
        await own.until { $0.solo.turn == .soon(12) }
        #expect(own.solo.beat == 4)
        await own.until { $0.solo.turn == .play }
        #expect(own.solo.beat == 16 && own.stage == .own)
        #expect(own.turns == [.listen] + (1...12).reversed().map { .soon($0) } + [.play])
        await own.until { $0.solo.phase == .said }
        #expect(own.says(": 100% right · .* notes fit"), "\(own.solo.report ?? "nothing")")
        #expect(own.solo.strays == 0)
        own.solo.stop()
    }

    /// The notes that fit stand on the keyboard, unless the chord symbols alone are asked for.
    @Test(arguments: [true, false]) func theNotesThatFit(_ isAsked: Bool) throws {
        let own = try Soloing("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7", isAsked ? "" : #","shows":false"#)
        #expect(own.solo.shows == isAsked)
        #expect(own.solo.guide?.task == Guide.of(.solo, "I7*4-IV7*2-I7*2-V7-IV7-I7-V7:scale", own.settings, .init(shown: isAsked ? .notes : .symbols, step: .own, isCheckUp: false))?.task)
        own.solo.stop()
    }

    /// By itself the easiest comes first, with nothing learned of it. An idea is copied, then changed, and then one like it is played: also without a mistake it goes on by one of these.
    @Test func easiestFirst() async throws {
        let own = try Soloing(saved: "{}"), course = own.solo.course, first = try #require(course.learning.first)
        #expect(course.name(first).hasPrefix("One chord in C"))
        #expect((course[first].steps, course.needed(first)) == (0, 4))
        #expect(course.standing.hasPrefix("0 of "))
        own.isExact = true
        own.solo.toggle()
        await own.until { $0.solo.phase == .said }
        #expect(own.says("^C: 100% right"), "\(own.solo.report ?? "nothing")")
        #expect(course[first].steps == 1 && own.settings.easySteps == 2)
        own.solo.stop()
    }

    /// "I can't play this" to everything ends the check-up.
    @Test func checkUpWithoutAnAnswer() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try Soloing(saved: "{}")
        #expect(own.solo.isCheckUp)
        var taps = 0
        while own.solo.isCheckUp, taps < 25 { own.solo.skip(); taps += 1 }
        #expect((1..<25).contains(taps))
        #expect(!own.solo.course.isPlacing)
        own.solo.stop()
    }

    /// Over one of the two that are chosen there is no exercise: the other one comes each time. With none left it stops, and the page says so.
    @Test func noExerciseOverIt() throws {
        let own = try Soloing(saved: #"{"autoSolo":false,"solo":{"progressions":["I-V-vi-IV","vi-IV-I-V"],"ways":["tones"],"keys":[7]}}"#), solo = own.solo, first = try #require(solo.exercise?.progression.id)
        solo.lacks = { !$0.hasPrefix(first + ":") }
        for number in 1...3 {
            solo.skip()
            #expect(solo.exercise?.progression.id == first, "after \(number)")
        }
        solo.lacks = { _ in true }
        solo.skip()
        #expect(solo.phase == .stopped && solo.exercise == nil && solo.report == "Nothing of what is chosen can be played here")
        #expect(solo.isOut)
        // What had none comes again once the page begins it anew.
        solo.lacks = { _ in false }
        solo.start(own.settings, waiting: false)
        #expect(!solo.isOut && solo.exercise != nil && solo.report == nil)
        solo.stop()
    }

    // MARK: When a key counts

    /// While the app still plays the line, or counts, a key belongs to nothing, and so does one after the last bar. Half a beat before the first bar the player has begun.
    @Test(arguments: [(false, -4.0, false), (false, -1, false), (false, -0.6, false), (false, -0.5, true), (false, 0.5, true), (true, -0.1, true), (true, 0, false), (true, 4, false)])
    func keysBeforeAndAfterCountForNothing(_ isAtTheEnd: Bool, _ off: Double, _ counts: Bool) throws {
        let own = SoloExercise(try #require(Progression.named["ii7-V7-Imaj7*2"]), .tones, in: MusicKey(rawValue: 7), plan: .init()), beat = off + (isAtTheEnd ? own.beats : 0)
        // The line as it was played to be copied, and over the rest some of the chords' notes.
        let copy = own.line.map { SoloExercise.Hit(key: $0.key, beat: $0.on, end: $0.off) }, rest = stride(from: own.copied, to: own.beats, by: 1).map { at in SoloExercise.Hit(key: 60 + own.moments.last { $0.from <= at }!.tones.min()!, beat: at, end: at + 1) }
        // F♯ is in no chord of this key.
        let plain = own.judged(copy + rest), more = own.judged(([.init(key: 66, beat: beat, end: beat + 0.1)] + copy + rest).sorted { $0.beat < $1.beat })
        #expect(plain.line == 1 && plain.right == Double(plain.count), "\(plain.text)")
        #expect((more.right < Double(more.count)) == counts && (more.fits.count > plain.fits.count) == counts, "\(more.text)")
    }

    // MARK: The bass that the app plays

    /// Half notes: the root on the first beat and the fifth on the third one, below the root where it would be too high; a bass note that the symbol names stays.
    @Test(arguments: [("I-V-vi-IV", 7, [36, 43, 43, 50, 33, 40, 41, 48]), ("I-V-vi-IV", 3, [44, 39, 39, 46, 41, 48, 37, 44]), ("I-V/3-vi-IV", 7, [36, 43, 35, 35, 33, 40, 41, 48])])
    func inASongTheRootComesBeforeTheFifth(_ progression: String, _ key: Int, _ keys: [Int]) throws {
        let bass = SoloExercise(try #require(Progression.named[progression]), .tones, in: MusicKey(rawValue: key), chords: false).backing.prefix(8)
        #expect(bass.map(\.key) == keys && bass.map(\.on) == [0, 2, 4, 6, 8, 10, 12, 14])
    }
    /// A note on each beat: those of the chord, and last the one a half step beside the next root.
    @Test func inJazzTheBassWalks() throws {
        let bass = SoloExercise(try #require(Progression.named["ii7-V7-Imaj7*2"]), .tones, in: MusicKey(rawValue: 7), chords: false).backing.prefix(16)
        #expect(bass.map(\.key) == [38, 41, 45, 42, 43, 47, 50, 37, 36, 40, 43, 40, 36, 43, 48, 37] && bass.map(\.on) == (0..<16).map(Double.init))
    }

    // MARK: The settings change

    /// By hand in C at 180: another tempo or another key asks for another exercise, and the page says where the open one went.
    @Test(arguments: [(120, 7, "C"), (180, 8, "G"), (120, 8, "G")]) func anExerciseThatIsNoLongerAskedForIsGone(_ tempo: Int, _ key: Int, _ name: String) throws {
        let own = try Soloing("tones", "I-V-vi-IV", #","keys":[7]"#)
        try #require(own.solo.exercise?.key.name == "C" && own.solo.report == nil)
        var settings = own.settings
        (settings.solo.tempo, settings.solo.keys) = (tempo, [MusicKey(rawValue: key)])
        own.solo.adopt(settings)
        #expect(own.solo.gone == "“Four chords in C” is gone: the new settings ask for another key or another tempo")
        #expect(own.solo.exercise?.key.name == name && own.solo.tempo == tempo && own.solo.phase == .ready)
        own.solo.stop()
    }
    /// After mistakes the same comes in free tempo first. It stays in free tempo when a setting is changed that keeps the exercise, unless each exercise comes only once from now on.
    @Test(arguments: [false, true]) func aRoundInFreeTempoStaysOne(_ once: Bool) async throws {
        let own = try Soloing("tones", "I-V-vi-IV", #","keys":[7]"#), solo = own.solo
        solo.toggle()
        await own.until { $0.solo.isFree }
        var settings = own.settings
        (settings.solo.bass, settings.once) = (false, once)
        solo.adopt(settings)
        #expect(solo.gone == nil && solo.exercise?.key.name == "C" && solo.isFree != once)
        solo.stop()
    }
    @Test func oneThatIsStillAskedForStays() throws {
        let own = try Soloing("tones", "I-V-vi-IV", #","keys":[7]"#)
        var settings = own.settings
        (settings.solo.bass, settings.solo.keys) = (false, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)])
        own.solo.adopt(settings)
        #expect(own.solo.report == nil && own.solo.exercise?.key.name == "C" && own.solo.phase == .ready)
        own.solo.stop()
    }
}

/// Improvisation with a hand that plays over it: the line copied and the same once more as one's own, or the notes that fit; each fourth key is wrong unless `isExact`.
@MainActor final class Soloing {
    let settings: Settings, solo: Soloist, player: Player, statistics: Statistics
    var isExact = false
    /// Not one key goes with its chord.
    var isAstray = false
    /// What stood on the sign, each once in its order.
    private(set) var turns: [Turn] = []
    /// Every key that went down.
    private(set) var struck: Set<Int> = []
    private var played = 0, keys: [(at: Double, key: Int, isDown: Bool)] = []

    init(saved: String, keys: Int = 88, in folder: URL? = nil) throws {
        var settings = try Settings(saved: Data(saved.utf8))
        settings.keyCount = keys
        self.settings = settings
        let (reader, player, statistics, _) = session(.solo, settings, in: folder)
        (self.player, self.statistics) = (player, statistics)
        solo = Soloist(player, statistics, reader.course)
        solo.enter()
        solo.start(settings, waiting: true)
    }

    convenience init(_ way: String, _ progression: String, _ more: String = "", keys: Int = 88) throws {
        try self.init(saved: #"{"autoSolo":false,"gap":4,"gapSame":4,"solo":{"progressions":["\#(progression)"],"ways":["\#(way)"],"goal":"own","tempo":180\#(more)}}"#, keys: keys)
    }

    var stage: SoloExercise.Stage? { solo.phase == .playing ? solo.exercise?.stage(at: solo.beat) : nil }

    func says(_ pattern: String) -> Bool { solo.report?.range(of: pattern, options: .regularExpression) != nil }

    func until(_ seconds: Double = 600, _ place: SourceLocation = #_sourceLocation, _ isSo: (Soloing) -> Bool) async {
        let end = Clock.now + seconds
        while !isSo(self), Clock.now < end {
            if player.performed.count > played { plan() }
            // Half beats at this pace lie further apart; each key goes in at its own time.
            await go(min(keys.first?.at ?? .infinity, Clock.now + 0.05) - Clock.now) { isSo(self) }
            if let turn = solo.turn, turn != turns.last { turns.append(turn) }
            if let next = keys.first, next.at <= Clock.now { keys.removeFirst(); struck.insert(next.key); solo.key(next.key, next.isDown, at: next.at, velocity: next.isDown ? 80 : 0) }
        }
        #expect(isSo(self), "not within \(seconds) s", sourceLocation: place)
    }

    private func plan() {
        played = player.performed.count
        guard let exercise = solo.exercise, let from = player.performed.last?.at else { return }
        let swing = settings.solo.swing, tempo = Double(solo.tempo), begin = from - exercise.first * 60 / tempo
        func time(_ beat: Double) -> Double { begin + (exercise.isSwung ? SoloExercise.swung(beat, swing) : beat) * 60 / tempo }
        var notes = exercise.line + exercise.line.map { .init(key: $0.key, on: $0.on + exercise.copied, off: $0.off + exercise.copied, force: $0.force) }
        if notes.isEmpty || exercise.way == .fours {
            notes = stride(from: 0, to: exercise.beats, by: 0.5).filter(exercise.isUsers).enumerated().map { index, beat in
                let open = exercise.moments[exercise.moment(at: beat)].scale, near = 72 + index % 5
                return .init(key: (55...88).filter { open.contains($0 % 12) }.min { (abs($0 - near), $0) < (abs($1 - near), $1) }!, on: beat, off: beat + 0.4, force: 1)
            }
        }
        let room = settings.room, lift = notes.map(\.key).min().map { room.lift($0, notes.map(\.key).max()!) } ?? 0
        for index in notes.indices { notes[index].key = room.near(notes[index].key + lift) }
        // A line that comes again has no bars of one's own after it.
        keys = notes.filter { $0.on < exercise.beats }.enumerated().flatMap { index, note in
            let open = exercise.moments[exercise.moment(at: note.on)].scale, astray = (note.key...).first { !open.contains($0 % 12) }!
            let key = isAstray ? astray : !isExact && index % 4 == 3 ? note.key + 1 : note.key, on = time(note.on)
            return [(on, key, true), (max(on + 0.05, time(note.off) - 0.05), key, false)]
        }.sorted { ($0.0, $0.2 ? 1 : 0) < ($1.0, $1.2 ? 1 : 0) }.map { (at: $0.0, key: $0.1, isDown: $0.2) }
    }
}
