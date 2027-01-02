import Foundation
import Testing

/// Sight reading: what was chosen comes, is counted off, and is judged by what the keyboard plays.
@MainActor struct ReadingTests {
    init() { begin() }

    /// As at the first start. The first line has one wrong key, of the second nothing is played, the third comes late, the others are right.
    @Test func sessionOfTheBook() throws {
        let settings = book(), (reader, player, statistics, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let lines = reader.passages, keys = lines.map(\.piece.key)
        #expect(lines.count == 4 && lines.allSatisfy { $0.grade == 2 && $0.tempo == 60 })
        try #require(lines.count == 4)
        #expect(keys[0] == keys[1] && keys[1] != keys[2] && keys[2] == keys[3])
        var counts: [Int: [Int]] = [:]
        slip(hand)
        hand.go(Clock.now + 300) {
            if let count = reader.count, counts[reader.playing]?.last != count { counts[reader.playing, default: []].append(count) }
            return colours(lines[3]).right >= 8
        }
        #expect(reader.playing == 3)
        let far = keys[1].sharps == keys[2].sharps ? 4 : 8
        #expect((1...3).map { beats(before: lines[$0], after: lines[$0 - 1]) } == [4, far, 4])
        #expect((0...2).map { number in reader.rows.last { $0.passage === lines[number] }.flatMap(reader.ending) } == [.counted(4), .counted(far), .counted(4)])
        #expect(counts[0] == [4, 3, 2, 1])
        for (number, most) in [(1, 4), (2, far), (3, 4)] {
            let own = counts[number] ?? []
            #expect(own.last == 1 && own == own.sorted(by: >) && own.count >= most - 1 && own.count <= most, "line \(number + 1): \(own)")
            let first = lines[number].start, clicks = player.clicks.filter { $0.at > lines[number - 1].end - 0.01 && $0.at < first - 0.01 }
            #expect(clicks.count == most, "line \(number + 1): \(clicks.count) clicks before it")
        }

        reader.pause()
        #expect(reader.phase == .paused)
        let report = try #require(reader.report)
        #expect(report.wholeMatch(of: /[0-9]+ ?% right · [0-9]+ notes late.*/) != nil, "\(report)")
        let left = colours(lines[3]), share = try #require(reader.accuracy)
        hand.go(Clock.now + 3)
        #expect(colours(lines[3]) == left && reader.accuracy == share)
        let first = colours(lines[0]), second = colours(lines[1]), third = colours(lines[2])
        #expect(first.right > 10 && [first.off, first.wrong, first.extra] == [0, 0, 1], "\(first)")
        #expect(second.wrong > 10 && [second.right, second.off, second.extra] == [0, 0, 0], "\(second)")
        #expect(third.off > 10 && [third.wrong, third.extra] == [0, 0], "\(third)")

        reader.resume()
        hand.again()
        #expect(reader.phase == .playing)
        hand.go(Clock.now + 30) { reader.count == 1 }
        #expect(reader.count == 1)
        hand.go(Clock.now + 6)
        let more = colours(lines[3])
        #expect(more.right > left.right && [more.off, more.wrong, more.extra] == [0, 0, 0], "\(more) after \(left)")
        #expect(try #require(reader.accuracy) > share)

        reader.stop()
        let errors = Subject.keys.ranked(statistics.session(.keys))
        // The line that was left alone counts nowhere: of its key there is the one wrong key of the line before.
        // A late note is half a mistake, so a short line of 20 has no more than ten.
        #expect(errors.map(\.name) == [keys[2].name, keys[0].name] && errors[0].tally.errors == Double(third.off) / 2 && errors[1].tally.errors == 1, "\(errors), \(third)")
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing && reader.accuracy == nil)
        #expect(!reader.passages.isEmpty && reader.passages.allSatisfy { colours($0) == Colours() })
        reader.stop()
    }

    /// E and C♯ minor have one signature.
    @Test func beatsBetweenKeysOfOneSignature() throws {
        var settings = book()
        (settings.sightKeys, settings.perKey) = ([MusicKey(rawValue: 11), MusicKey(rawValue: 26)], 1)
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let lines = reader.passages
        #expect(Set(lines.map(\.piece.key.name)) == ["E", "C♯m"])
        hand.go(Clock.now + 200) { reader.playing == 2 }
        #expect((1...2).map { beats(before: lines[$0], after: lines[$0 - 1]) } == [4, 4])
        reader.stop()
    }

    @Test func withoutTimingAndWrongKeys() throws {
        var settings = book()
        (settings.judgeTiming, settings.judgeWrongKeys) = (false, false)
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let lines = reader.passages
        slip(hand)
        hand.go(Clock.now + 200) { reader.playing == 3 }
        let first = colours(lines[0]), third = colours(lines[2])
        #expect(first.right > 10 && [first.off, first.wrong, first.extra] == [0, 0, 0], "\(first)")
        #expect(third.right > 10 && [third.off, third.wrong, third.extra] == [0, 0, 0], "\(third)")
        reader.stop()
        // They stay when the app is opened again, with a note's length that was changed.
        settings.length = 30
        #expect(try Settings(saved: JSONEncoder().encode(settings)) == settings)
    }

