import Foundation
import Testing

/// What the player leaves or takes once more: "I don't know", "Skip" and "Once more" in a pause, a training that is skipped, and what is played though it rests today.
@MainActor struct LeftOutTests {
    init() { begin() }

    private static let known = #"{"showNew":false,"heard":{"showNew":false},"byEar":{"showNew":false}}"#
    private static let questions: [Subject] = [.notes, .chords, .theory]

    /// Neither right nor wrong is said, and the next question comes.
    private func leave(_ subject: Subject, _ how: (any Asking) -> Void, counts: Int) async throws {
        let day = Rounds([subject], try Settings(saved: Data(Self.known.utf8)))
        day.practice.start(); day.begin()
        let own = try #require(day.engine as? any Asking)
        for number in 1...2 {
            await go(20) { day.isOpen }
            #expect(day.isOpen && !day.isCheckUp)
            how(own)
            // The answer stands there first; what is skipped gives its place at once.
            #expect(!day.isOpen || counts == 0)
            #expect((own.score.right, own.score.answers) == (0, number * counts))
            switch own {
            case let own as EarTrainer: #expect(!own.notes.incorrect)
            case let own as ChordTrainer: #expect(own.correct == nil)
            case let own as Asker: #expect(!own.incorrect)
            default: Issue.record("no trainer for it")
            }
        }
        await go(20) { day.isOpen }
        #expect(day.isOpen)
        own.stop()
    }

    /// "I don't know" is one miss, and the next question comes.
    @Test(arguments: questions) func notKnownIsOneMiss(_ subject: Subject) async throws {
        try await leave(subject, { ($0 as? EarTrainer)?.notes.pass(); ($0 as? ChordTrainer)?.pass(); ($0 as? Asker)?.pass() }, counts: 1)
    }

    /// "Skip" leaves the question, and nothing of it counts.
    @Test(arguments: questions) func aSkippedQuestionCountsNothing(_ subject: Subject) async throws {
        try await leave(subject, { ($0 as? EarTrainer)?.notes.skip(); ($0 as? ChordTrainer)?.skip(); ($0 as? Asker)?.skip() }, counts: 0)
    }

    /// Without practice rounds, and a progression with several chords: one chord alone is over with its first stroke.
    private static let long = #"{"rhythm":{"practice":"Off"},"autoHarmony":false,"harmony":{"progressions":["I-V-vi-IV"]}}"#

    /// In a pause of sheet music "Once more" begins what is at hand anew, and "Skip" goes on to another one; both wait for the player, and nothing counts.
    @Test(arguments: [Subject.keys, .rhythm, .technique, .harmony]) func onceMoreAndSkip(_ subject: Subject) throws {
        guard subject != .keys || Bank.isThere else { return }
        let own = try Sitting(subject, Self.long), reader = own.reader
        func pause() throws {
            // One chord by its lowest note has no second one.
            try own.until { let own = $0.reader.passages[$0.reader.playing]; return $0.reader.phase == .playing && own.heard.count >= min(2, own.piece.notes.count) }
            reader.pause()
            #expect(reader.phase == .paused)
        }
        try pause()
        let first = reader.passages[reader.playing]
        #expect(reader.canRepeat(first))
        reader.onceMore(first)
        #expect(reader.phase == .ready && reader.from == 0)
        #expect(reader.passages[reader.playing].id == first.id)
        own.hand.again()
        reader.resume()
        try pause()
        #expect(reader.passages[reader.playing].id == first.id)
        let left = reader.passages[reader.playing]
        reader.skip()
        own.hand.skipped()
        #expect(reader.phase == .ready && reader.passages[reader.playing] !== left && left.isSkipped)
        #expect(reader.accuracy == nil, "\(reader.passages.prefix(reader.playing + 1).map { "\($0.id) \($0.piece.notes.count) notes, right \($0.score)" })")
        own.hand.again()
        reader.resume()
        try own.until { $0.reader.phase == .playing && !$0.reader.passages[$0.reader.playing].heard.isEmpty }
        reader.stop()
    }

    /// What was played for the most part counts no more either once it begins anew or is skipped: a short rhythm showed its 100 % on.
    @Test(arguments: [Subject.keys, .rhythm, .technique, .harmony]) func countsNoMore(_ subject: Subject) throws {
        guard subject != .keys || Bank.isThere else { return }
        let own = try Sitting(subject, Self.long), reader = own.reader
        func pause() throws {
            try own.until { $0.reader.phase == .playing && ($0.reader.passages[$0.reader.playing].isPlayed || $0.reader.passages[$0.reader.playing].seeking?.next ?? 0 > 5) && (subject != .rhythm || $0.reader.accuracy != nil) }
            reader.pause()
        }
        try pause()
        reader.onceMore(reader.passages[reader.playing])
        own.hand.again()
        reader.resume()
        #expect(reader.phase == .playing && reader.accuracy == nil)
        try pause()
        reader.skip()
        #expect(reader.accuracy == nil)
        reader.stop()
    }

