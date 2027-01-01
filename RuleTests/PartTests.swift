import Foundation
import Testing

/// "It should be possible to just manually restrict everything to a certain range in the keyboard settings as an additional option beyond the key count" (the user, 1 January 2027): on a piano and on a small
/// keyboard, from two octaves that begin anywhere down to a few keys.
@MainActor private func settings(_ keys: Int, _ low: Int, _ high: Int) -> Settings {
    var own = Settings()
    (own.keyCount, own.keyRange, own.mostKeys) = (keys, low...high, Room(keys: keys, only: low...high).keys)
    return own
}

nonisolated private let parts = [(88, 48, 72), (88, 53, 77), (88, 43, 67), (88, 36, 84), (88, 60, 76), (88, 60, 71), (25, 60, 84), (25, 50, 65), (88, 60, 64)]

@MainActor struct PartTests {
    init() { begin(); Room.moved = 0 }

    @Test func aPartIsSet() {
        let part = Room(keys: 88, only: 53...77)
        #expect(part.range == 53...77 && part.isPart && !part.isWhole && part.fits(65, 89) && !part.fits(60, 84))
        #expect(part.name == "the keys from F3 to F5" && Room(keys: 25).name == "25 keys")
        // A piano has no octave buttons: each note keeps its own octave, as far as it lies there.
        #expect(part.hasOctaves([60, 72]) && !part.hasOctaves([60, 80]) && !Room(keys: 25, only: 50...60).hasOctaves([55]))
        part.hear(90)
        #expect(Room.moved == 0)
    }

    /// Nothing is set, or all keys are: everything stays as it was.
    @Test(arguments: [25, 49, 88]) func allKeysAreNoPart(_ keys: Int) {
        let all = Room(keys: keys)
        #expect(Room(keys: keys, only: nil) == all && Room(keys: keys, only: all.range) == all && Room(keys: keys, only: 21...108) == all && Settings().room == .whole)
    }

    /// Any two keys can be set, also the same one.
    @Test func anyTwoKeys() {
        for low in 21...108 {
            for high in low...108 {
                for keys in [25, 88] {
                    let room = Room(keys: keys, only: low...high)
                    #expect(room.keys <= keys && room.range.contains(room.split(60)) && !room.places.isEmpty || !room.isPart)
                }
            }
        }
    }

    /// Each keyboard has its own, it is kept, and what was saved before the option was there is read as all keys.
    @Test func eachKeyboardHasItsOwn() throws {
        var small = Paired(id: "a", name: "SMK25Mini"), piano = Paired(id: "b", name: "CA701")
        piano.set(88, 48...72); small.set(25, 60...100)
        #expect(piano.room.range == 48...72 && small.only == 60...84 && small.room.range == 60...84)
        small.set(20, small.only)
        #expect(small.only == 60...79)
        #expect(try JSONDecoder().decode(Paired.self, from: JSONEncoder().encode(piano)) == piano)
        #expect(try JSONDecoder().decode(Paired.self, from: Data(#"{"id":"c","name":"CA701","keys":88}"#.utf8)).room == .whole)
        var own = Settings()
        own.adopt(piano, most: 25)
        #expect(own.room.range == 48...72)
        own.adopt(Paired(id: "d", name: "CA701"), most: 88)
        #expect(own.room == .whole)
    }