    /// A passage that was below the target stays: in free tempo until it is said to be done, then in time. Once enough of it is right, the next one comes.
    @Test func staysUntilItIsPerfect() throws {
        var settings = book()
        settings.once = false
        // The hand here strikes every key alike.
        settings.options.dynamics = .no
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        // The player stops on the way.
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        hand.go(Clock.now + 200) { reader.answered > 0 }
        #expect(reader.report?.contains("in free tempo, then once more in time") == true, "\(reader.report ?? "nothing")")
        hand.go(Clock.now + 60) { reader.asksDone }
        #expect(reader.asksDone && reader.passages[reader.playing].isFree)
        hand.go(Clock.now + 200) { !reader.asksDone }
        #expect(reader.report?.hasPrefix("Free tempo: now in time") == true, "\(reader.report ?? "nothing")")
        hand.go(Clock.now + 200) { reader.answered > 2 }
        #expect(reader.report?.contains("perfect, on to the next one") == true && !reader.asksDone, "\(reader.report ?? "nothing")")
        let keys = reader.passages.prefix(4).map { $0.piece.notes.map(\.key) }
        #expect(keys.count == 4 && keys[1] == keys[0] && keys[2] == keys[0] && keys[3] != keys[0])
        reader.stop()
    }

    /// What is played again counts only the first time: half of the first exercise was missing, and its second round was perfect.
    @Test func theSecondTimeDoesNotCount() throws {
        var settings = book()
        settings.once = false
        settings.options.dynamics = .no
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        // The last notes of an exercise are judged a moment after the next one has begun, and are in the share that is shown a moment later.
        hand.go(Clock.now + 600) { reader.answered == 6 && reader.passages[5].scoreShown.count == reader.passages[5].score.count }
        try #require(reader.answered == 6 && reader.passages[6].scoreShown.count == 0)
        try #require(reader.passages.count > 6, "\(reader.passages.count) exercises, phase \(reader.phase), playing \(reader.playing)")
        let counted = reader.passages[..<6].enumerated().filter { ![1, 2].contains($0.offset) }.map(\.element.score), share = counted.map(\.points).reduce(0, +) / Double(counted.map(\.count).reduce(0, +))
        try #require(reader.passages[2].id == first.id && reader.passages[3].id != first.id && first.score.points < Double(first.score.count))
        let shown = try #require(reader.accuracy)
        #expect(abs(shown - share) < 0.001, "\(shown), not \(share); \(reader.passages.prefix(8).map { "\($0.isFree) \($0.isAgain) \($0.score)" })")
        reader.stop()
    }

    /// A pause after the last note of an exercise, while its last beat still counts: it goes on with the next one from its beginning, and nothing of the one before comes again.
    @Test func aPauseAfterTheLastNote() throws {
        let settings = book(), (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 200) { reader.passages[0].next == nil }
        try #require(reader.playing == 0 && reader.answered == 0 && Clock.now < reader.passages[0].end && !reader.passages[1].isFree)
        reader.pause()
        #expect(reader.playing == 1 && reader.rows[reader.current].passage === reader.passages[1], "it stands at \(reader.playing)")
        reader.resume()
        hand.again()
        hand.go(Clock.now + 200) { reader.answered == 2 }
        #expect(reader.passages[..<2].allSatisfy { $0.score.points == Double($0.score.count) && $0.score.count > 0 }, "\(reader.passages[..<2].map(\.account))")
        reader.stop()
    }

