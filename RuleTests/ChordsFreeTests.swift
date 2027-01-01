import Foundation
import Testing

/// "chord progressions should just be free tempo with no count off […] the point is to learn the chords and progressions themselves": no beat, no count-off, no tempo that grows, and each one is over with
/// its last chord. "this chord progression is literally just playing c four times": one chord alone is one stroke.
@MainActor struct ChordsFreeTests {
    init() { begin() }

    /// By hand, these progressions with this voicing in these keys.
    private func chosen(_ progressions: [String], _ voicing: Voicing = .close, _ keys: [Int] = [7], _ more: (inout Settings) -> Void = { _ in }) -> Sitting {
        var settings = Settings()
        (settings.autoHarmony, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys) = (false, Set(progressions), [voicing], Set(keys.map(MusicKey.init)))
        more(&settings)
        return Sitting(.harmony, with: settings)
    }
    /// When something is struck in it.
    private func moments(_ passage: Passage) -> [Int] { Set(passage.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map(\.start)).sorted() }
    /// What of a chord is seen on the page.
    private func seen(_ passage: Passage, _ moment: Int) -> [Bool] { passage.piece.notes.indices.filter { passage.piece.notes[$0].key > 0 && passage.piece.notes[$0].start == moments(passage)[moment] }.map(passage.isSeen) }

