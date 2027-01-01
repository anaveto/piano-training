import Foundation
import Testing

/// "free tempo sections shouldn't have a countoff by default": what is played in free tempo waits for the first key at once, wherever it comes. What is played in time is counted off as before.
@MainActor struct FreeTempoTests {
    init() { begin() }

    /// Begun by the pedal, with one moment in three left out in time, so that free tempo comes again and again: the second, the fifth and so on, wherever they lie in the bar. Without a key at all it would be left alone, not failed.
    /// Progressions have rounds in time only with the metronome.
    /// Where keys are struck, one after the other.
    private func moments(_ passage: Passage) -> [Int] {
        let notes = passage.piece.notes
        return Set(notes.indices.filter { passage.isPlayed($0) && notes[$0].key > 0 && notes[$0].end > notes[$0].start }.map { notes[$0].start }).sorted()
    }
    private func failing(_ subject: Subject, _ saved: String = #"{"harmony":{"isFree":false}}"#) throws -> Sitting {
        if subject == .passages {
            var work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]), source: .hand)
            work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
            Pieces.shared.save(work)
        }
        let own = try Sitting(subject, saved)
        own.hand.change = { [unowned own] number, tick, _, hit in
            moments(own.reader.passages[number]).firstIndex(of: tick).map { $0 % 3 == 1 } == true ? [] : [hit]
        }
        return own
    }

    /// The beats that sound from the end of what came before, or from the pedal, until the first key of a round may come, and the seconds until then.
    private func before(_ number: Int, _ own: Sitting, _ begun: [Int: Double]) throws -> (ticks: Int, seconds: Double) {
        let from = number == 0 ? 1000 : own.reader.passages[number - 1].end, to = own.reader.passages[number].isFree ? try #require(begun[number], "round \(number) is in free tempo") : own.reader.passages[number].start
        return (own.player.clicks.filter { $0.at > from - 0.01 && $0.at < to + 0.01 && $0.at != to }.count, to - from)
    }

    /// In automatic practice: the first round, the rounds after a failure and those after another passage. Neither a tick nor a number, and no time that is waited, but the moment in which a last key may still come up.
    @Test(arguments: [Subject.technique, .rhythm, .passages, .harmony, .keys, .leads, .transposing]) func nothingIsCounted(_ subject: Subject) throws {
        let own = try failing(subject), reader = own.reader, set = own.settings
        var begun: [Int: Double] = [:], shown: Set<Int> = []
        own.hand.go(Clock.now + 900) {
            let now = reader.passages[reader.playing]
            if now.isFree {
                if now.isScheduled, begun[reader.playing] == nil { begun[reader.playing] = Clock.now }
                if reader.count != nil { shown.insert(reader.playing) }
            }
            return reader.phase == .stopped || begun.count >= 6 && !now.isFree && reader.count == nil
        }
        #expect(begun.count >= 6 && shown.isEmpty, "\(begun.count) rounds in free tempo, a number in \(shown.sorted())")
        for number in begun.keys.sorted() {
            let (ticks, seconds) = try before(number, own, begun)
            #expect(ticks == 0 && seconds < 0.7, "round \(number): \(ticks) ticks, \(seconds) s")
        }
        // After it the same comes in time, counted off for as long as it is set.
        let timed = reader.passages.indices.filter { $0 > 0 && $0 <= reader.playing && !reader.passages[$0].isFree && reader.passages[$0 - 1].isFree && reader.passages[$0].isScheduled }
        #expect(!timed.isEmpty)
        for number in timed {
            let next = reader.passages[number], beats = try before(number, own, begun).ticks
            #expect(beats == next.beats.counted(set.gapSame, at: next.pace), "round \(number) in time: \(beats) beats")
        }
        reader.stop()
    }

    /// Held before its first key, and gone on with: the round is there at once, however long the pause was.
    @Test func afterAPause() throws {
        let own = try failing(.technique), reader = own.reader
        own.hand.due = .infinity
        for _ in 0..<2 {
            own.hand.go(Clock.now + 2)
            #expect(reader.passages[0].isFree && reader.passages[0].isScheduled && reader.count == nil && own.player.clicks.isEmpty)
            reader.pause()
            Clock.now += 30
            reader.resume()
        }
        own.hand.go(Clock.now + 0.1)
        #expect(reader.phase == .playing && reader.count == nil && own.player.clicks.isEmpty)
        reader.stop()
    }

    /// Leaving notes out and Transposing are played freely there, also where the app played them first: nothing is looked for. After the last note it stays until the player says that it is over, and then it counts.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Subject.spare, .transposing], [false, true]) func thePlayerEndsIt(_ subject: Subject, _ listens: Bool) throws {
        let own = try Sitting(subject, #"{"autoTransposing":false,"spare":{"isFree":true,"listens":\#(listens)},"transposing":{"isFree":true,"listens":\#(listens),"music":["tunes"]}}"#), reader = own.reader, number = listens ? 1 : 0, hand = own.hand
        hand.ends = false
        let passage = reader.passages[number], notes = passage.piece.notes, moments = Set(notes.indices.filter { passage.isPlayed($0) && notes[$0].key > 0 && notes[$0].end > notes[$0].start }.map { notes[$0].start }).count
        hand.go(Clock.now + 300) { hand.free == (number, moments) }
        #expect(hand.free == (number, moments) && moments > 1, "\(hand.free) of \(moments)")
        hand.go(Clock.now + 3)
        #expect(reader.playing == number && !passage.isDone && reader.asksDone && reader.answered == number)
        hand.ends = true
        try own.until { $0.reader.answered > number }
        #expect(passage.score.count > 1 && passage.score.points == Double(passage.score.count) && passage.extras.isEmpty, "\(passage.id): \(passage.score)")
        reader.stop()
    }

    /// Before its first key the pedal pauses it, as it did while a count-off stood there; after the first key it says that the round is over. The button can say so at any time.
    @Test(arguments: [Subject.rhythm, .technique, .harmony]) func thePedalBeforeTheFirstKey(_ subject: Subject) throws {
        let own = try Sitting(subject, #"{"harmony":{"isFree":false}}"#), reader = own.reader
        own.hand.due = .infinity
        own.hand.go(Clock.now + 5)
        try #require(reader.passages[0].isFree)
        #expect(reader.asksDone && reader.awaitsKey)
        let first = try #require(reader.passages[0].piece.notes.first { $0.key > 0 }).key
        reader.key(first, true, Clock.now)
        own.hand.go(Clock.now + 0.1)
        #expect(reader.asksDone && !reader.awaitsKey)
        reader.done()
        #expect(!reader.awaitsKey)
        reader.stop()
        #expect(!reader.asksDone && !reader.awaitsKey)
    }

    /// The player's own verdict came between: once both were seen the round is there.
    @Test func afterTheOwnVerdict() throws {
        let own = try failing(.technique, #"{"verdictEverywhere":true}"#), reader = own.reader
        own.hand.go(Clock.now + 200) { reader.verdict.isOpen }
        reader.verdict.act(.right)
        #expect(reader.verdict.judged?.isCorrect == false)
        let ticks = own.player.clicks.count
        reader.verdict.act(.middle)
        own.hand.due = .infinity
        own.hand.go(Clock.now + 3)
        #expect(reader.passages[reader.playing].isFree && reader.passages[reader.playing].isScheduled && reader.count == nil && own.player.clicks.count == ticks)
        reader.stop()
    }

    /// Someone who stops in the middle may have been called away: the same comes once more at its tempo. Who stops again was not: that is a mistake, and free tempo comes as after every other one.
    @Test(arguments: [Subject.technique, .rhythm, .passages]) func stoppedTwice(_ subject: Subject) throws {
        let own = try failing(subject), reader = own.reader
        own.hand.change = { [unowned own] number, tick, _, hit in
            let now = own.reader.passages[number], all = moments(now)
            return now.isFree || all.prefix((all.count + 1) / 2).contains(tick) ? [hit] : []
        }
        func first() -> Int? { reader.passages.indices.first { !reader.passages[$0].isFree } }
        try own.until(900) { _ in first().map { reader.playing >= $0 + 2 } == true }
        let begun = try #require(first()), rounds = reader.passages[begun...(begun + 2)]
        #expect(rounds.map(\.isFree) == [false, false, true] && reader.passages[begun].tempo == reader.passages[begun + 1].tempo, "\(rounds.map { $0.isFree ? "free" : "\($0.tempo)" })")
        reader.stop()
    }

    /// Clean rounds in time follow each other as before: the first beat of the count sounds as the last bar ends, and none is silent. In free tempo comes only what is another exercise. Before the real piece with its pattern some beats are silent, two seconds at most: there the last round is judged.
    @Test func inTimeItIsCounted() throws {
        let own = try Sitting(.technique, "{}"), reader = own.reader
        own.hand.go(Clock.now + 300) { reader.playing >= 4 && reader.passages[4].isScheduled && Clock.now > reader.passages[4].start }
        try #require(reader.passages.count > 4, "\(reader.passages.count) exercises came")
        let timed = (1...4).filter { !reader.passages[$0].isFree }, names = reader.passages.prefix(5).map { $0.caption?.components(separatedBy: "\n")[0] ?? "" }
        #expect(timed.contains { timed.contains($0 - 1) } && (1...4).allSatisfy { timed.contains($0) || names[$0] != names[$0 - 1] }, "in time \(timed) of \(names)")
        for number in timed {
            let last = reader.passages[number - 1], next = reader.passages[number], beats = next.beats.counted(own.settings.gapSame, at: next.pace), second = next.pace * Double(next.beat), ticks = try before(number, own, [:]).ticks
            #expect(ticks == beats, "round \(number): \(ticks) of \(beats) beats")
            let silent = (next.start - last.end) / second - Double(beats), most = names[number] == names[number - 1] ? 0 : (2 / second).rounded(.up)
            #expect(abs(silent - silent.rounded()) < 0.02 && (0...most).contains(silent.rounded()), "round \(number): \(silent) silent beats")
        }
        reader.stop()
    }

    /// The page says under a round in time that a count-off follows, until a mistake makes certain that it is free tempo.
    @Test(arguments: [true, false]) func whatIsAnnounced(_ isClean: Bool) throws {
        let own = isClean ? try Sitting(.technique, "{}") : try failing(.technique), reader = own.reader
        own.hand.go(Clock.now + 100) { reader.playing == 1 && reader.passages[1].isScheduled && Clock.now > reader.passages[1].start - 0.1 }
        let last = try #require(reader.rows.last)
        try #require(reader.passages.count == 2, "\(reader.passages.count) exercises came")
        #expect(reader.ending(of: last) == .counted(nil))
        own.hand.go((reader.passages[1].start + reader.passages[1].end) / 2)
        #expect(reader.passages.count == 2 && reader.ending(of: last) == (isClean ? .counted(nil) : nil))
        reader.stop()
    }

    /// The chord of a lead sheet may lie in any octave. A note of the melody that has the same name keeps its own key, whichever hand comes first, and both are right.
    @Test(arguments: [[75, 63], [63, 75]]) func aToneOfTheChordInTheMelody(_ struck: [Int]) {
        // An E flat of the left hand's chord, in any octave, and the E flat above it in the melody.
        var hands = Follower([[0, 1]], names: [Follower.anywhere + 3, 75], sides: [1, 0], starts: [0])
        for (number, key) in struck.enumerated() {
            hands.hear([key, Follower.anywhere + key % 12], at: 1 + 0.01 * Double(number), velocity: 80)
            #expect(hands.isSure && hands.fits)
        }
        #expect(hands.path.mapValues(\.key) == [0: 63, 1: 75])
    }

    /// Nobody switched it on, whatever is set for the count in time; and that stays as it was set.
    @Test func itIsOffAtFirst() throws {
        #expect(!Settings().countsFree)
        let old = try Settings(saved: Data(#"{"countdown":7,"gap":12,"gapSame":6,"countWait":1}"#.utf8))
        #expect(!old.countsFree && (old.countdown, old.gap, old.gapSame, old.countWait) == (7, 12, 6, 1))
        var own = old
        own.countsFree = true
        #expect(try Settings(saved: JSONEncoder().encode(own)).countsFree)
    }

    /// Switched on, a round in free tempo is counted off as one in time: at the start for the one set number, after another round for the other.
    @Test func switchedOn() throws {
        let own = try failing(.technique, #"{"countsFree":true,"countdown":3,"gapSame":5}"#), reader = own.reader
        var begun: [Int: Double] = [:]
        own.hand.go(Clock.now + 300) {
            if reader.passages[reader.playing].isFree, reader.passages[reader.playing].isScheduled, begun[reader.playing] == nil { begun[reader.playing] = Clock.now }
            return begun.count >= 2
        }
        let again = try #require(begun.keys.max()), pace = { (number: Int) in reader.passages[number] }
        #expect(try before(0, own, begun).ticks == pace(0).beats.counted(3, at: pace(0).pace))
        #expect(try again == 2 && before(again, own, begun).ticks == pace(again).beats.counted(5, at: pace(again).pace))
        reader.stop()
    }

    /// Improvisation: with the app's line over it is the player's turn. No beat is counted between, and the sign says "Listen", then "Play". Who begins a little early is in the line already.
    @Test(arguments: ["tones", "fours"]) func improvisation(_ way: String) async throws {
        let own = try Soloing(way, "I-V-vi-IV"), solo = own.solo
        own.isAstray = way == "fours"
        solo.toggle()
        await own.until { $0.solo.phase == .said }
        try #require(own.says("in free tempo, then once more in time$"), "\(solo.report ?? "nothing")")
        await own.until { $0.solo.isFree && $0.solo.turn == .listen }
        let from = own.turns.count - 1, ticks = own.player.clicks.count, exercise = try #require(solo.exercise)
        await own.until { $0.solo.beat >= exercise.opens - 0.5 || $0.solo.asksDone }
        let first = exercise.line.first?.key ?? exercise.moments[exercise.moment(at: exercise.opens)].scale.min()! + 60
        solo.key(first, true, at: Clock.now)
        await own.until { $0.solo.asksDone }
        #expect(own.player.clicks.count == ticks, "\(own.player.clicks.count - ticks) ticks")
        #expect(Array(own.turns[from...]) == [.listen, .play], "\(own.turns[from...])")
        #expect(solo.pressed[first] == .right)
        // It was begun: the pedal ends it, and does not pause.
        #expect(!solo.awaitsKey)
        solo.stop()
    }

    /// Two bars in 4/4 for a round of Fingering or at a wall.
    private func round(_ tempo: Int) throws -> (rounds: RoundPlayer, player: Player, passage: Passage) {
        let player = Player(), piece = try sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1")]).engraved(theEngraver, tolerant: true).piece
        return (RoundPlayer(player, Statistics(scratch.appending(path: UUID().uuidString))), player, Passage(piece, Settings(), tempo: tempo, extract: ("x", "", 1)))
    }

    /// Fingering, and the hard spot at a wall: the first key may come at once.
    @Test func aRoundByItself() async throws {
        let (rounds, player, passage) = try round(60)
        try await rounds.wait(passage.practice(isFree: true, keepsSecret: true), Settings(), look: 2)
        #expect(rounds.isFree && rounds.beat == nil && player.clicks.isEmpty && Clock.now == 1000)
    }

    /// Switched on, three beats at 60 tick there, a second apart, and a key counts when they are over.
    @Test func aRoundByItselfSwitchedOn() async throws {
        let (rounds, player, passage) = try round(60), set = try Settings(saved: Data(#"{"countsFree":true,"countdown":3}"#.utf8))
        let task = Task { try await rounds.wait(passage.practice(isFree: true, keepsSecret: true), set, look: 0) }
        await go(60) { player.clicks.count == 3 }
        let first = try #require(player.clicks.first).at
        #expect(!rounds.isFree && rounds.beat != nil)
        await go(60) { rounds.isFree }
        #expect(player.clicks.map { ($0.at - first).rounded() } == [0, 1, 2] && abs(Clock.now - first - 3) < 0.01 && rounds.beat == nil)
        try await task.value
    }

    /// "four beats at 60 bpm", so "at 60bpm, four beats. at 30bpm, two beats. at 120bpm, eight beats", else over it "by as little as possible".
    @Test(arguments: [(30, 2), (60, 4), (100, 7), (120, 8), (200, 14)]) func aRoundInTime(_ tempo: Int, _ beats: Int) async throws {
        let (rounds, player, passage) = try round(tempo)
        var set = Settings()
        (set.countdown, set.metronome) = (4, false)
        let task = Task { try await rounds.play(passage, set, look: 0) }
        await go(60) { (rounds.beat ?? -1) >= 0 }
        #expect(player.clicks.count == beats)
        task.cancel()
        _ = await task.result
    }

    /// With a partner the same time is counted, and the strong beat is where a bar begins.
    @Test(arguments: [(30, [false, false]), (60, [true, false, false, false]), (90, [false, false, true, false, false, false]), (120, [true, false, false, false, true, false, false, false])])
    func withAPartner(_ tempo: Int, _ beats: [Bool]) throws {
        let text = #"{"id": "x", "title": "Together", "composer": "", "kind": "song", "tempo": \#(tempo), "bars": 2, "changes": [], "cuts": [["strict", 0, 2, 20, 1]], "own": [0], "other": [1], "at": 0, "size": 0}"#
        let piece = try JSONDecoder().decode(DuetPiece.self, from: Data(text.utf8)), own = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C4:1 | E4:1")]), other = sheet([(0, "E5:1 | C5:1")])
        #expect(try #require(OthersExercise(.strict, 1, piece, piece.cuts[0], (own, other, []), curves: [], turn: 0, tempo: 1)).countOff(4) == beats)
    }
}