    /// A pause while the last notes of an exercise are still held: it is over and is judged at once, and the round in free tempo that follows a failure stands there. The last beat does not come again.
    @Test func aPauseWhileTheLastNotesAreHeld() throws {
        var settings = book()
        settings.once = false
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number > 0 ? [hit] : tick < half ? [] : [Hit(key: hit.key, on: hit.on, off: hit.off + 3)] }
        hand.ends = false
        hand.go(Clock.now + 200) { Clock.now > first.end + 0.05 }
        try #require(reader.playing == 0 && reader.answered == 0 && reader.passages.count == 1, "\(reader.answered) judged, \(reader.passages.count) exercises")
        reader.pause()
        #expect(reader.answered == 1 && reader.playing == 1 && reader.passages[1].isFree, "it stands at \(reader.playing)")
        #expect(reader.rows[reader.current].passage === reader.passages[1])
        reader.resume()
        hand.again()
        hand.go(Clock.now + 20) { reader.asksDone }
        #expect(reader.playing == 1 && reader.asksDone && reader.answered == 1)
        reader.stop()
    }

    /// A pause while the beats before a round in free tempo are counted, where that is set: that round still comes, and not the one in time behind it.
    @Test func aPauseInTheCountOffOfARoundInFreeTempo() throws {
        var settings = book()
        (settings.once, settings.countsFree) = (false, true)
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        hand.ends = false
        hand.go(Clock.now + 200) { reader.playing == 1 }
        try #require(reader.passages[1].isFree && !reader.passages[1].isScheduled && !reader.passages[2].isFree)
        reader.pause()
        #expect(reader.playing == 1, "it stands at \(reader.playing)")
        reader.resume()
        hand.go(Clock.now + 20) { reader.asksDone }
        #expect(reader.playing == 1 && reader.asksDone)
        reader.stop()
    }

    /// A pause in the moment after the player has said that a round in free tempo is over: it does not come again.
    @Test func aPauseJustAfterARoundInFreeTempo() throws {
        var settings = book()
        settings.once = false
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        hand.ends = false
        hand.go(Clock.now + 200) { reader.answered == 1 && reader.asksDone }
        try #require(reader.playing == 1 && reader.passages[1].isFree && !reader.passages[2].isFree)
        hand.go(Clock.now + 30)
        reader.done()
        try #require(reader.passages[1].isDone && reader.playing == 1, "it stands at \(reader.playing)")
        reader.pause()
        #expect(reader.playing == 2, "it stands at \(reader.playing)")
        reader.stop()
    }

    /// "Skip" in the round in free tempo that follows a failure: the round in time of the same music goes, too, and another piece comes.
    @Test func aSkippedPieceTakesItsRoundsAlong() throws {
        var settings = book()
        settings.once = false
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        let first = reader.passages[0], half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        hand.ends = false
        hand.go(Clock.now + 200) { reader.playing == 1 }
        try #require(reader.passages.prefix(3).map(\.id) == [first.id, first.id, first.id] && reader.passages[1].isFree && !reader.passages[2].isFree)
        reader.skip()
        #expect(reader.passages[1...2].map(\.isSkipped) == [true, true])
        #expect(reader.passages[reader.playing].id != first.id && reader.passages[reader.playing...].allSatisfy { $0.id != first.id })
        reader.stop()
    }

    /// Without colours it counts all the same.
    @Test func withoutColours() throws {
        var settings = book()
        settings.noteColors = false
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 60) { colours(reader.passages[0]).right >= 5 }
        #expect(try #require(reader.accuracy) == 1)
        reader.stop()
    }

    @Test func gradeTenInMinorWaitsForThePedal() throws {
        var settings = book()
        (settings.grade, settings.sightKeys) = (10, MusicKey.minor)
        let (reader, player, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: true)
        #expect(reader.phase == .ready && !reader.passages.isEmpty)
        #expect(reader.passages.allSatisfy { $0.piece.key.isMinor && $0.grade == 10 })
        hand.go(Clock.now + 3)
        #expect(reader.phase == .ready && reader.count == nil && player.clicks.isEmpty)
        reader.resume()
        hand.go(Clock.now + 10) { reader.count == 1 }
        #expect(reader.phase == .playing && reader.count == 1)
        hand.go(Clock.now + 14)
        reader.pause()
        #expect(reader.phase == .paused && reader.count == nil)
        reader.resume()
        hand.again()
        hand.go(Clock.now + 15)
        #expect(reader.phase == .playing && reader.passages.allSatisfy(\.piece.key.isMinor))
        reader.stop()
        // Without the wait it is counted at once.
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 1) { reader.count != nil }
        #expect(reader.count == reader.passages[0].beats.counted(settings.countdown, at: reader.passages[0].pace))
        reader.stop()
    }

    @Test func extractsOfOneStyleInTwoKeys() throws {
        var settings = Settings()
        (settings.autoKeys, settings.once) = (false, true)
        let works = Library.shared.works.filter { $0.style == "Ragtime" }, keys: Set = ["E♭", "F♯m"]
        try #require(!works.isEmpty)
        settings.reading.chosen = Set(works.map(\.place))
        #expect(settings.reading.name(settings.readings) == "Ragtime")
        settings.readings["Rags"] = settings.reading
        #expect(settings.reading.name(settings.readings) == "Rags")
        (settings.levelHigh, settings.sightKeys) = (80, (MusicKey.major.union(MusicKey.minor)).filter { keys.contains($0.name) })
        let (reader, _, _, hand) = session(.keys, settings)
        // Staccato as it is written.
        hand.change = { number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 200) { reader.playing == 2 }
        #expect(reader.playing == 2)
        for own in reader.passages {
            #expect(own.style == "Ragtime" && keys.contains(own.piece.key.name))
            let title = try #require(own.caption)
            #expect(works.contains { title.hasPrefix($0.composer + ": ") }, "\(title)")
        }
        let names = reader.passages.map(\.piece.key.name)
        #expect(names[0] == names[1] && names[1] != names[2] && names[2] == names[3])
        #expect(try #require(reader.accuracy) > 0.7, "\(reader.report ?? "")")
        reader.stop()
        #expect(try Settings(saved: JSONEncoder().encode(settings)).reading.name(settings.readings) == "Rags")
    }

    /// Music with a chord wider than the reach of one hand does not come, and the wider the reach the more music there is.
    @Test func reachOfOneHand() throws {
        let library = Library.shared, before = library.reach
        defer { library.reach = before }
        var counts: [Int] = []
        for reach in [12, 14, 16, 127] {
            var settings = try own("{\"autoKeys\":false,\"levelHigh\":100,\"gap\":1,\"gapSame\":1}")
            settings.handReach = reach
            let (reader, _, _, _) = session(.keys, settings)
            reader.start(settings, waiting: false)
            let all = library.styles.values.joined()
            #expect(!reader.passages.isEmpty && all.allSatisfy { library.extracts[$0].reach <= reach }, "\(reach)")
            counts.append(all.count)
            reader.stop()
        }
        // The files have hardly anything wider than a tenth.
        #expect(counts[0] < counts[1] && counts[1] < counts[2] && counts[2] <= counts[3], "\(counts)")
    }

    /// Pieces whose metre changes, counted off and one after the other without a gap: played as written they are right to their end.
    @Test(arguments: [1, 0]) func changingMetres(_ gap: Int) throws {
        let settings = try own("{\"autoKeys\":false,\"levelHigh\":100,\"gap\":\(gap),\"gapSame\":\(gap),\"tempo\":60,\"reading\":{\"metres\":[\"\(Reading.changing)\"]}}")
        let (reader, _, _, hand) = session(.keys, settings)
        hand.change = { number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 240) { reader.playing == 2 }
        #expect(reader.playing == 2)
        for own in reader.passages { #expect(try #require(own.music).sheet.bars.compactMap(\.time).count > 1, "\(own.id)") }
        #expect(try #require(reader.accuracy) > 0.9, "\(reader.report ?? "")")
        reader.stop()
    }

    @Test(arguments: [("three staves", "on three staves", 3), ("four staves", "on four staves", 4), ("alto and tenor clefs", "alto and tenor clefs", 4)])
    func hymnsOnMoreStaves(_ mark: String, _ words: String, _ staves: Int) throws {
        var settings = try own("{\"autoKeys\":false,\"levelHigh\":100,\"gap\":1,\"gapSame\":1,\"sightKeys\":[4,18],\"reading\":{\"marks\":[\"\(mark)\"]}}")
        settings.options.dynamics = .no
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        #expect(!reader.passages.isEmpty && reader.passages.allSatisfy { $0.caption?.contains(words) == true })
        hand.go(Clock.now + 200) { reader.playing == 2 }
        #expect(reader.playing == 2)
        #expect(try #require(reader.accuracy) == 1)
        reader.stop()
    }

    /// In free tempo and in a check-up nothing stays until it is right: after what went wrong other music comes.
    @Test(arguments: [true, false]) func otherMusicComesAfterAMistake(_ isFree: Bool) throws {
        UserDefaults.standard.register(defaults: ["checkUp": !isFree])
        var settings = Settings()
        settings.readsFree = isFree
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        try #require(reader.isCheckUp != isFree)
        let first = try #require(reader.passages.first), half = first.piece.ticks / 2
        hand.change = { number, tick, _, hit in number == 0 && tick > half ? [] : [hit] }
        hand.go(Clock.now + 200) { reader.asksDone && hand.free.next > 1 || reader.playing > 0 }
        hand.free.next += 2
        hand.go(Clock.now + 400) { reader.answered >= 3 }
        #expect(reader.passages.filter { $0.id == first.id && $0.piece.ticks == first.piece.ticks }.count == 1, "\(reader.passages.map(\.id))")
        reader.stop()
    }

    /// Two moments in the middle are left out: the bar comes once more, and where it goes wrong again it becomes an exercise, one a day.
    @Test func inFreeTempoWrongTwice() throws {
        var settings = Settings()
        settings.readsFree = true
        let (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        #expect(reader.passages.allSatisfy { $0.caption?.contains("in free tempo") == true })
        var said: [String] = []
        func leaveOut(until isOver: @escaping () -> Bool) {
            hand.go(Clock.now + 1500) {
                if reader.asksDone, hand.free.number == reader.playing, hand.free.next == max(1, moments(reader.passages[reader.playing]) / 2 - 1) { hand.free.next += 2 }
                if let report = reader.report, said.last != report { said.append(report) }
                return isOver()
            }
        }
        leaveOut { said.contains { $0.contains("wrong again") } }
        #expect(said.contains { $0.wholeMatch(of: /Free tempo · .*once more: bars? .*/) != nil }, "\(said)")
        #expect(said.last?.contains("wrong again: now an exercise in “Learn a piece”, bar") == true, "\(said)")
        #expect(Pieces.shared.all.count == 1)
        leaveOut { said.contains { $0.contains("not clean yet") } }
        #expect(said.last?.contains("not clean yet") == true, "\(said.suffix(3))")
        #expect(Pieces.shared.all.count == 1)
        reader.stop()
    }

    /// Only the right hand is played: the bars with a left hand become an exercise in a break.
    @Test func exerciseOfWhatWentWrong() throws {
        var settings = try own(#"{"gap":4,"gapSame":4}"#)
        settings.options.dynamics = .no
        let (reader, _, _, hand) = session(.keys, settings)
        #expect(settings.reading.name(settings.readings) == "Everything")
        hand.change = { number, _, key, hit in upper(reader.passages[number], key) ? [hit] : [] }
        reader.start(settings, waiting: false)
        // Some exercises have hardly a note for the right hand.
        func failed() -> Passage? { reader.passages.prefix(reader.playing).first { own in own.heard.count > 3 && own.music.flatMap { own.stumbled(in: $0.sheet) } != nil } }
        hand.go(Clock.now + 900) { failed() != nil }
        reader.pause()
        let own = try #require(failed()), music = try #require(own.music), bars = try #require(own.stumbled(in: music.sheet))
        #expect(own.made == nil)
        own.makeExercise()
        #expect(own.made == music.sheet.name(bars) || own.made?.hasPrefix("bar") == true)
        let work = try #require(Pieces.shared.all.first)
        #expect(Pieces.shared.all.count == 1 && work.excerpts.map(\.bars) == [bars.lowerBound + music.first..<bars.upperBound + music.first])
        own.makeExercise()
        #expect(Pieces.shared.all.count == 1)
        // It is there to be learned, and not clean yet.
        let course = Course(.passages, settings, scratch.appending(path: UUID().uuidString))
        #expect(course.path.contains { $0.hasPrefix(work.id) } && course.items(.known).isEmpty)
        reader.stop()
    }

    /// Every other bar without the metronome, five seconds to look at the first exercise, and the bars go as they begin.
    @Test func automaticExtractsWithBarsThatDisappear() throws {
        let settings = try own(#"{"hidesPlayed":true,"look":5,"gap":0,"gapSame":0,"silentBars":1,"clickBars":1}"#)
        #expect(settings.options.hidesPlayed && settings.options.look == 5 && settings.options.silentBars == 1 && settings.options.clickBars == 1)
        let (reader, player, _, hand) = session(.keys, settings), began = Clock.now
        hand.change = { number, _, key, hit in upper(reader.passages[number], key) ? [hit] : [] }
        reader.start(settings, waiting: false)
        hand.go(Clock.now + 20) { reader.count != nil }
        // As many beats as the metre of the first one has in that time.
        let first = reader.passages[0]
        #expect(reader.count == first.beats.counted(settings.countdown, at: first.pace) && Clock.now - began > 5 && Clock.now - began < 6, "\(reader.count ?? 0) after \(Clock.now - began) s")
        var odd: [String] = []
        hand.go(Clock.now + 90) {
            let own = reader.passages[reader.playing], piece = own.piece, tick = (Clock.now - own.start) / own.tick
            guard own.isScheduled, tick > 1, own.swing == 0.5 else { return false }
            let bar = (Int(tick) - piece.upbeat + piece.bar) / piece.bar, gone = min(piece.ticks, piece.upbeat + bar * piece.bar)
            if reader.hidden != gone, odd.count < 5 { odd.append("\(Int(tick)): \(reader.hidden), not \(gone)") }
            return false
        }
        #expect(odd.isEmpty, "\(odd)")
        for own in reader.passages.prefix(reader.playing) where own.swing == 0.5 {
            let clicks = player.clicks.filter { $0.at > own.start - 0.01 && $0.at < own.end - 0.01 }.map { Int((($0.at - own.start) / own.tick).rounded()) }.filter { $0 >= own.piece.upbeat }
            #expect(!clicks.isEmpty && clicks.allSatisfy { ($0 - own.piece.upbeat) / own.piece.bar % 2 == 0 }, "\(own.id): \(clicks)")
        }
        #expect(Set(reader.passages.compactMap { $0.caption?.components(separatedBy: "\n").first }).count > 1)
        #expect(Set(reader.passages.map(\.piece.key.name)).isSubset(of: ["C", "Am"]))
        #expect(try #require(reader.accuracy) > 0.2)
        reader.stop()
    }

    /// The page says it before the end of an exercise.
    @Test func countOffOrGoesOn() throws {
        func endings(_ settings: Settings) -> (all: [(SightReader.Ending?, isSame: Bool, beat: Double)], reader: SightReader) {
            let (reader, _, _, hand) = session(.keys, settings)
            reader.start(settings, waiting: false)
            var all: [(SightReader.Ending?, isSame: Bool, beat: Double)] = []
            // The music is drawn by chance: until one in the same key was among them, and without a wait one in the same metre, too.
            hand.go(Clock.now + 900) {
                let own = reader.passages[reader.playing]
                if all.count == reader.playing, own.isScheduled, Clock.now > own.end - 2 {
                    let next = reader.passages[reader.playing + 1]
                    all.append((reader.rows.last { $0.passage === own }.flatMap(reader.ending), next.piece.key.sharps == own.piece.key.sharps, next.pace * Double(next.beat)))
                }
                return all.count >= 4 && all.contains { settings.gapSame > 0 ? $0.isSame : $0.0 == .goesOn } || all.count == 30
            }
            reader.stop()
            return (all, reader)
        }
        let first = try endings(own(#"{"tempo":120,"autoKeys":false,"ahead":2}"#)).all
        // Four beats at 60 in the same key, eight before another one, as a time: at 120 so many quarters are 8 and 16, dotted quarters fewer.
        #expect(first.count >= 4 && first.allSatisfy { $0.0 == .counted(Int((($0.isSame ? 4 : 8) / $0.beat - 0.001).rounded(.up))) }, "\(first)")
        #expect(first.contains { $0.isSame })
        // Without a wait it goes on as one piece where the metre stays, and another key is counted off by a whole bar.
        let settings = try own(#"{"tempo":120,"autoKeys":false,"ahead":2,"gap":0,"gapSame":0}"#), (all, reader) = endings(settings)
        #expect(all.contains { $0.0 == .goesOn } && all.allSatisfy { $0.0 != .goesOn || $0.isSame }, "\(all)")
        for (number, own) in all.enumerated() where !own.isSame {
            let next = reader.passages[number + 1]
            guard case .counted(let count?)? = own.0 else { Issue.record("exercise \(number + 1): \(String(describing: own.0))"); continue }
            #expect(count >= 3 && count % next.beats.count == 0 || count % (next.piece.bar / (Piece.quarter * 4 / next.piece.unit)) == 0, "\(count) beats")
        }
    }

    /// Learned: C and A minor, from nothing. What was played decides on the first one that does not stand there yet: slower, and with the hand that failed.
    @Test func automaticFromTheFirstKeys() throws {
        var settings = book()
        (settings.autoKeys, settings.perKey) = (true, 1)
        let (reader, _, _, hand) = session(.keys, settings), course = reader.course
        #expect(course.items(.learning).map(course.name) == ["C", "Am"].map { "\($0), level 1.0 to read (the book's grade 2)" })
        #expect(course.items(.learning).allSatisfy { course.needed($0) == 4 && course[$0].steps == 0 } && course.standing == "0 of 150")
        hand.change = { number, _, key, hit in upper(reader.passages[number], key) ? [hit] : [] }
        reader.start(settings, waiting: false)
        let first = reader.passages.compactMap(\.caption)
        #expect(first.count >= 2 && Set(first.map { $0.replacingOccurrences(of: "half notes", with: "quarter notes") }) == Set(["C", "Am"].map { "\($0) · level 1.0 to read (the book's grade 2) · 60 quarter notes a minute · new" }), "\(first)")
        #expect(first.first != first.dropFirst().first)
        hand.go(Clock.now + 400) { reader.passages.contains { $0.hand == 1 } }
        let alone = try #require(reader.passages.first { $0.hand == 1 })
        #expect(alone.tempo < 60 && alone.caption?.contains("left hand alone") == true && alone.caption?.contains("both hands: level 1.0 to read") == true, "\(alone.caption ?? "")")
        reader.stop()
        #expect(course.items(.learning).prefix(2).allSatisfy { course[$0].steps == 0 })
        settings.perKey = 2
        let again = session(.keys, settings).r
        again.start(settings, waiting: false)
        #expect(again.passages.count >= 2 && again.passages[0].piece.key == again.passages[1].piece.key)
        again.stop()
    }

    /// Five notes from the tonic up, a finger for each, as the key writes them: for the right hand the first tonic from B3 on, for the left from B2 on.
    @Test(arguments: [
        (7, "C4 D4 E4 F4 G4", "C3 D3 E3 F3 G3"), (22, "A4 B4 C5 D5 E5", "A3 B3 C4 D4 E4"), (24, "B3 C#4 D4 E4 F#4", "B2 C#3 D3 E3 F#3"), (5, "Bb4 C5 D5 Eb5 F5", "Bb3 C4 D4 Eb4 F4"),
        (14, "C#4 D#4 E#4 F#4 G#4", "C#3 D#3 E#3 F#3 G#3"), (29, "A#4 B#4 C#5 D#5 E#5", "A#3 B#3 C#4 D#4 E#4"), (0, "Cb4 Db4 Eb4 Fb4 Gb4", "Cb3 Db3 Eb3 Fb3 Gb3"), (15, "Ab4 Bb4 Cb5 Db5 Eb5", "Ab3 Bb3 Cb4 Db4 Eb4")
    ]) func theFirstStepsStayOnFiveNotesOfTheirKey(_ key: Int, _ right: String, _ left: String) {
        // One hand after the other; each of these forty pieces has other notes of the five. A finger stands at the first note of each hand: the key is the same with it and without.
        let all = (0..<40).flatMap { FirstSteps(level: 0.5, key: MusicKey(rawValue: key), seed: $0).sheet.bars.flatMap(\.voices) }
        func notes(_ staff: Int) -> Set<Sheet.Pitch> { Set(all.filter { $0.staff == staff }.flatMap(\.events).flatMap(\.pitches).map { Sheet.Pitch(step: $0.step, alter: $0.alter) }) }
        func five(_ names: String) -> Set<Sheet.Pitch> { Set(names.split(separator: " ").map { pitch(String($0)) }) }
        #expect(notes(0) == five(right) && notes(1) == five(left))
    }

    /// The check-up begins with one hand; where all is right the next ones are far beyond.
    @Test func checkUpFromTheFirstSteps() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = try own(#"{"gap":1,"gapSame":1}"#), (reader, _, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        #expect(reader.isCheckUp)
        #expect(reader.passages[0].caption?.wholeMatch(of: /(?s)First steps: one hand, three notes.*check-up/) != nil, "\(reader.passages[0].caption ?? "")")
        hand.go(Clock.now + 60) { reader.passages.contains { $0.caption?.contains(/level [2-9]/) == true } }
        #expect(reader.passages.contains { $0.caption?.contains(/level [2-9]/) == true }, "\(reader.passages.compactMap(\.caption))")
        reader.stop()
    }

    /// "I can't play this" at each: the check-up is soon over.
    @Test(arguments: [Subject.keys, .rhythm, .technique, .transposing]) func checkUpThatIsAllTooHard(_ subject: Subject) throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings(), (reader, _, _, hand) = session(subject, settings)
        hand.change = { _, _, _, _ in [] }
        hand.ends = false
        reader.start(settings, waiting: false)
        #expect(reader.isCheckUp)
        var taps = 0
        while reader.isCheckUp, reader.phase != .stopped, taps < 60 {
            hand.go(Clock.now + 2)
            guard reader.isCheckUp, reader.phase != .stopped else { break }
            let own = reader.passages[reader.playing]
            reader.pass()
            taps += 1
            #expect(reader.phase == .stopped || reader.passages[reader.playing] !== own)
        }
        #expect(!reader.isCheckUp && taps > 1 && taps < 25, "\(taps)")
        reader.stop()
    }

    // MARK: Songs, and one hand

    /// Settings of a version that had a share for swing; the keyboard plays the right hand louder.
    @Test func songInAnotherKeyWithTheSinger() throws {
        let settings = try own(#"{"saysWhy":true,"reading":{"kinds":["Accompaniment"]},"options":{"swing":67,"swingsAll":true,"sings":true,"transposes":true,"shift":2,"dynamics":"Shown","melody":"Counts","pedal":"Shown"}}"#)
        #expect(settings.reading.name(settings.readings) == "Everything with Accompaniment")
        let (reader, player, _, hand) = session(.keys, settings)
        hand.change = { number, _, key, hit in [Hit(key: hit.key, on: hit.on, off: hit.off, vel: upper(reader.passages[number], key) ? 96 : 64)] }
        reader.start(settings, waiting: false)
        for own in reader.passages {
            #expect(abs(own.shift) == 2 || abs(own.shift) == 10)
            #expect(own.target != nil && Options.steps(2) == "a whole step up")
            #expect(own.plays?.contains("the singer’s line") == true, "\(own.plays ?? "nothing")")
        }
        var said: [String] = []
        hand.go(Clock.now + 90) {
            if let report = reader.report, said.last != report { said.append(report) }
            return said.count > 1
        }
        #expect(said.contains { $0.contains(" louder") }, "\(said)")
        #expect(!player.performed.isEmpty)
        #expect(try #require(reader.accuracy) > 0.85)

        // To hear it again, in a break: as it was played, as it is written, and once more ends it.
        let own = reader.passages[0], sounded = player.performed.count
        reader.hear(own, asWritten: false)
        #expect(reader.hearing == nil && player.performed.count == sounded)
        reader.pause()
        reader.hear(own, asWritten: false)
        #expect(reader.hearing?.passage === own && reader.hearing?.asWritten == false && player.performed.last?.notes.count == own.recording.count)
        reader.hear(own, asWritten: true)
        #expect(reader.hearing?.asWritten == true && player.performed.last?.notes.count == own.written.count)
        #expect(!own.recording.isEmpty && !own.written.isEmpty)
        let stops = player.stops
        reader.hear(own, asWritten: true)
        #expect(reader.hearing == nil && player.stops > stops)
        reader.hear(own, asWritten: true)
        reader.resume()
        #expect(reader.phase == .playing)
        reader.stop()
        #expect(reader.hearing == nil)
    }

    /// What is played again in a break is marked until its last note has sounded, and no longer.
    @Test func whatIsHeardAgainIsMarkedUntilItIsOver() async throws {
        let settings = book(), (reader, player, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        defer { reader.stop() }
        hand.go(Clock.now + 60) { reader.playing == 1 }
        reader.pause()
        let own = reader.passages[0]
        reader.hear(own, asWritten: true)
        await go(try #require(player.performed.last?.notes.map(\.off).max()))
        #expect(reader.hearing?.passage === own)
        await go(1)
        #expect(reader.hearing == nil)
    }

    /// While music goes on, the keys are looked after more than a hundred times in a second, and the iPad rests between two looks.
    @Test func itLooksAHundredTimesInASecondAndRestsBetween() async {
        let settings = book(), (reader, _, _, _) = session(.keys, settings)
        reader.start(settings, waiting: false)
        defer { reader.stop() }
        var looks = 0
        await go(1) { looks += 1; return false }
        #expect(looks > 100 && looks < 150, "\(looks)")
    }

    @Test func rightHandWithTheAppAtTheLeft() throws {
        let settings = try own(#"{"levels":[22,32,44,56,68,82,96,110],"options":{"hands":0,"accompanied":true,"dynamics":"Off"}}"#), (reader, player, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        // Whatever fails: one that goes on playing would hold up the tests after it.
        defer { reader.stop() }
        #expect(reader.passages.allSatisfy { $0.hand == 0 && $0.plays == "The app plays the left hand" }, "\(reader.passages.map { $0.plays ?? "-" })")
        // A staccato note is left early.
        hand.change = { number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
        hand.go(Clock.now + 200) { reader.playing == 2 }
        #expect(try #require(reader.accuracy) == 1, "\(reader.passages.prefix(2).map { "\($0.id): \($0.account)" })")
        let own = reader.passages[0], left = own.piece.notes.filter { $0.staff == 1 && $0.key > 0 && $0.end > $0.start }
        #expect(player.performed.first?.notes.isEmpty == left.isEmpty)
    }

    /// No beat between two exercises: what the app plays of the next one is given to the piano before it begins, or its first note would come late.
    @Test func theAppIsReadyForTheNextOne() throws {
        let settings = try own(#"{"gap":0,"gapSame":0,"options":{"hands":0,"accompanied":true,"dynamics":"Off"}}"#), (reader, player, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        defer { reader.stop() }
        hand.go(Clock.now + 200) { player.performed.count == 2 }
        #expect(Clock.now < reader.passages[1].start - 0.3, "\(reader.passages[1].start - Clock.now) s before")
    }
    /// Where the player judges first, the app plays along with this exercise, and nothing of the next one until then.
    @Test func theAppWaitsForTheVerdict() throws {
        let settings = try own(#"{"gap":0,"gapSame":0,"verdictEverywhere":true,"options":{"hands":0,"accompanied":true,"dynamics":"Off"}}"#), (reader, player, _, hand) = session(.keys, settings)
        reader.start(settings, waiting: false)
        defer { reader.stop() }
        hand.go(Clock.now + 200) { reader.verdict.isOpen }
        #expect(reader.verdict.isOpen && player.performed.count == 1, "\(player.performed.count) times")
    }
}

/// Passages of a piece that come again after days.
@MainActor struct PassageTests {
    init() { begin() }

    private func work(_ music: String) -> Work {
        var own = Work(id: Pieces.newID(), sheet: sheet([(0, music)]), source: .hand)
        own.excerpts = [Excerpt(id: own.id + "/1", bars: 0..<own.sheet.bars.count)]
        Pieces.shared.save(own)
        return own
    }

    /// Clean in all keys yesterday: half of the notes are hidden in the first turn from memory, and each appears when it was played.
    @Test func byHeart() throws {
        let settings = try own(#"{"gap":1,"gapSame":1,"passageRule":{"known":2,"nextDay":false,"few":1,"start":1,"firm":2,"distance":0},"playing":{"first":100,"apart":false,"varied":0,"within":false}}"#)
        let id = work("C4:4 D4:4 E4:4 F4+A4:4 | G4:8 F4:8 E4:8 D4:8 C4:8 D4:8 E4:8 F4:8").id + "/1", today = Date.days(since: 2026)
        Kept.set(Dictionary(uniqueKeysWithValues: [id, id + "~own"].map { ($0, Speeds.Record(isDone: true, due: today + 3, gap: 3)) }), "records")
        Kept.set(Dictionary(uniqueKeysWithValues: (0..<15).map { ("\(id):\($0)", Speeds.Last(tempo: 400, day: today - 1, isOver: true)) }), "lastSpeeds")
        Speeds.shared = Speeds()
        let (reader, _, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false)
        let own = try #require(reader.passages.first { $0.caption?.contains("by heart") == true })
        #expect(own.caption?.contains("by heart, 50% of the notes hidden") == true, "\(own.caption ?? "")")
        let notes = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start }
        #expect(abs(own.secret.count - notes.count / 2) <= 1 && own.secret.allSatisfy { !own.isSeen($0) }, "\(own.secret.count) of \(notes.count)")
        #expect(notes.filter { !own.secret.contains($0) }.allSatisfy(own.isSeen))
        // The practice round hides the same notes as the graded one after it.
        let graded = reader.passages[1]
        #expect(own.isPractice && !graded.isPractice && graded.secret == own.secret)
        hand.go(Clock.now + 90) { reader.playing > 0 || reader.phase != .playing }
        #expect(own.secret.allSatisfy(own.isSeen) && graded.secret.allSatisfy { !graded.isSeen($0) })
        hand.go(Clock.now + 90) { reader.answered > 1 }
        // The last bar is shown when the last key is up.
        hand.go(Clock.now + 1)
        #expect(graded.secret.allSatisfy(graded.isSeen), "scored \(graded.scored) of \(graded.piece.ticks)")
        #expect(try #require(reader.accuracy) > 0.9)
        reader.stop()
    }

    /// What brought no gain for days comes as the part that goes wrong: two bars of a passage.
    @Test func bars() throws {
        let settings = try own(#"{"gap":1,"gapSame":1,"playing":{"first":100,"apart":false,"varied":0,"within":false},"options":{"shaded":0}}"#)
        let id = work("C4:4 D4:4 E4:4 F4+A4:4 | G4:8 F4:8 E4:8 D4:8 C4:8 D4:8 E4:8 F4:8 | E4:8 D4:8 C4:8 D4:8 E4:8 F4:8 G4:8 F4:8").id + "/1"
        stuck(id, tempo: 60, place: 1, also: [id + "~own"])
        let (reader, _, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false)
        let own = try #require(reader.passages.first)
        #expect(own.caption?.contains("only bars 2 to 3, where it goes wrong") == true, "\(own.caption ?? "")")
        #expect(own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.count == 16)
        hand.go(Clock.now + 60) { reader.answered > 1 }
        #expect(try #require(reader.accuracy) > 0.9)
        reader.stop()
    }

    /// The same of a scale: some of its notes.
    @Test func notesOfAScale() throws {
        let settings = try own(#"{"gap":1,"gapSame":1,"options":{"shaded":0},"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"]}}"#)
        stuck("major:run", tempo: 200, place: 8, also: [])
        // The loudness had its turn today.
        let folder = scratch.appending(path: UUID().uuidString), course = Course(.technique, settings, folder.appending(path: "course"))
        course.train(Area.dynamics)
        course.flush()
        let (reader, _, _, hand) = session(.technique, settings, in: folder)
        reader.start(settings, waiting: false)
        let own = try #require(reader.passages.first)
        #expect(own.caption?.contains("only the notes where it goes wrong") == true, "\(own.caption ?? "")")
        hand.go(Clock.now + 60) { reader.answered > 1 }
        #expect(try #require(reader.accuracy) > 0.9)
        reader.stop()
    }

    private func stuck(_ id: String, tempo: Int, place: Int, also done: [String]) {
        let today = Date.days(since: 2026)
        var records = [id: Speeds.Record(turns: [tempo], due: today, gap: 1), id + "~part": Speeds.Record(due: today)]
        for own in done { records[own] = Speeds.Record(isDone: true, due: today + 3, gap: 3) }
        Kept.set(records, "records")
        Kept.set(["\(id):7": Speeds.Last(tempo: tempo, day: today - 1, isOver: true)], "lastSpeeds")
        Kept.set(["\(id):7": [[place, 0], [place, 1], [place, 0]]], "spots")
        Speeds.shared = Speeds()
    }
}

// MARK: What the tests share

/// As the page tests give them to the app.
/// Each passage comes once: new music else stays until enough of it is right.
private func own(_ json: String) throws -> Settings {
    var settings = try Settings(saved: Data(json.utf8)); settings.once = true
    return settings
}

/// Only the exercises of the book, in chosen keys.
@MainActor private func book() -> Settings {
    var settings = Settings()
    (settings.autoKeys, settings.reading.chosen, settings.once) = (false, [Reading.book], true)
    return settings
}

private struct Colours: Equatable { var right = 0, off = 0, wrong = 0, extra = 0 }

/// What the page shows of an exercise: the colours of its notes, and the wrong keys.
@MainActor private func colours(_ own: Passage) -> Colours {
    var out = Colours(extra: own.shownExtras.count)
    for note in own.piece.notes.indices where own.piece.notes[note].key > 0 && own.piece.notes[note].end > own.piece.notes[note].start {
        switch own.shown(note) { case .right: out.right += 1; case .off: out.off += 1; case .wrong: out.wrong += 1; case nil: break }
    }
    return out
}

/// The beats from the end of one exercise to the beginning of the next.
@MainActor private func beats(before next: Passage, after last: Passage) -> Int {
    Int(((next.start + next.sounds(0) * next.tick - last.end) / next.pace / Double(next.beat)).rounded())
}

/// The key is one of the upper staff.
@MainActor private func upper(_ own: Passage, _ key: Int) -> Bool { own.piece.notes.contains { $0.staff == 0 && $0.key + own.shift == key } }

/// How many moments with notes an exercise has.
@MainActor private func moments(_ own: Passage) -> Int { Set(own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start)).count }

/// As tools/fakepiano.swift: one wrong key in the first exercise, nothing of the second, the third 0.2 s late.
@MainActor private func slip(_ hand: Hand) {
    var isWrong = false
    hand.change = { [reader = hand.r] number, _, _, hit in
        switch number {
        case 0:
            defer { isWrong = true }
            guard !isWrong else { return [hit] }
            let own = reader.passages[0], used = Set(own.piece.notes.map { $0.key + own.shift }), free = (hit.key...108).first { !used.contains($0) }!
            return [hit, Hit(key: free, on: own.start + 3.3, off: own.start + 3.5)]
        case 1: return []
        case 2: return [Hit(key: hit.key, on: hit.on + 0.2, off: hit.off + 0.2)]
        default: return [hit]
        }
    }
}