    /// Nobody set it: it is on at first, for who had the version before, too. What was the limit of itself is 120 now; one that the user set stays.
    @Test func itIsOnAtFirst() throws {
        #expect(Settings().harmony.isFree)
        let old = try Settings(saved: Data(#"{"harmony":{"most":200,"tempo":75},"solo":{"most":200},"leads":{"most":160}}"#.utf8))
        #expect(old.harmony.isFree && old.harmony.tempo == 75 && (old.harmony.most, old.solo.most, old.leads.most) == (120, 120, 120))
        let set = try Settings(saved: Data(#"{"harmony":{"most":180},"solo":{"most":150},"leads":{"most":140}}"#.utf8))
        #expect((set.harmony.most, set.solo.most, set.leads.most) == (180, 150, 140))
        var own = old
        (own.harmony.isFree, own.harmony.most) = (false, 200)
        let kept = try Settings(saved: JSONEncoder().encode(own))
        #expect(!kept.harmony.isFree && kept.harmony.most == 200)
    }

    /// In Automatic practice: ten progressions, each once, right at once. Nothing ticks, nothing is counted, nobody says that he is done, and the next one is there within a second.
    @Test func oneAfterTheOther() throws {
        let own = try Sitting(.harmony, "{}"), reader = own.reader
        var over: [Int: Double] = [:], begun: [Int: Double] = [:], buttons = 0, counts = 0
        own.hand.go(Clock.now + 300) {
            let number = reader.playing, now = reader.passages[number]
            if now.isScheduled, begun[number] == nil { begun[number] = Clock.now }
            for number in reader.passages.indices where reader.passages[number].isDone && over[number] == nil { over[number] = Clock.now }
            (buttons, counts) = (buttons + (reader.asksDone ? 1 : 0), counts + (reader.count == nil ? 0 : 1))
            return reader.answered >= 10
        }
        #expect(reader.answered >= 10 && own.player.clicks.isEmpty && buttons == 0 && counts == 0, "\(reader.answered) answered, \(own.player.clicks.count) ticks")
        let items = reader.passages.prefix(10).map { "\($0.item ?? "")" }
        #expect(Set(items).count == 10, "\(items)")
        #expect(reader.passages.prefix(10).allSatisfy { !$0.isPractice && $0.caption?.contains("in free tempo") == true && $0.caption?.contains("a minute") == false })
        for number in 1..<10 { #expect(try #require(begun[number]) - #require(over[number - 1], "round \(number - 1) was never over") < 1, "before \(items[number])") }
        #expect(reader.accuracy == 1 && Speeds.shared.climbs.isEmpty)
        reader.stop()
    }

    /// The very first one is one chord: one stroke, however many bars it lasts. Two chords in turn come as often as is set, and twelve bars with four of the same chord strike it once.
    @Test func oneChordIsOneStroke() throws {
        #expect(moments(try Sitting(.harmony, "{}").reader.passages[0]).count == 1)
        #expect(moments(chosen(["I*2-V*2"]).reader.passages[0]).count == 5)
        #expect(moments(chosen(["I7*4-IV7*2-I7*2-V7-IV7-I7-V7"], .shell).reader.passages[0]).count == 8)
        // With the metronome it is struck in each bar, as before.
        #expect(moments(chosen(["I*2-V*2"]) { $0.harmony.isFree = false }.reader.passages[0]).count == 9)
    }

    /// The keys of a chord come one after the other, from the bottom or from the top: it is over with the last one, the root in the other hand, and no key of it falls to what comes next; nor does
    /// the root an octave lower with it.
    @Test(arguments: [false, true]) func theKeysOfAChordStayTogether(_ isFromTheTop: Bool) throws {
        let own = chosen(["I*2-V*2"], .close, [7, 8]), reader = own.reader, passage = reader.passages[0], all = moments(passage)
        own.hand.due = .infinity
        own.hand.go(Clock.now + 1)
        func strike(_ key: Int) { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.03); Clock.now += 0.04; reader.advance(to: Clock.now) }
        for (number, moment) in all.enumerated() {
            let sorted = Set(passage.piece.notes.filter { $0.key > 0 && $0.start == moment }.map(\.key)).sorted(), keys = isFromTheTop ? sorted.reversed() : sorted
            keys.dropLast().forEach(strike)
            #expect(passage.seeking?.next == number && !passage.isDone, "\(keys) in chord \(number + 1)")
            strike(keys.last!)
            if number + 1 == all.count { strike(sorted[0] - 12) }
        }
        #expect(passage.isDone && passage.score.points == 5 && passage.score.count == 5 && passage.extras.isEmpty, "\(passage.score)")
        own.hand.go(Clock.now + 2)
        let next = reader.passages[1]
        #expect(reader.playing == 1 && next.extras.isEmpty && next.presses.isEmpty && next.seeking?.next == 0)
        reader.stop()
    }

    /// A chord that is not known: the wrong key is red, the notes of the chord come up, and it goes on once they are found. Nothing of the next chord is seen before.
    @Test func aWrongKeyShowsTheChord() throws {
        let own = chosen(["I-V-vi-IV"]), reader = own.reader, passage = reader.passages[0]
        own.hand.tries = { [hand = own.hand] number, moment in number == 0 && moment == 2 ? [hand.stranger(0)] : [] }
        try own.until { _ in passage.seeking?.next == 2 }
        #expect(!seen(passage, 2).contains(true) && passage.shownExtras.isEmpty)
        try own.until { _ in !passage.shownExtras.isEmpty }
        #expect(seen(passage, 2).allSatisfy { $0 } && !seen(passage, 3).contains(true) && !passage.isDone)
        try own.until { _ in passage.isDone }
        #expect(passage.score.count == 9 && passage.score.points == 8, "\(passage.score)")
        reader.stop()
    }

    /// Below the lower end of the target range the same comes once more, the same notes, and after it was right another one. Never right, it comes as often as is set for a day.
    @Test(arguments: [1, 2, 100]) func untilItIsRight(_ failures: Int) throws {
        let own = try Sitting(.harmony, "{}"), reader = own.reader
        // One that has several chords, some of them not found at once.
        own.hand.tries = { [hand = own.hand] number, _ in number < failures ? [hand.stranger(number)] : [] }
        let times = min(failures + 1, own.settings.tries)
        try own.until { $0.reader.answered > times }
        let all = reader.passages.prefix(times + 1)
        #expect(Set(all.prefix(times).map { "\($0.item ?? "") \($0.piece.notes.map(\.key))" }).count == 1)
        #expect(all.last!.item != all.first!.item)
        #expect(own.player.clicks.isEmpty)
        reader.stop()
    }

    /// Known by its chords and by no tempo: right on some days it is known, and its other keys come once the first was right.
    @Test func knownByItsChords() throws {
        var settings = Settings()
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.varied) = (true, ["I-V-vi-IV"], [.close], 0)
        let folder = scratch.appending(path: UUID().uuidString)
        var first = "", days = 0
        for day in 1...6 where days == 0 {
            let (reader, player, _, hand) = session(.harmony, settings, in: folder)
            reader.course.today = { day }
            reader.start(settings, waiting: false)
            hand.go(Clock.now + 60) { reader.answered >= 4 }
            #expect(reader.answered >= 4 && player.clicks.isEmpty, "day \(day)")
            if day == 1 {
                first = try #require(reader.passages[0].item)
                #expect(Set(reader.passages.prefix(4).compactMap(\.item)).count == 4, "four keys on the first day")
            }
            if reader.course[first].stage == .known { days = day }
            reader.stop()
        }
        #expect((2...4).contains(days), "known on day \(days)")
    }

    /// Said to be known, it does not come again before its day, in no key.
    @Test func saidToBeKnown() throws {
        let own = try Sitting(.harmony, "{}"), course = own.reader.course, item = try #require(own.reader.passages[0].item), group = Harmony.group(item)
        course.know(harmony: item)
        #expect(course.path.filter { Harmony.group($0) == group }.allSatisfy { course[$0].stage == .known && course[$0].due > course.today() })
        #expect(course.items(.known).count > 1)
        own.reader.skip()
        own.hand.skipped()
        try own.until { $0.reader.answered >= 8 }
        #expect(!own.reader.passages.dropFirst().contains { Harmony.group($0.item!) == group }, "\(item), then \(own.reader.passages.dropFirst().map(\.item!))")
        own.reader.stop()
    }

    /// In free tempo they are done so quickly that the new ones would never end: every other one is one that was learned and whose day has come.
    @Test func learnedOnesComeBetween() throws {
        let own = try Sitting(.harmony, "{}"), course = own.reader.course
        own.reader.stop()
        let learned = Set(course.path.map(Harmony.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(3)), now = course.today()
        for group in learned { course.know(harmony: try #require(course.path.first { Harmony.group($0) == group })) }
        course.today = { now + 30 }
        let turns = (0..<20).map { _ in
            let item = course.next()
            course.played(harmony: item, share: 1)
            return learned.contains(Harmony.group(item))
        }
        #expect(turns.count { $0 } >= 10 && turns.contains(false), "\(turns)")
    }

    /// By hand: each chosen progression in each chosen key, and then from the first one on again. One that was not right comes once more at once.
    @Test func byHand() throws {
        let own = chosen(["I-V-vi-IV", "I-IV-V-I"], .close, [7, 8]), reader = own.reader
        own.hand.tries = { [hand = own.hand] number, _ in number == 1 ? [hand.stranger(number)] : [] }
        try own.until { $0.reader.answered >= 6 }
        let items = reader.passages.prefix(6).map { $0.item! }
        #expect(items[1] == items[2] && Set(items.prefix(5)).count == 4 && items[5] == items[0], "\(items)")
        #expect(own.player.clicks.isEmpty)
        reader.stop()
    }

    /// Only the position nearest to the chord before is right, in any octave of the hand; it is found all the same, and counts as not found at once.
    @Test func onlyTheNearestPosition() throws {
        let own = chosen(["I-V-vi-IV"]), reader = own.reader, passage = reader.passages[0], first = moments(passage)
        func keys(_ moment: Int, _ staff: Int) -> [Int] { passage.piece.notes.filter { $0.key > 0 && $0.start == first[moment] && $0.staff == staff }.map(\.key).sorted() }
        func play(_ keys: [Int]) { for key in keys { reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1) }; Clock.now += 0.5; reader.advance(to: Clock.now) }
        own.hand.due = .infinity
        own.hand.go(Clock.now + 1)
        for moment in first.indices {
            let hand = keys(moment, 0), low = keys(moment, 1)
            // The second chord with its lowest note an octave higher.
            play(moment == 1 ? low + Array(hand.dropFirst()) + [hand[0] + 12] : low + hand)
        }
        #expect(passage.isDone && passage.score.points == Double(passage.score.count - 1), "\(passage.score), \(passage.reasons.map(\.info))")
        #expect(passage.reasons.flatMap(\.info).filter { $0.contains("position nearest") }.count == 1)
        reader.stop()
    }

    /// "maybe for advanced levels where it's real music": with the left hand of a piece it has a beat.
    @Test func withTheLeftHandOfAPiece() throws {
        let bar = sheet([(1, "C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8")], title: "Mine"), left = try #require(Accompaniment(bar, bar: 0, id: "mine/0"))
        let own = chosen(["I-V-vi-IV"]) { $0.harmony.own = [left]; $0.harmony.chosenOwn = left.id }
        try own.until { $0.reader.answered >= 2 }
        #expect(!own.player.clicks.isEmpty && own.reader.passages[1].caption?.contains("60 quarter notes a minute") == true)
        own.reader.stop()
    }

    /// Switched off while one is open: the metronome is back, with a practice round first; and on again it is gone.
    @Test func switchedWhileItIsPlayed() throws {
        let own = try Sitting(.harmony, "{}"), reader = own.reader
        try own.until { $0.reader.answered >= 2 }
        var settings = own.settings
        settings.harmony.isFree = false
        reader.adopt(settings)
        own.hand.again()
        #expect(reader.passages[reader.playing].isPractice && reader.passages.last!.isFree == false)
        try own.until { !$0.player.clicks.isEmpty }
        settings.harmony.isFree = true
        reader.adopt(settings)
        own.hand.again()
        let ticks = own.player.clicks.count, answered = reader.answered
        try own.until { $0.reader.answered >= answered + 3 }
        #expect(own.player.clicks.count == ticks && reader.passages[reader.answered - 1].isSought)
        reader.stop()
    }

    /// A pause in the middle: what was found stays found. Skip brings another one.
    @Test func pausedAndSkipped() throws {
        let own = chosen(["I-V-vi-IV"], .close, [7, 8]), reader = own.reader, passage = reader.passages[0]
        try own.until { _ in passage.seeking?.next == 3 }
        reader.pause()
        Clock.now += 100
        reader.resume()
        #expect(passage.seeking?.next == 3 && reader.count == nil)
        reader.skip()
        own.hand.skipped()
        try own.until { $0.reader.answered >= 2 }
        #expect(reader.passages[1].item != passage.item && own.player.clicks.isEmpty)
        reader.stop()
    }

    /// One that the version before had begun today, at some tempo, does not come with the metronome.
    @Test func begunByTheVersionBefore() throws {
        var settings = Settings()
        settings.harmony.isFree = false
        let folder = scratch.appending(path: UUID().uuidString), before = session(.harmony, settings, in: folder)
        before.r.start(settings, waiting: false)
        before.hand.go(Clock.now + 100) { before.r.answered >= 3 }
        #expect(before.r.course.isPushing)
        before.r.stop(); before.r.course.flush()
        settings.harmony.isFree = true
        let (reader, player, _, hand) = session(.harmony, settings, in: folder)
        reader.start(settings, waiting: false)
        #expect(!reader.course.isPushing)
        hand.go(Clock.now + 60) { reader.answered >= 3 }
        #expect(reader.answered >= 3 && player.clicks.isEmpty)
        reader.stop()
    }

    /// Heard first, where that is set: the app plays it, then its chords are looked for.
    @Test func heardFirst() throws {
        let own = try Sitting(.harmony, #"{"listens":true}"#), reader = own.reader
        try own.until { $0.reader.answered >= 4 }
        #expect(own.player.performed.count >= 2 && own.player.clicks.isEmpty, "\(own.player.performed.count) played by the app, \(own.player.clicks.count) ticks")
        #expect(reader.passages.prefix(4).map { $0.tapping?.isHeard == true } == [true, false, true, false] && reader.passages[1].isSought && reader.passages[3].isSought)
        #expect(reader.passages[2].item != reader.passages[1].item)
        reader.stop()
    }

    /// "Once more" just before the next one sounds: the app is silent while the chords are looked for again, and plays the next one after that.
    @Test func onceMoreBeforeTheNextOneSounds() throws {
        let own = chosen(["I-V-vi-IV"], .close, [7, 2]) { $0.listens = true }, reader = own.reader
        try own.until { $0.reader.playing == 2 && $0.reader.passages[2].isScheduled }
        #expect(Clock.now < reader.passages[2].start)
        reader.pause()
        reader.onceMore(reader.passages[1])
        let repeated = reader.passages[2], next = reader.passages[3], sounded = own.player.performed.count
        own.hand.ease = 3
        reader.resume()
        try own.until { _ in repeated.isDone }
        #expect(repeated.isSought && next.tapping?.isHeard == true && own.player.performed.count == sounded)
        try own.until { $0.reader.answered >= 4 }
        #expect(own.player.performed.count == sounded + 1)
        #expect(try #require(own.player.performed.last?.at) >= repeated.end)
        reader.stop()
    }

    /// "Skip" and then "Pause": what was skipped is over, and it goes on with the next one, whatever is trained and whether the app plays it first.
    @Test(arguments: [(Subject.harmony, "{}"), (.harmony, #"{"listens":true}"#), (.byEar, "{}"), (.rhythm, "{}"), (.technique, "{}")]) func aPauseAfterASkip(_ subject: Subject, _ saved: String) throws {
        let own = try Sitting(subject, saved), reader = own.reader
        try own.until { $0.reader.passages[$0.reader.playing].isFree && $0.reader.passages[$0.reader.playing].isScheduled }
        reader.skip()
        own.hand.skipped()
        let next = reader.passages[reader.playing], number = reader.playing
        #expect(!next.isSkipped)
        reader.pause()
        #expect(reader.playing == number && reader.passages[reader.playing] === next)
        reader.resume()
        try own.until { $0.reader.answered > number + 1 || $0.reader.phase == .stopped }
        #expect(reader.answered > number + 1)
        reader.stop()
    }

    /// A style is a rhythm, and keeps its beat. Chosen by hand beside the same chords without one: those wait for their keys, the style is counted off, and then those come again.
    @Test func aStyleKeepsItsBeat() throws {
        let own = chosen(["I-IV-V-I"]) { ($0.harmony.rhythms, $0.harmony.practice, $0.listens) = (["country"], .off, false) }, reader = own.reader
        #expect(reader.passages[0].isSought && reader.passages[0].caption?.contains("in free tempo") == true)
        own.hand.go(Clock.now + 120) { reader.playing == 1 && reader.passages[1].isScheduled }
        let style = try #require(reader.passages.last)
        #expect(reader.playing == 1 && !style.isFree && style.caption?.contains("country") == true && style.caption?.contains("a minute") == true, "\(style.caption ?? "")")
        own.hand.go(Clock.now + 3600) { reader.passages.count > 2 && reader.passages.last!.isFree }
        #expect(reader.passages.last!.isSought && !own.player.clicks.isEmpty)
        reader.stop()
    }

    /// The same in Automatic practice: it is worked on its ladder, faster from round to round.
    @Test func aStyleInAutomaticPractice() throws {
        var settings = Settings()
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.rhythms, settings.harmony.keys, settings.harmony.practice, settings.listens) = (true, ["I-IV-V-I"], [], ["country"], [MusicKey(rawValue: 7)], .off, false)
        let own = Sitting(.harmony, with: settings), reader = own.reader
        own.hand.go(Clock.now + 300) { reader.playing == 2 }
        #expect(reader.passages.count > 2 && reader.passages.allSatisfy { !$0.isFree } && reader.passages[1].tempo > reader.passages[0].tempo, "\(reader.passages.map(\.tempo))")
        reader.stop()
    }

    /// Chords that wait for their keys have no tempo at which they could stop; a style has.
    @Test func noWallWithoutABeat() {
        var settings = Settings()
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.rhythms, settings.harmony.keys) = (true, ["I-IV-V-I"], [.close], ["country"], [MusicKey(rawValue: 7)])
        let course = Course(.harmony, settings, scratch.appending(path: UUID().uuidString))
        Speeds.shared = Speeds(isKept: false)
        for way in ["close", "country"] { Speeds.shared.stop(Wall(key: 0, tempo: 60, place: 2, hand: 2, day: course.today()), Course.id(harmony: "I-IV-V-I:\(way)")) }
        #expect(course.wallTurn?.id == Course.id(harmony: "I-IV-V-I:country"))
    }
}
