import Foundation
import Testing

/// What is heard and played back: what a row of notes, a bass line or a progression brought can be read, and by ear only the count-off ticks.
@MainActor struct HeardRowTests {
    init() { begin() }

    nonisolated private static let rows = [("mode", "mode:major"), ("bass", "bass:ii7-V7-Imaj7*2"), ("progression", "progression:I-V-vi-IV"), ("voices", "voices:5")]

    private func trainer(_ kind: String, _ item: String, _ more: String, besides: String = "") throws -> (own: EarTrainer, player: Player, hand: Hand) {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["\#(kind)"],"chosen":["\#(item)"],"tempo":120\#(more)}\#(besides)}"#.utf8)), (reader, player, statistics, _) = session(.notes, settings)
        let own = EarTrainer(player, statistics, reader.course)
        own.enter(); own.start(settings)
        return (own, player, Hand(own.rows, statistics))
    }

    // MARK: What it brought

    /// The last note is played: the row and what it brought stand there for as long as is set between two questions, and only then the next one is asked.
    @Test(arguments: rows, [0.5, 1, 2.5]) func theResultStaysUntilTheNextQuestion(_ row: (String, String), _ spacing: Double) async throws {
        let (own, _, hand) = try trainer(row.0, row.1, #","spacing":\#(spacing)"#)
        await go(10) { own.takesAnswer }
        let asked = try #require(own.rows.passages.first)
        hand.go(Clock.now + 200) { own.rows.phase == .stopped }
        try #require(own.rows.phase == .stopped)
        let over = Clock.now
        await go(spacing - 0.05)
        #expect(own.part == .rows && own.rows.passages.first === asked)
        #expect(own.rows.report?.contains("100% right") == true, "\(own.rows.report ?? "nothing")")
        await go(20) { own.rows.phase == .playing }
        #expect(own.rows.passages.first !== asked && Clock.now - over < spacing + 1, "\(Clock.now - over) s")
        // It can still be read while the next one is asked.
        #expect(own.rows.report?.contains("100% right") == true, "\(own.rows.report ?? "nothing")")
        own.stop()
    }

    /// One that was left brought nothing: the next one is asked at once.
    @Test func afterASkipTheNextOneComesAtOnce() async throws {
        let (own, _, _) = try trainer("bass", "bass:ii7-V7-Imaj7*2", #","spacing":2.5"#)
        await go(10) { own.takesAnswer }
        let asked = try #require(own.rows.passages.first), left = Clock.now
        own.rows.skip()
        await go(20) { own.rows.phase == .playing && own.rows.passages.first !== asked }
        #expect(own.rows.passages.first !== asked && Clock.now - left < 1, "\(Clock.now - left) s")
        own.stop()
    }

    // MARK: The metronome

    /// The ticks between the first note and the end of what the app plays and of what the player plays, and all others.
    private func ticks(_ reader: SightReader, _ player: Player) -> (inside: Int, before: Int) {
        let spans = reader.passages[...reader.playing].filter { !$0.isFree && $0.isScheduled }.map { ($0.start + 0.05)..<($0.end - 0.05) }, inside = player.clicks.filter { tick in spans.contains { $0.contains(tick.at) } }.count
        return (inside, player.clicks.count - inside)
    }

    nonisolated private static let heard = [
        (Subject.byEar, #""autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:3"],"tempo":90,"isFree":false}"#), (.byEar, #""autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:8"],"tempo":120,"isFree":false}"#),
        (.rhythm, #""autoRhythm":false,"rhythm":{"kind":"Echo","practice":"Off"}"#)]

    /// Nobody set it: the count-off gives the tempo, and nothing ticks while a melody or a rhythm is heard or played back.
    @Test(arguments: heard) func onlyTheCountOffTicks(_ subject: Subject, _ saved: String) throws {
        let own = try Sitting(subject, "{\(saved)}"), reader = own.reader
        own.hand.go(Clock.now + 200) { reader.answered >= 4 }
        try #require(reader.answered >= 4 && reader.takesTurns)
        let ticks = ticks(reader, own.player)
        #expect(ticks.inside == 0 && ticks.before > 0, "\(ticks)")
        reader.stop()
    }

    /// The same for what has a beat in Notes and chords by ear.
    @Test(arguments: rows) func onlyTheCountOffTicksInARow(_ kind: String, _ item: String) async throws {
        let (own, player, hand) = try trainer(kind, item, #","isFree":false"#)
        await go(10) { own.takesAnswer }
        hand.go(Clock.now + 200) { own.rows.phase == .stopped }
        let ticks = ticks(own.rows, player)
        #expect(own.score.answers == 1 && ticks.inside == 0 && ticks.before > 0, "\(ticks)")
        own.stop()
    }

    /// Switched on, it ticks under what is heard and what is played.
    @Test(arguments: heard) func switchedOnItTicksAllTheTime(_ subject: Subject, _ saved: String) throws {
        let own = try Sitting(subject, #"{"earMetronome":true,\#(saved)}"#), reader = own.reader
        own.hand.go(Clock.now + 200) { reader.answered >= 2 }
        for passage in reader.passages[..<2] { #expect(own.player.clicks.contains { $0.at > passage.start + 0.05 && $0.at < passage.end - 0.05 }, "\(passage.tapping?.isHeard == true ? "heard" : "played")") }
        reader.stop()
    }

    /// Whoever had the version before it was a switch of its own, with the metronome of reading on or off: by ear it is off, and the other one stays as it was.
    @Test(arguments: [true, false]) func inSettingsOfAVersionBefore(_ reads: Bool) throws {
        let old = try Settings(saved: Data(#"{"metronome":\#(reads),"byEar":{"tempo":70}}"#.utf8))
        #expect(!old.earMetronome && old.metronome == reads)
        var own = old
        own.earMetronome = true
        #expect(try Settings(saved: JSONEncoder().encode(own)).earMetronome)
    }

    /// Improvisation: the line to copy is heard over bass and chords, without a tick after the count-off.
    @Test(arguments: ["few", "tones"]) func aLineToCopy(_ way: String) async throws {
        let own = try Soloing(way, "I-V-vi-IV")
        own.solo.toggle()
        await own.until { !$0.player.performed.isEmpty }
        let exercise = try #require(own.solo.exercise), from = try #require(own.player.performed.first?.at), beat = 60 / Double(own.solo.tempo), line = from + exercise.lead * beat
        await own.until { $0.solo.beat > 4 }
        #expect(own.player.clicks.contains { $0.at < line } && own.player.clicks.allSatisfy { $0.at < line - 0.01 }, "\(own.player.clicks.map { ($0.at - line) / beat })")
        own.solo.stop()
    }
}