    /// What is not left out as too wide can be asked, and what has to be found stands and sounds between the two keys.
    @Test(arguments: parts) func everyQuestionLiesThere(_ keys: Int, _ low: Int, _ high: Int) throws {
        let own = settings(keys, low, high), room = own.room
        for (subject, quiz) in [(Subject.notes, own.heard), (.byEar, own.byEar), (.shift, own.shifted), (.theory, own.theory)] {
            // Whole tunes have a test of their own (RoomTests), and bars of real pieces are looked for when they come.
            for item in quiz.path where room.takes(item, of: subject) && Quiz.kind(item).map({ !$0.isWhole && $0.base != .hands }) == true {
                let every = quiz.keys(for: item, all: true)
                var question: Question?
                for _ in 0..<room.draws where question == nil {
                    let key = every.randomElement()!
                    let next = subject == .theory ? Question.theory(item, in: key, tempo: 90, most: 10) : subject == .shift ? .shifted(item, in: key, heard: Shift.other(than: key, among: every), tempo: 90, given: true, on: room)
                        : Question(item, in: key, tempo: 90, given: true)
                    if next?.fits(room) == true { question = next?.lying(on: room) }
                }
                let asked = try #require(question, "\(item) is never found on \(room.name)")
                if subject != .theory { try #require((asked.given + asked.answer).joined().allSatisfy { room.range.contains($0.key) }, "\(item): \(asked.notes) on \(room.name)") }
                if subject != .theory { try #require(Set(asked.notes).isSubset(of: asked.sounds.map(\.key)), "\(item): \(asked.notes) is not what sounds") }
                // Nor does anything else sound beyond them: chords that tell the key, chords over a bass, a bass below chords.
                if subject == .notes || subject == .byEar { try #require(asked.sounds.allSatisfy { room.range.contains($0.key) }, "\(item) sounds \(asked.sounds.map(\.key)) on \(room.name)") }
            }
        }
        // The chords that tell the key before a note have all twelve of an octave.
        #expect(room.takes("degree:major0", of: .notes) == (room.keys >= 12))
        #expect(own.notes.allSatisfy(room.range.contains) && own.noteItems.compactMap(Int.init).allSatisfy(room.range.contains))
    }

    /// Five answers in each training that asks, on the keys that are left: all right. Where nothing fits it says so and does not begin.
    @Test(arguments: [Subject.notes, .byEar, .shift, .chords, .theory], parts) func answeredThere(_ subject: Subject, _ part: (keys: Int, low: Int, high: Int)) async {
        let own = settings(part.keys, part.low, part.high), statistics = Statistics(scratch.appending(path: UUID().uuidString)), course = Course(subject, own, scratch.appending(path: UUID().uuidString)), player = Player()
        guard !course.isEmpty else { #expect(course.lacksKeys && own.room.keys < 12); return }
        let engine: any Asking = switch subject {
        case .chords: ChordTrainer(player, statistics, course)
        case .theory, .shift: Asker(player, statistics, course)
        default: EarTrainer(player, statistics, course)
        }
        engine.enter(); engine.start(own)
        for number in 1...5 {
            await go(60) { engine.takesAnswer }
            let asked = engine.stands ?? "nothing is asked"
            #expect(await engine.answer(statistics, on: own.room), "\(number): \(asked) on \(own.room.name)")
        }
        engine.stop()
    }

    /// Every line to copy and all bars to answer, in every key: between the two keys, and with no wider leap than the octave that a line of two tones has on a piano, too.
    @Test(arguments: parts) func everyLineLiesThere(_ keys: Int, _ low: Int, _ high: Int) throws {
        var own = settings(keys, low, high)
        (own.solo.progressions, own.solo.ways) = (Set(Progression.all.map(\.id)), Set(SoloWay.allCases))
        let room = own.room
        guard SoloExercise.lies(on: room) else { #expect(room.keys < 12); return }
        for (number, item) in own.solo.list.enumerated() where Songs.split(item) == nil {
            let piece = try #require(Solo.split(item)), key = try #require(Harmony.key(item))
            var exercise = SoloExercise(piece.progression, piece.way, in: key, turn: number, plan: .init(), on: room)
            exercise.lie(on: room)
            let line = exercise.line.map(\.key), all = line + exercise.phrases.map(\.key)
            try #require(!all.isEmpty && all.allSatisfy { $0 >= low && $0 <= high }, "\(piece.progression.id) \(piece.way) in \(key.name): \(all)")
            if room.keys >= 24 { try #require(zip(line, line.dropFirst()).allSatisfy { abs($0 - $1) <= 12 }, "\(piece.progression.id) \(piece.way) in \(key.name) leaps: \(line)") }
        }
    }

    /// What is answered in words takes no keys. The root that comes next, or the next notes of a pattern, is played: an octave has each of them, and with less they wait.
    @Test(arguments: [(1, false), (11, false), (12, true)]) func chainsAndPatternsInRealPieces(_ keys: Int, _ isPlayed: Bool) {
        let room = Room(keys: 88, only: 60...59 + keys)
        #expect(["chain:fifths", "modal:dorian", "long:sonata:coda"].allSatisfy { room.takes($0, of: .theory) })
        #expect(room.takes("carry:fifths", of: .theory) == isPlayed)
    }
}

/// The trainings with music between the two keys.
@MainActor struct PartPlayedTests {
    init() { begin(); Room.moved = 0 }

    /// A minute of each by the automatic mode: every key that has to be struck lies there, and it is right. Where nothing fits it says so.
    @Test(arguments: [Subject.rhythm, .technique, .harmony, .leads, .transposing, .keys], [(88, 48, 72), (88, 53, 77), (88, 36, 84), (88, 60, 76), (25, 60, 84), (88, 60, 64)])
    func playedThere(_ subject: Subject, _ part: (keys: Int, low: Int, high: Int)) async throws {
        let own = settings(part.keys, part.low, part.high), (reader, _, _, hand) = session(subject, own)
        if subject == .leads, !LeadBook.isThere || subject == .keys && Library.shared.extracts.isEmpty { return }
        hand.change = { number, tick, _, hit in
            let passage = reader.passages[number]
            return [isShort(passage, hit.key - passage.lift, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
        }
        // For a rhythm alone each hand takes a key at its end of the part.
        hand.tap = { $0 < 60 ? part.low : part.high }
        reader.start(own, waiting: false)
        guard reader.phase == .playing else {
            #expect(reader.course.lacksKeys || reader.report?.contains("the keys from") == true, "\(subject) says nothing: \(reader.report ?? "")")
            #expect(own.room.keys < 24, "\(subject) does not begin on \(own.room.name): \(reader.report ?? "")")
            return
        }
        hand.go(Clock.now + 60)
        #expect(!hand.struck.isEmpty && hand.struck.allSatisfy { $0 >= part.low && $0 <= part.high }, "\(hand.struck.sorted()) on \(own.room.name)")
        #expect(try #require(reader.accuracy) == 1, "\(reader.accuracy ?? 0) on \(own.room.name)")
        reader.stop()
    }
}
