import Foundation
import Testing

/// Playing by ear in free tempo, as it is at first: the app plays, the player finds the keys, the next one comes. And no count-off stands before what the app plays.
@MainActor struct SeekTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    /// Every melody of one level, one after the other, by hand.
    private func reader(_ level: Int, _ more: String = "", besides: String = "") throws -> (reader: SightReader, hand: Hand) {
        let settings = try Settings(saved: Data(#"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:\#(level)"]\#(more)}\#(besides)}"#.utf8)), reader = SightReader(player, statistics, Course(.byEar, settings, folder))
        reader.enter(); reader.start(settings, waiting: false)
        return (reader, Hand(reader, statistics))
    }

    /// The keys of a line, in their order.
    private func keys(_ passage: Passage) -> [Int] { passage.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.sorted { $0.start < $1.start }.map(\.key) }
    /// It is asked for the first time.
    private func isFirst(_ passage: Passage) -> Bool { passage.caption?.contains("once more") != true }

    /// Goes on until something is so, and tells whose turn it was.
    private func turns(_ reader: SightReader, _ hand: Hand, _ seconds: Double = 200, until isDone: () -> Bool) -> [Turn] {
        var turns: [Turn] = []
        hand.go(Clock.now + seconds) {
            if let turn = reader.turn, turns.last != turn { turns.append(turn) }
            return isDone()
        }
        #expect(isDone(), "not within \(seconds) s")
        return turns
    }

    /// Nobody set it: it is on at first, and for who had the version before. Switched off it stays off.
    @Test func itIsOnAtFirst() throws {
        #expect(Settings().byEar.isFree && Settings().heard.isFree)
        let old = try Settings(saved: Data(#"{"autoByEar":true,"earMetronome":false,"byEar":{"tempo":70,"first":"Never"},"heard":{"exact":true}}"#.utf8))
        #expect(old.byEar.isFree && old.heard.isFree && old.byEar.tempo == 70 && old.heard.exact)
        var own = old
        (own.byEar.isFree, own.heard.isFree) = (false, false)
        let kept = try Settings(saved: JSONEncoder().encode(own))
        #expect(!kept.byEar.isFree && !kept.heard.isFree)
    }

    /// From three notes to a whole phrase of many bars: heard at once, found, and the next one sounds, without a beat that is counted, a second round, a pedal or a button.
    @Test(arguments: [1, 3, 6, 9, 12]) func aMelodyIsFound(_ level: Int) throws {
        let (reader, hand) = try reader(level), begun = Clock.now
        hand.go(Clock.now + 5) { player.performed.count == 1 }
        #expect(try #require(player.performed.first?.at) - begun < 1.5)
        let turns = turns(reader, hand) { reader.answered >= 8 }
        #expect(turns == [.listen, .play, .listen, .play, .listen, .play, .listen, .play] || turns == [.listen, .play, .listen, .play, .listen, .play, .listen, .play, .listen], "\(turns)")
        #expect(player.clicks.isEmpty && !reader.asksDone)
        #expect((reader.score.right, reader.score.answers) == (4, 4))
        #expect(reader.report?.contains("100% right") == true, "\(reader.report ?? "nothing")")
        let asked = [1, 3, 5, 7].map { keys(reader.passages[$0]) }
        #expect(level < 3 || Set(asked).count > 1, "\(asked)")
    }

    /// The time between the last key of one and the first of the next one is what the example lasts, and a second.
    @Test func theNextOneSoundsAtOnce() throws {
        let (reader, hand) = try reader(1)
        hand.go(Clock.now + 60) { reader.passages[1].isDone }
        let found = Clock.now
        hand.go(Clock.now + 10) { player.performed.count == 2 }
        let next = try #require(player.performed.last), lasts = next.notes.map(\.off).max()!
        #expect(next.at! - found < 1.3, "\(next.at! - found) s")
        hand.go(Clock.now + 20) { reader.passages.indices.contains(3) && reader.passages[3].isScheduled && reader.turn == .play }
        #expect(Clock.now - next.at! < lasts + 0.3, "\(Clock.now - next.at!) s of \(lasts)")
    }

    /// Each key says at once whether it was right. So the player's own verdict comes first only with free tempo off.
    @Test(arguments: [true, false]) func theOwnVerdict(_ isFree: Bool) throws {
        let (reader, hand) = try reader(1, #","tempo":120,"isFree":\#(isFree)"#, besides: #","verdictEverywhere":true"#)
        hand.go(Clock.now + 200) { reader.verdict.isOpen || reader.answered >= 4 }
        #expect(reader.verdict.isOpen != isFree && (reader.answered >= 4) == isFree, "\(reader.answered) answered")
        #expect(reader.passages[reader.playing].isWithheld != isFree)
        reader.stop()
    }

    /// "Once more" in a break: the melody sounds again and is looked for again, and counts for nothing; then comes what was next.
    @Test(arguments: [true, false]) func onceMore(_ isFree: Bool) throws {
        let (reader, hand) = try reader(3, #","tempo":120,"isFree":\#(isFree)"#)
        hand.go(Clock.now + 100) { reader.answered >= 2 && reader.playing >= 2 }
        reader.pause()
        let first = reader.passages[1], next = reader.passages[2...].last { $0.tapping?.isHeard != true }.map(keys), score = reader.score, heard = player.performed.count
        #expect(reader.canRepeat(first) && !reader.canRepeat(reader.passages[0]), "\(reader.phase)")
        reader.onceMore(first)
        let place = reader.playing
        #expect(reader.passages[place].tapping?.isHeard == true && keys(reader.passages[place + 1]) == keys(first) && reader.passages[place + 1].isRepeated)
        reader.resume()
        hand.go(Clock.now + 100) { reader.answered >= place + 2 }
        #expect(player.performed.count > heard, "it does not sound again")
        #expect((reader.score.right, reader.score.answers) == (score.right, score.answers), "it counts: \(reader.answered) answered, \(place) was next, \(reader.passages.map { "\($0.id) \($0.isRepeated) \($0.tapping?.isHeard == true) \($0.heard.count)" })")
        hand.go(Clock.now + 100) { reader.answered >= place + 4 }
        #expect(next == nil || reader.passages[(place + 2)...].contains { keys($0) == next }, "what was next is gone")
        #expect(reader.score.answers > score.answers)
        reader.stop()
    }

    /// A message comes before a melody is heard, not between it and the player's turn.
    @Test(arguments: [true, false]) func aMessageComesBeforeIt(_ isFree: Bool) throws {
        let (reader, hand) = try reader(1, #","tempo":120,"isFree":\#(isFree)"#), notices = Notices.shared
        defer { notices.dismiss() }
        hand.go(Clock.now + 60) { reader.playing == 0 && reader.turn == .listen }
        notices.add(.init(id: "test", text: "A message"))
        hand.go(Clock.now + 200) { notices.open != nil }
        #expect(notices.open?.id == "test" && reader.playing > 0 && reader.passages[reader.playing].tapping?.isHeard == true, "at \(reader.playing)")
        reader.stop()
    }

    /// A wrong key takes nothing away: it is red, the search goes on, and the next melody comes all the same. What counts is the share that the first key found.
    @Test func wrongKeys() throws {
        let (reader, hand) = try reader(3)
        // Four keys before the second note, and none before the others: one note was not found at once.
        hand.tries = { number, moment in number == 1 && moment == 1 ? [0, 1, 0, 1].map { hand.stranger(number) + 12 * $0 } : [] }
        hand.go(Clock.now + 100) { reader.passages.count > 1 && reader.passages[1].isDone }
        let own = reader.passages[1], count = own.score.count
        #expect(own.presses.filter { own.mark($0) == .wrong }.count == 4 && own.presses.filter { own.mark($0) == .right }.count == count, "\(own.account)")
        #expect(own.score.points == Double(count - 1))
        hand.go(Clock.now + 100) { reader.answered >= 4 }
        #expect(isFirst(reader.passages[3]) && keys(reader.passages[3]) != keys(own) && player.performed.count >= 2)
        #expect(reader.score.answers == 2)
    }

    /// Only what was found with the first key, from the lower end of the target range on, counts as right.
    @Test(arguments: [(1, true), (100, false)]) func whatCounts(_ wrong: Int, _ isRight: Bool) throws {
        let (reader, hand) = try reader(12)
        hand.tries = { number, moment in moment < wrong ? [hand.stranger(number)] : [] }
        hand.go(Clock.now + 200) { reader.answered >= 2 }
        let own = reader.passages[1], share = own.score.points / Double(own.score.count)
        #expect((share >= reader.course.hard) == isRight, "\(own.score)")
        #expect((reader.score.right, reader.score.answers) == (isRight ? 1 : 0, 1))
        #expect(reader.report?.contains("% found with the first key") == true, "\(reader.report ?? "nothing")")
    }

    /// Any octave will do, as long as one stays in it. The first key alone does not settle it: whoever struck that one an octave off and goes on with the keys that sounded is right.
    @Test(arguments: [-12, 12]) func theOctave(_ off: Int) throws {
        let (reader, _) = try reader(6)
        let first = reader.passages[0], own = reader.passages[1], keys = keys(own)
        while Clock.now < first.lastSound + 0.05 { Clock.now += 0.02; reader.advance(to: Clock.now) }
        func play(_ keys: [Int]) { for key in keys { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1); Clock.now += 0.4; reader.advance(to: Clock.now) } }
        play([keys[0] + off] + keys.dropFirst())
        #expect(own.isDone && own.score.points == Double(keys.count), "\(own.account)")
        while player.performed.count < 2 || !reader.passages.indices.contains(3) { Clock.now += 0.02; reader.advance(to: Clock.now) }
        let next = reader.passages[3], others = self.keys(next)
        while Clock.now < reader.passages[2].lastSound + 0.05 { Clock.now += 0.02; reader.advance(to: Clock.now) }
        play(others.dropLast().map { $0 + off } + [others.last!])
        #expect(next.presses.map { next.mark($0) == .right } == others.indices.map { $0 < others.count - 1 } && !next.isDone, "\(next.account)")
    }

    /// A note that comes twice: after a wrong key before it the next one may mend it, or be the second one. Both are followed.
    @Test func aNoteTwice() {
        func after(_ keys: [Int]) -> Seeking { keys.enumerated().reduce(into: Seeking([[60], [62], [62], [64]], octaves: .one)) { $0.hear($1.element, at: Double($1.offset)) } }
        let on = after([60, 66, 62, 64]), mended = after([60, 66, 62, 62, 64]), stopped = after([60, 66, 62])
        #expect(on.isThrough && on.sorts == [.right, .wrong, .right, .right] && on.share == 0.75, "\(on)")
        #expect(mended.isFound && mended.sorts == [.right, .wrong, .right, .right, .right] && mended.share == 0.75, "\(mended)")
        #expect(!stopped.isThrough && !stopped.isFound, "\(stopped)")
    }

    /// Four wrong keys for the second note and then all of it right, in a line whose second and third notes come again at its end: one note was not found at once, not four.
    @Test func aLineWithTheSameNotesTwice() {
        let steps: [Set<Int>] = [[60], [62], [64], [65], [67], [62], [64]]
        func after(_ keys: [Int]) -> Seeking { keys.enumerated().reduce(into: Seeking(steps, octaves: .one)) { $0.hear($1.element, at: Double($1.offset)) } }
        let found = after([60, 61, 73, 61, 73, 62, 64, 65, 67, 62, 64])
        #expect(found.isFound && found.sorts.filter { $0 == .wrong }.count == 4 && abs(found.share - 6 / 7.0) < 0.001, "\(found.share) \(found)")
        // Played on to the end past two wrong keys, both count, also once it was heard again and found.
        var on = after([60, 61, 64, 66, 67, 62, 64])
        #expect(on.isThrough && abs(on.share - 5 / 7.0) < 0.001, "\(on.share) \(on)")
        on.rest()
        for (index, key) in [60, 62, 64, 65, 67, 62, 64].enumerated() { on.hear(key, at: 20 + Double(index)) }
        #expect(on.isFound && abs(on.share - 5 / 7.0) < 0.001, "\(on.share) \(on)")
    }

    /// "Once more" just before the next melody: that one sounds after the repeat, however long the search took, and is not looked for unheard.
    @Test func whatWasAboutToSoundIsHeardAfterwards() throws {
        let (reader, hand) = try reader(3)
        hand.go(Clock.now + 100) { reader.playing == 2 && reader.passages[2].isScheduled }
        #expect(Clock.now < reader.passages[2].start)
        reader.pause()
        let answer = reader.passages[3]
        reader.onceMore(reader.passages[1])
        hand.ease = 3
        let repeated = reader.passages[3], sounded = player.performed.count
        reader.resume()
        #expect(turns(reader, hand) { answer.isDone } == [.listen, .play, .listen, .play])
        // The app is silent while the player looks for the first melody: the next one sounds when that is found.
        #expect(player.performed.count == sounded + 2)
        #expect(try #require(player.performed.last?.at) >= repeated.end)
        reader.stop()
    }

    /// A chord with the root in both hands, by its symbol: it is there with its last key, in whichever order they come and however long the other hand takes. By ear one of the two is enough.
    @Test(arguments: [[48, 60, 64, 67], [67, 64, 60, 48], [60, 64, 67, 36]]) func theRootInBothHands(_ keys: [Int]) {
        func after(_ count: Int, _ octaves: Seeking.Octaves) -> Seeking { keys.prefix(count).enumerated().reduce(into: Seeking([[48, 60, 64, 67], [50]], octaves: octaves)) { $0.hear($1.element, at: Double($1.offset)) } }
        #expect(after(3, .each).next == 0 && after(4, .each).next == 1 && after(4, .each).sorts == [.right, .right, .right, .right])
        #expect(after(4, .any).next == 1)
    }

    /// Two chords with a tone in common, so fast that a key of the first one could still be coming: each has its own keys.
    @Test func twoChordsInAHurry() {
        let keys = [48, 64, 67, 72, 43, 62, 67, 71], all = keys.enumerated().reduce(into: Seeking([[48, 64, 67, 72], [43, 62, 67, 71]], octaves: .each)) { $0.hear($1.element, at: 0.04 * Double($1.offset)) }
        #expect(all.isFound && all.share == 1 && all.stood == [0, 0, 0, 0, 1, 1, 1, 1] && all.sorts.allSatisfy { $0 == .right }, "\(all.stood) \(all.sorts)")
    }

    /// Played on to the end with a wrong key on the way: after two seconds of silence it is heard once more by itself, and then found.
    @Test func playedOnToTheEnd() throws {
        let (reader, hand) = try reader(3)
        hand.due = .infinity
        hand.go(Clock.now + 60) { reader.turn == .play }
        let own = reader.passages[1], keys = keys(reader.passages[1])
        func play(_ keys: [Int]) { for key in keys { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1); Clock.now += 0.4; reader.advance(to: Clock.now) } }
        play([keys[0], hand.stranger(1)] + keys.dropFirst(2))
        #expect(!own.isDone && own.isPlayedThrough && player.performed.count == 1)
        var waited = 0.0
        while player.performed.count == 1, waited < 5 { Clock.now += 0.1; waited += 0.1; reader.advance(to: Clock.now) }
        #expect(waited > 1 && waited < 2.5, "\(waited) s")
        #expect(reader.turn == .listen && reader.asksAgain)
        // While it sounds no key counts; once its last note is there it is the player's turn.
        let strays = reader.strays
        play([keys[1]])
        #expect(reader.strays == strays + 1 && !own.isDone)
        while reader.turn == .listen { Clock.now += 0.05; reader.advance(to: Clock.now) }
        play(Array(keys.dropFirst(try #require(own.seeking).next)))
        #expect(own.isDone && own.score.points == Double(own.score.count - 1), "\(own.score)")
    }

    /// The pedal or the button plays it once more, as often as wanted; what was found stays. Right after the end it is the next one that sounds again, and nothing stands still.
    @Test func heardOnceMore() throws {
        let (reader, hand) = try reader(6)
        hand.go(Clock.now + 60) { reader.passages[1].seeking?.next == 2 }
        for count in 2...4 {
            #expect(reader.asksAgain && !reader.asksDone)
            reader.replay()
            #expect(player.performed.count == count && player.performed[count - 1].notes.map(\.key) == player.performed[0].notes.map(\.key))
            #expect(reader.passages[1].seeking?.next == 2 && reader.playing == 1)
            hand.go(Clock.now + 0.5)
            #expect(reader.turn == .listen)
        }
        hand.go(Clock.now + 100) { reader.passages[1].isDone }
        #expect(reader.passages[1].score.points == Double(reader.passages[1].score.count))
        #expect(player.performed.count == 4)
        while !reader.asksAgain { hand.go(Clock.now + 0.05) }
        reader.replay()
        #expect(reader.phase == .playing)
        hand.go(Clock.now + 100) { reader.answered >= 4 }
        #expect((reader.score.right, reader.score.answers) == (2, 2))
    }

    /// Who knows it begins with its last note, or right after it.
    @Test func begunWithTheLastNote() throws {
        let (reader, _) = try reader(1)
        let first = reader.passages[0], keys = keys(reader.passages[0])
        while Clock.now < first.lastSound + 0.05 { Clock.now += 0.02; reader.advance(to: Clock.now) }
        for key in keys { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1); Clock.now += 0.25; reader.advance(to: Clock.now) }
        #expect(reader.passages[1].isDone && reader.passages[1].score.points == Double(keys.count), "\(reader.passages[1].account)")
    }

    /// The player begins again an octave higher, with the first key once too often: it is heard as a new start, and goes on to the end.
    @Test(arguments: [([[60], [60], [62], [64], [65]], [60, 60, 62, 72, 72, 72, 74, 76, 77]), ([[60], [60, 64], [62], [65]], [60, 60, 64, 72, 72, 72, 76, 74, 77])] as [([Set<Int>], [Int])])
    func begunAgainWithAKeyTooMany(_ steps: [Set<Int>], _ keys: [Int]) {
        let own = keys.enumerated().reduce(into: Seeking(steps, octaves: .one)) { $0.hear($1.element, at: Double($1.offset)) }
        #expect(own.isFound, "it looks for step \(own.next)")
    }

    /// With the beat: what was played, and whether it counts as right. One wrong key is too many, and so is everything late; one note that is late is not.
    enum Slip: CaseIterable { case none, wrongKey, oneLate, allLate, lastMissing }
    @Test(arguments: zip(Slip.allCases, [1, 0, 1, 0, 0])) func inTimeItIsRight(_ slip: Slip, _ right: Int) throws {
        let (reader, hand) = try reader(6, #","tempo":60,"isFree":false"#), own = reader.passages[1], ticks = Set(own.piece.notes.filter { $0.key > 0 }.map(\.start)).sorted()
        hand.change = { number, tick, _, hit in
            guard number == 1 else { return [hit] }
            let late = Hit(key: hit.key, on: hit.on + 0.15, off: hit.off + 0.15)
            return switch slip {
            case .none: [hit]
            case .wrongKey: tick == ticks[0] ? [hit, Hit(key: hand.stranger(1), on: (hit.on + hit.off) / 2, off: hit.off)] : [hit]
            case .oneLate: tick == ticks[1] ? [late] : [hit]
            case .allLate: [late]
            case .lastMissing: tick == ticks.last ? [] : [hit]
            }
        }
        hand.go(Clock.now + 100) { reader.answered >= 2 }
        #expect((reader.score.right, reader.score.answers) == (right, 1), "\(own.account)")
    }
    /// A line that is counted as over while its last note could still come, as late as the settings let it: it was not played, and the line is not right.
    @Test func itsLastNoteIsStillOpen() throws {
        let (reader, hand) = try reader(12, #","tempo":200,"isFree":false"#, besides: #","reach":2000,"timing":1000"#), last = reader.passages[1].piece.notes.filter { $0.key > 0 }.map(\.start).max()
        hand.change = { number, tick, _, hit in number == 1 && tick == last ? [] : [hit] }
        hand.go(Clock.now + 200) { reader.answered == 2 }
        try #require(reader.passages[1].next == last, "it is over: \(reader.passages[1].account)")
        #expect((reader.score.right, reader.score.answers) == (0, 1), "\(reader.passages[1].account)")
        reader.stop()
    }

    /// A key that is still down in a rest after it is red there, and the melody was right all the same.
    @Test func heldIntoARest() throws {
        for level in 4...15 {
            let (reader, hand) = try reader(level, #","tempo":60,"isFree":false"#), own = reader.passages[1], notes = own.piece.notes.indices.filter(own.isPlayed).map { own.piece.notes[$0] }.filter { $0.end > $0.start }
            func isSung(_ isSo: (Piece.Note) -> Bool) -> Bool { notes.contains { $0.key > 0 && isSo($0) } }
            func isBetween(_ rest: Piece.Note) -> Bool { rest.key <= 0 && rest.end - rest.start >= 240 && isSung { $0.end == rest.start } && isSung { $0.start >= rest.end } }
            guard let rest = notes.first(where: isBetween) else { reader.stop(); continue }
            hand.change = { number, _, _, hit in
                let begins = own.start + own.sounds(rest.start) * own.tick, ends = own.start + own.sounds(rest.end) * own.tick
                return [number == 1 && abs(hit.off - begins) < 0.1 ? Hit(key: hit.key, on: hit.on, off: (begins + ends) / 2) : hit]
            }
            hand.go(Clock.now + 200) { reader.answered >= 2 }
            #expect(own.reasons.contains { $0.slips == [.rest] }, "level \(level): \(own.account)")
            #expect((reader.score.right, reader.score.answers) == (1, 1), "level \(level): \(own.account)")
            return reader.stop()
        }
        Issue.record("no melody has a rest")
    }

    /// A pause while it sounds, with the beat: it is heard whole again before the player's turn.
    @Test func aPauseWithTheBeat() throws {
        let (reader, hand) = try reader(6, #","tempo":60,"isFree":false"#)
        hand.go(Clock.now + 60) { Clock.now > reader.passages[0].start + 0.7 }
        reader.pause()
        Clock.now += 60
        reader.resume()
        let turns = turns(reader, hand) { reader.answered >= 2 }
        #expect(turns.first == .listen && player.performed.count >= 2 && player.performed[1].notes.count == player.performed[0].notes.count, "\(turns)")
        #expect((reader.score.right, reader.score.answers) == (1, 1))
    }

    /// A pause while it is looked for, and while it sounds: it is heard whole again, at once, and what was found stays.
    @Test(arguments: [true, false]) func aPause(_ isListening: Bool) throws {
        let (reader, hand) = try reader(6)
        hand.go(Clock.now + 60) { isListening ? Clock.now > reader.passages[0].start + 0.7 : reader.passages[1].seeking?.next == 2 }
        reader.pause()
        #expect(reader.phase == .paused && !reader.asksAgain)
        Clock.now += 60
        reader.resume()
        let resumed = Clock.now
        hand.go(Clock.now + 5) { player.performed.count == 2 }
        let again = try #require(player.performed.last)
        #expect(player.performed.count == 2 && again.at! - resumed < 1.5 && again.notes.count == player.performed[0].notes.count, "\(again.at! - resumed) s")
        hand.go(Clock.now + 0.3)
        #expect(reader.turn == .listen && player.clicks.isEmpty)
        hand.due = .infinity
        hand.go(Clock.now + 60) { reader.turn == .play }
        #expect(reader.passages[1].seeking?.next == (isListening ? 0 : 2))
        hand.due = 0
        hand.go(Clock.now + 100) { reader.answered >= 2 }
        #expect((reader.score.right, reader.score.answers) == (1, 1))
    }

    /// Skip leaves it, while it sounds and while it is looked for, and the next one sounds.
    @Test(arguments: [true, false]) func skipped(_ isListening: Bool) throws {
        let (reader, hand) = try reader(6)
        hand.go(Clock.now + 60) { isListening ? Clock.now > reader.passages[0].start + 0.7 : reader.passages[1].seeking?.next == 2 }
        let left = Clock.now
        reader.skip()
        hand.skipped()
        hand.go(Clock.now + 20) { reader.turn == .listen && player.performed.count == 2 }
        #expect(player.performed.count == 2 && player.performed[1].at! - left < 3, "\(player.performed.count)")
        hand.go(Clock.now + 100) { reader.passages.last?.isDone == true && reader.passages.count > 3 }
        #expect(reader.phase == .playing)
    }

    /// A check-up asks in the same way, and nothing is heard again by itself after a wrong key.
    @Test func inACheckUp() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var settings = Settings()
        (settings.byEar.kinds, settings.byEar.limited) = ([.melody], true)
        let course = Course(.byEar, settings, folder), reader = SightReader(player, statistics, course)
        reader.enter(); reader.start(settings, waiting: false)
        let hand = Hand(reader, statistics)
        try #require(course.isPlacing)
        // Up to some level all is right, beyond it nearly nothing.
        hand.tries = { number, _ in (reader.passages[number].item.flatMap { Int($0.dropFirst(7)) } ?? 1) > 4 ? [hand.stranger(number)] : [] }
        let turns = turns(reader, hand, 900) { !course.isPlacing || reader.phase == .stopped }
        #expect(!turns.contains { if case .soon = $0 { true } else { false } } && player.clicks.isEmpty)
        #expect(!course.awaitsPlacement)
        #expect(reader.passages.allSatisfy(isFirst))
    }

    /// Rows, scales, bass lines, two voices and progressions: each is heard, found, and what it was is said.
    @Test(arguments: [("mode", "mode:dorian", ""), ("bass", "bass:ii7-V7-Imaj7*2", ".*m7 – .*7 – .*maj7"), ("voices", "voices:5", ".*[+].*"), ("progression", "progression:I-V-vi-IV", "Four chords: .* – .* – .*m – .*")], [false, true])
    func theOthers(_ what: (String, String, String), _ stumbles: Bool) async throws {
        let item = Quiz.kind(what.1) != nil && Quiz.items.contains(what.1) ? what.1 : try #require(Quiz.items.first { Quiz.kind($0)?.rawValue == what.0 })
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["\#(what.0)"],"chosen":["\#(item)"],"tempo":120}}"#.utf8)), own = EarTrainer(player, statistics, Course(.notes, settings, folder))
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        try #require(own.part == .rows)
        let hand = Hand(own.rows, statistics)
        if stumbles { hand.tries = { number, _ in [hand.stranger(number)] } }
        let turns = turns(own.rows, hand) { own.part != .rows || own.rows.phase == .stopped }
        #expect(turns == [.listen, .play], "\(turns)")
        #expect(player.clicks.isEmpty && player.performed.count == 1)
        #expect((own.score.right, own.score.answers) == (stumbles ? 0 : 1, 1))
        let report = try #require(own.rows.report)
        let says = try Regex((what.2.isEmpty ? ".*" : what.2) + (stumbles ? " · 0% found with the first key.*" : " · 100% right.*"))
        #expect(report.wholeMatch(of: says) != nil, "\(report)")
        own.stop()
    }

    /// The last key came while the page was being drawn, after the time that is looked at: all is answered, and the page plays on for a second. "Pause" and "Back" find nothing left to judge then.
    @Test(arguments: [true, false]) func leftAfterTheLastAnswer(_ isPaused: Bool) async throws {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["progression"],"chosen":["progression:I-V-vi-IV"]}}"#.utf8)), own = EarTrainer(player, statistics, Course(.notes, settings, folder))
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        let rows = own.rows
        Hand(rows, statistics).go(Clock.now + 60) { rows.passages.last?.seeking?.next == 3 }
        Clock.now += 0.4
        rows.advance(to: Clock.now)
        let passage = rows.passages[1], notes = passage.piece.notes, mine = notes.indices.filter { passage.isPlayed($0) && notes[$0].key > 0 }, last = mine.map { notes[$0].start }.max()
        for number in mine where notes[number].start == last { rows.key(notes[number].key + passage.shift, true, Clock.now + 0.01) }
        rows.advance(to: Clock.now)
        try #require(rows.phase == .playing && rows.answered == rows.passages.count)
        if isPaused { rows.pause() } else { own.stop() }
        #expect(rows.phase != .playing)
        #expect((own.score.right, own.score.answers) == (1, 1))
        own.stop()
    }

    /// The first exercises of Notes and chords by ear by themselves: the pedal plays a row again there too.
    @Test func aRowOnceMore() async throws {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["bass"],"chosen":["bass:ii7-V7-Imaj7*2"],"tempo":120}}"#.utf8)), own = EarTrainer(player, statistics, Course(.notes, settings, folder))
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        #expect(own.asksAgain && !own.asksDone)
        let hand = Hand(own.rows, statistics)
        hand.go(Clock.now + 60) { own.rows.turn == .play }
        own.replay()
        #expect(player.performed.count == 2)
        hand.go(Clock.now + 60) { own.part != .rows || own.rows.phase == .stopped }
        #expect((own.score.right, own.score.answers) == (1, 1))
        #expect(!own.asksAgain)
        own.stop()
    }

    /// Where the player answers in time nothing is counted before the app's part, and the set beats before the player's: melodies with free tempo off, and rhythms to echo. In each round.
    @Test(arguments: ["melody", "rhythm"]) func theCountIsForThePlayer(_ what: String) throws {
        var settings = Settings()
        (settings.autoByEar, settings.byEar.kinds, settings.byEar.chosen, settings.byEar.isFree) = (false, [.melody], ["melody:6"], false)
        (settings.autoRhythm, settings.rhythm.kind, settings.rhythm.practice) = (false, .echo, .off)
        let reader = SightReader(player, statistics, Course(what == "melody" ? .byEar : .rhythm, settings, folder))
        reader.enter(); reader.start(settings, waiting: false)
        let hand = Hand(reader, statistics)
        reader.course.phraseWasRight()
        // Every round goes wrong, so that it comes again.
        hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on + 0.4, off: hit.off + 0.4)] }
        hand.go(Clock.now + 200) { reader.answered >= 6 }
        let heard = reader.passages.indices.filter { $0 < 6 && reader.passages[$0].tapping?.isHeard == true }
        try #require(heard.count >= 2)
        for number in heard {
            let own = reader.passages[number], from = number == 0 ? 0 : reader.passages[number - 1].end
            #expect(player.clicks.allSatisfy { $0.at <= from + 0.01 || $0.at >= own.end - 0.01 }, "round \(number): counted before what is heard, or under it")
            #expect(number == 0 || own.start - from < 3, "round \(number): \(own.start - from) s of silence")
            let next = reader.passages[number + 1]
            if !next.isFree { #expect(player.clicks.filter { $0.at >= own.end - 0.01 && $0.at < next.start - 0.01 }.count >= 2, "round \(number + 1)") }
        }
    }
}