    /// The same in Improvisation: the key at hand from its beginning, then another one.
    @Test func onceMoreAndSkipInImprovisation() async throws {
        let own = try Soloing("tones", "I-V-vi-IV"), solo = own.solo
        solo.toggle()
        await own.until { $0.stage == .copy && $0.solo.beat > 4 }
        solo.toggle()
        let first = try #require(solo.exercise)
        // By itself it would go on with the bar in which it was paused.
        #expect(solo.phase == .ready && solo.from == 4)
        #expect(solo.repeated?.key == first.key)
        solo.onceMore()
        #expect(solo.phase == .ready && solo.from == first.first && solo.exercise?.key == first.key)
        solo.toggle()
        await own.until { $0.stage == .copy }
        solo.toggle()
        solo.skip()
        #expect(solo.phase == .ready && solo.from == solo.exercise?.first)
        #expect(solo.exercise?.key != first.key)
        #expect(solo.accuracy == nil)
        solo.toggle()
        #expect(solo.phase == .playing)
        solo.stop()
    }

    /// "Skip the check-up": the training begins without the rest of it, in the same session.
    @Test func aSkippedCheckUpIsOver() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let day = Rounds([.theory]), course = try #require(day.courses[.theory])
        day.practice.start(); day.begin()
        #expect(course.awaitsPlacement)
        await day.answer()
        day.engine.stop()
        day.practice.finish(share: nil)
        #expect(!course.awaitsPlacement)
        let block = try #require(day.practice.block)
        #expect((day.practice.stage, block.kind, block.subject) == (.card, .area, .theory))
        day.begin()
        await go(20) { day.isOpen }
        #expect(day.isOpen && !day.isCheckUp)
        day.engine.stop()
    }

    /// "Next training" before the least time: the area keeps its turn, and the next session begins with it.
    @Test func aSkippedTrainingKeepsItsTurn() async throws {
        let home = scratch.appending(path: UUID().uuidString), subjects: [Subject] = [.theory, .rhythm, .chords], day = Rounds(subjects, in: home)
        day.practice.start()
        let first = try #require(day.practice.block)
        day.begin()
        await go(5)
        day.engine.stop()
        day.practice.finish(share: nil)
        #expect(day.practice.stage == .card && day.practice.block?.subject != first.subject)
        day.practice.end()
        day.courses.values.forEach { $0.flush() }
        let next = Rounds(subjects, in: home)
        next.practice.start()
        #expect(next.practice.block?.subject == first.subject && next.practice.block?.part == first.part)
    }

    /// "Play it anyway": what had its turn today begins only so, and leaves the speeds and the next day as they were.
    @Test func playedThoughItRests() throws {
        var settings = try Settings(saved: Data(#"{"autoTechnique":false,"gap":4,"gapSame":4,"push":{"again":1},"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":100,"pushes":true,"keys":[7],"drill":{"figure":2,"octaves":1}}}"#.utf8))
        // The hand here strikes every key alike.
        settings.options.dynamics = .no
        let home = scratch.appending(path: UUID().uuidString), day = Speeds.shared.today
        /// Right up to a tempo.
        func play(_ most: Int, anyway: Bool) -> Bool {
            let (reader, _, _, hand) = session(.technique, settings, in: home)
            hand.change = { number, _, _, hit in reader.passages[number].tempo > most ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : [hit] }
            reader.start(settings, waiting: false, anyway: anyway)
            guard reader.phase == .playing else { return false }
            hand.go(Clock.now + 6000) { reader.phase == .stopped }
            #expect(reader.phase == .stopped && reader.answered > 0)
            return true
        }
        func kept() -> String {
            Speeds.shared.today = { day() + 1 }; defer { Speeds.shared.today = day }
            let next = Speeds.shared.climbs.map { name, climb in "\(name) \(Speeds.shared.climb(String(name.dropLast("\(climb.key)".count + 1)), [climb.key], start: 60, settings.push)?.tempo ?? 0)" }
            return "\(next.sorted()) \(Speeds.shared.last) \(Speeds.shared.records)"
        }
        #expect(play(110, anyway: false))
        #expect(!play(110, anyway: false))
        let before = kept()
        #expect(!Speeds.shared.last.isEmpty)
        for most in [400, 0] {
            #expect(play(most, anyway: true))
            #expect(kept() == before)
        }
        #expect(!play(400, anyway: false))
    }
}
