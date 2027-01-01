import Foundation
import Testing

/// Whole sessions with a keyboard of their own, through the same entry points as the app.
@MainActor struct SessionTests {
    init() { begin() }

    /// A new setting says in Changes.swift what a change of it does to the exercise that stands open.
    @Test func eachSettingHasItsPlace() { #expect(Settings().values.map(\.path).filter { !Effect.isKnown($0) } == []) }

    /// Two minutes of music take a moment: what is played as written is right, and one exercise follows the other.
    @Test(arguments: [Subject.rhythm, .technique, .harmony]) func playedAsWritten(_ subject: Subject) throws {
        let settings = Settings(), (reader, _, _, hand) = session(subject, settings)
        // Staccato is short, as a hand plays it.
        hand.change = { number, tick, _, hit in isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] }
        reader.start(settings, waiting: false)
        #expect(reader.phase == .playing)
        hand.go(Clock.now + 120)
        #expect(reader.playing > 1)
        #expect(try #require(reader.accuracy) == 1)
        reader.pause()
        #expect(reader.phase == .paused)
    }
}
