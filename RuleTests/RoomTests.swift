import Foundation
import Testing

/// Keyboards of every size: nothing asks for a key that is not there, what is played on the keys that are there counts, and what does not fit waits.
@MainActor struct RoomTests {
    init() { begin(); Room.moved = 0 }

    nonisolated static let sizes = [25, 32, 37, 49, 61, 76]
    private func settings(_ keys: Int, _ change: (inout Settings) -> Void = { _ in }) -> Settings {
        var own = Settings()
        (own.keyCount, own.mostKeys) = (keys, 88)
        change(&own)
        return own
    }

    /// From C to C two octaves lie on 25 keys, from D to D they do not, whichever button is pressed; three octaves need 37.
    @Test func whatLies() {
        let small = Room(keys: 25)
        #expect(small.range == 48...72 && small.fits(48, 72) && small.fits(60, 84) && small.fits(24, 48))
        #expect(!small.fits(50, 74) && small.fits(50, 72) && !small.fits(48, 73))
        #expect(!small.fits(48, 84) && Room(keys: 37).fits(48, 84) && !Room(keys: 32).fits(48, 84))
        #expect(small.lacks([48, 84]) == 37 && small.lacks([50, 74]) == 27 && small.lacks([60, 72]) == nil)
        #expect(Room.whole.fits(21, 108) && Room(keys: 61).range == 36...96 && Room(keys: 76).range.contains(28) && Room(keys: 49).range == 36...84)
        for keys in Paired.sizes { #expect(Room(keys: keys).range.count == keys, "\(keys)") }
    }

    /// A button moves the keys by octaves: what is struck tells, and all goes on from there.
    @Test func theButtons() {
        let small = Room(keys: 25)
        #expect(small.lift(60, 72) == 0 && small.lift(72, 84) == -12 && small.lift(36, 55) == 12)
        small.hear(80)
        #expect(Room.moved == 12 && small.lift(72, 84) == 0 && small.lift(60, 72) == 0 && small.lift(48, 72) == 12)
        small.hear(50)
        #expect(Room.moved == 0)
        Room.whole.hear(100)
        #expect(Room.moved == 0)
    }

    /// Two minutes of each training with music, by the automatic mode: every key that has to be struck is there, and played there it is right.
    @Test(arguments: [Subject.rhythm, .technique, .harmony, .leads, .transposing, .keys], sizes + [88])
    func playedOnItsKeys(_ subject: Subject, _ keys: Int) async throws {
        let settings = settings(keys), (reader, _, _, hand) = session(subject, settings), room = settings.room
        if subject == .leads, !LeadBook.isThere || subject == .keys && Library.shared.extracts.isEmpty { return }
        var struck: Set<Int> = []
        hand.change = { _, _, _, hit in struck.insert(hit.key); return [hit] }
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing, "\(subject) does not begin on \(keys) keys: \(reader.report ?? "")")
        hand.go(Clock.now + 120)
        #expect(reader.playing > 1)
        #expect(struck.allSatisfy(room.range.contains), "\(struck.sorted()) on \(room.range)")
        for passage in reader.passages { #expect(passage.fits(room), "\(passage.id)") }
        let wrong = reader.passages.filter { !$0.extras.isEmpty || $0.marks.contains { $0 == .wrong || $0 == .off } }
        #expect(try #require(reader.accuracy) == 1, "\(reader.accuracy ?? 0): \(wrong.prefix(2).map { "\($0.id) lift \($0.lift) shift \($0.shift) extras \($0.extras.count): \(row($0))" })")
        reader.stop()
    }

    /// The questions of all kinds, by ear and of Theory, in keys in which they lie there.
    @Test(arguments: sizes) func questions(_ keys: Int) {
        let settings = settings(keys), room = settings.room, every = MusicKey.major.union(MusicKey.minor).sorted { $0.rawValue < $1.rawValue }
        for (own, items) in [(settings.heard, settings.heard.path), (settings.byEar, settings.byEar.path)] {
            for item in items { #expect(own.keys(for: item, all: true).contains { key in (0..<8).contains { _ in Question(item, in: key, tempo: 90, given: true)?.fits(room) == true } }, "\(item) on \(keys) keys") }
        }
        for item in settings.theory.path { #expect(every.contains { Question.theory(item, in: $0, tempo: 90, most: 10)?.fits(room) == true }, "\(item) on \(keys) keys") }
        #expect(settings.noteItems.allSatisfy { room.range.contains(Int($0)!) } && !settings.noteItems.isEmpty)
    }

    /// A question asks in a key in which it lies on 25 keys, and any octave is right.
    @Test func askedOnFewKeys() async throws {
        let own = settings(25), course = Course(.theory, own, scratch.appending(path: UUID().uuidString)), asker = Asker(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        asker.enter(); asker.start(own)
        for number in 0..<12 {
            await go(20) { asker.phase == .answering }
            let question = try #require(asker.question, "no question \(number + 1)")
            #expect(question.fits(own.room), "\(question.item)")
            asker.skip()
        }
        asker.stop()
    }

    /// Three octaves go to a keyboard with 37 keys and not to one with 25; more waits for more.
    @Test func whatWaits() {
        func items(_ keys: Int) -> Set<String> { Set(Course(.technique, settings(keys), scratch.appending(path: UUID().uuidString)).path) }
        let sets = [25, 32, 37, 49, 61, 88].map(items)
        for (small, large) in zip(sets, sets.dropFirst()) { #expect(small.isSubset(of: large) && small.count < large.count) }
        #expect(sets.last!.count == Settings().technique.items.count)
        // Both hands an octave apart over one octave: from C on it goes over 25 keys, from D on over 27.
        let c = "major:run:\(7)", d = "major:run:\(9)"
        #expect(sets[0].contains(c) && !sets[0].contains(d) && sets[2].contains(d))
        // What the table says holds for the notes.
        for item in sets[0] {
            let (group, key) = Drill.split(item)!, keys = Drill(group)!.fitted(in: key, Room(keys: 25)).hands(in: key).joined().joined().map(\.key)
            if Drill(group)!.form != .reach { #expect(Room(keys: 25).fits(keys), "\(item)") }
        }
    }

    /// On 37 keys each progression lies with each way to play it; on 25 what does not is left out once it is known.
    @Test func progressions() async throws {
        let items = Settings().harmony.items()
        for item in items.shuffled().prefix(400) { #expect(Voiced.isLying(item, Room(keys: 37)), "\(item)") }
        let small = Room(keys: 25)
        await withCheckedContinuation { done in Voiced.measure(items, on: small) { done.resume() } }
        let left = items.filter { Voiced.lies($0, on: small) }
        #expect(left.count > items.count / 2 && left.count < items.count)
        #expect(left.shuffled().prefix(100).allSatisfy { Voiced.isLying($0, small) })
    }

    /// A day on the small keyboard takes nothing from the piano: not its levels, not what is known, and its check-up waits.
    @Test func thePianoKeepsItsOwn() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let folder = scratch.appending(path: UUID().uuidString), piano = settings(88), small = settings(25), course = Course(.technique, piano, folder)
        #expect(course.awaitsPlacement)
        course.adopt(small)
        #expect(!course.awaitsPlacement && !course.isPlacing && course.waitsForKeys)
        course.begin([])
        #expect(!course.isPlacing)
        course.adopt(piano)
        #expect(course.awaitsPlacement && course.path.count == piano.technique.items.count)
        // A small one alone has nothing to wait for.
        var only = small
        only.mostKeys = 25
        course.adopt(only)
        #expect(!course.waitsForKeys && course.awaitsPlacement)
    }

    /// Reading on 25 keys brings music far below the reader's level: right, it takes nothing away.
    @Test func theLevelStays() {
        let course = Course(.keys, settings(88), scratch.appending(path: UUID().uuidString)), item = course.path[0]
        for number in 0..<30 { course.played(extract: "a\(number)", style: "x", level: 7, item, share: 0.86, staves: [1, 1], alone: false) }
        let level = course.level("x")
        #expect(level > 4)
        course.adopt(settings(25))
        for number in 0..<10 { course.played(extract: "b\(number)", style: "x", level: 1, item, share: 1, staves: [1, 1], alone: false) }
        #expect(course.level("x") == level)
        course.adopt(settings(88))
        #expect(course.level("x") == level)
    }
}
