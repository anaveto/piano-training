import Foundation
import Testing

/// Chords, intervals and lines by ear: what is asked, what an answer is worth, and what is said of it.
@MainActor struct ByEarTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    private func trainer(_ heard: String) throws -> (own: EarTrainer, settings: Settings) {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":false,"heard":{\#(heard)}}"#.utf8))
        return (EarTrainer(player, statistics, Course(.notes, settings, folder)), settings)
    }

    /// Wrong at first, then right: it counts as wrong, and at the end its name stands there with the note at the bottom.
    @Test func aChordWithAnotherLowestNote() async throws {
        let (own, settings) = try trainer(#""kinds":["chord"],"chosen":["chord:m7:2"],"spacing":2.5"#)
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        let question = try #require(own.short.question)
        #expect(own.part == .short && question.item == "chord:m7:2" && question.turned)
        await own.answer(statistics, right: false)
        #expect(own.short.incorrect && (own.score.right, own.score.answers) == (0, 1))
        await own.answer(statistics)
        #expect(own.short.phase == .shown && (own.score.right, own.score.answers) == (0, 1))
        #expect(question.says.wholeMatch(of: try Regex("[A-G].?m7/[A-G].?")) != nil, "\(question.says)")
        #expect(Quiz.name(question.item) == "m7 chord, second inversion")
        #expect(Subject.notes.ranked(statistics.session(.notes)).map(\.name) == ["m7 chord, second inversion"])
        own.stop()
    }

    /// What has no beat is asked and answered at once; what it was is said at the end.
    @Test(arguments: [("degree", #""degree:major4","degree:minor3""#, ".*3 in .*: .*"), ("interval", #""interval:t9","interval:d3""#, "M(ajor|inor) (sixth together|third down): .* – .*"), ("side", #""side:4""#, "(Higher|Lower|The same): .*")])
    func askedWithoutABeat(_ kind: String, _ items: String, _ says: String) async throws {
        let (own, settings) = try trainer(#""kinds":["\#(kind)"],"chosen":[\#(items)],"spacing":1"#)
        own.enter(); own.start(settings)
        for number in 1...6 {
            await go(10) { own.takesAnswer }
            let question = try #require(own.short.question)
            #expect(own.part == .short && question.kind.rawValue == kind && items.contains(question.item))
            await own.answer(statistics)
            #expect(own.short.phase == .shown && own.score.right == number && own.score.answers == number, "\(question.says)")
            #expect(question.says.wholeMatch(of: try Regex(says)) != nil, "\(question.says)")
        }
        own.stop()
    }

    /// Free tempo is off: what has a beat is heard, counted off and played in the same beat.
    @Test(arguments: [("progression", "progression:I-V-vi-IV", "Progression in .*", "Four chords: .* – .* – .*m – .*"), ("bass", "bass:ii7-V7-Imaj7*2", "Bass line in .*", ".*m7 – .*7 – .*maj7"),
                      ("voices", "voices:5", "Two voices in .*", ".*[+].*"), ("progression", "progression:I-IV-V-I-vi-II7-V*2", "Progression in .*", ".* – .*")])
    func askedWithABeat(_ kind: String, _ item: String, _ title: String, _ says: String) async throws {
        let (own, settings) = try trainer(#""kinds":["\#(kind)"],"chosen":["\#(item)"],"tempo":120,"spacing":1,"isFree":false"#)
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        #expect(own.part == .rows && own.hasBeat)
        let caption = try #require(own.rows.passages.first?.caption)
        #expect(caption.wholeMatch(of: try Regex("(?s)" + title)) != nil, "\(caption)")
        let turns = played(own.rows) { own.part != .rows }
        #expect(turns.first == .listen && turns.last(where: { $0 != nil }) == .play)
        #expect(turns.contains { if case .soon(1...9) = $0 { true } else { false } })
        #expect((own.score.right, own.score.answers) == (1, 1))
        let report = try #require(own.rows.report)
        #expect(report.wholeMatch(of: try Regex(says + " · 100% right.*")) != nil, "\(report)")
        own.stop()
    }

    /// The page is left right after the last key of the answer, before anything else stands there: the app went down (35.14).
    @Test(arguments: [0, 0.2, 1]) func leftRightAfterTheAnswer(_ seconds: Double) async throws {
        let (own, settings) = try trainer(#""kinds":["progression"],"chosen":["progression:I-V-vi-IV"],"tempo":120,"spacing":1"#)
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        #expect(own.part == .rows && !own.hasBeat)
        _ = played(own.rows) { own.score.answers == 1 }
        #expect(own.score.answers == 1)
        await go(seconds)
        own.stop()
        #expect(own.score.answers == 1 && own.rows.phase != .playing)
    }

    /// Its tempo is changed in the settings while it stands open: the same question comes once more, at the new tempo.
    @Test func anotherTempoInTheMiddle() async throws {
        var (own, settings) = try trainer(#""kinds":["progression"],"chosen":["progression:I-V-vi-IV"],"tempo":120,"spacing":1"#)
        own.enter(); own.start(settings)
        await go(10) { own.takesAnswer }
        let first = try #require(own.rows.passages.first)
        await go(3); own.stop()
        settings.heard.tempo = 60
        own.adopt(settings); own.start(settings)
        let second = try #require(own.rows.passages.first)
        #expect(own.part == .rows && own.rows.phase == .playing)
        #expect((first.tempo, second.tempo) == (120, 60) && second.id == first.id && second.piece.notes.map(\.key) == first.piece.notes.map(\.key))
        own.stop()
    }

    /// A melody of Playing by ear with free tempo off: heard at once, counted off, played.
    @Test func aMelody() throws {
        let settings = try Settings(saved: Data(#"{"autoByEar":false,"byEar":{"kinds":["melody"],"chosen":["melody:6"],"tempo":120,"isFree":false}}"#.utf8)), reader = SightReader(player, statistics, Course(.byEar, settings, folder))
        reader.enter(); reader.start(settings, waiting: true)
        #expect(reader.phase == .ready && reader.turn == nil)
        reader.resume()
        let caption = try #require(reader.passages.first?.caption)
        #expect(caption.hasPrefix("Melody in "), "\(caption)")
        let turns = played(reader) { reader.report != nil }
        #expect(turns.compactMap(\.self).first == .listen && turns.contains(.play), "\(turns)")
        #expect(turns.contains { if case .soon(1...9) = $0 { true } else { false } })
        #expect(reader.report?.contains("100% right") == true, "\(reader.report ?? "")")
        #expect((reader.score.right, reader.score.answers) == (1, 1))
        reader.pause()
    }

    /// By itself: single notes and the others come in turns, first whether the second note is higher or lower, and all that is right counts.
    @Test func notesAndTheOthersInTurns() async throws {
        let settings = Settings(), course = Course(.notes, settings, folder), own = EarTrainer(player, statistics, course)
        own.enter(); own.start(settings)
        #expect(course.standing.contains(" notes, 0 of ") && course.standing.hasSuffix(" others"), "\(course.standing)")
        var kinds: [String] = []
        for _ in 0..<40 {
            await go(20) { own.takesAnswer }
            kinds.append(own.part == .notes ? "note" : own.part == .short ? own.short.question?.kind.rawValue ?? "nothing" : "row")
            await own.answer(statistics)
        }
        #expect(kinds.contains("note") && kinds.first { !["note", "row"].contains($0) } == "side", "\(kinds)")
        #expect(own.score.answers > 5 && own.score.right == own.score.answers)
        #expect(course.items(.known).isEmpty)
        own.stop()
    }

    /// Plays all as written until something is so, and tells whose turn it was.
    private func played(_ reader: SightReader, until isDone: () -> Bool) -> [Turn?] {
        var turns: [Turn?] = []
        Hand(reader, statistics).go(Clock.now + 200) {
            if turns.last != reader.turn { turns.append(reader.turn) }
            return isDone()
        }
        return turns
    }
}
