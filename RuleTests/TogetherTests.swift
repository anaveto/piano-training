import Foundation
import Testing

/// Chord notation and Progressions side by side in Automatic practice: a progression waits for its chords, and a rare chord for the progressions that more songs have.
/// `tools/check-together.swift` goes through many days of both.
@MainActor struct TogetherTests {
    init() { begin() }

    private static let (c, g) = (7, 8)
    /// G and D: all that a song on I and V in G needs.
    private static let firm = ["7:", "2:"]

    private func course(_ subject: Subject, known: [String] = [], came: [String] = []) throws -> Course {
        var settings = Settings()
        settings.chordSource = .songs
        let items = Dictionary(uniqueKeysWithValues: known.map { ($0, ["stage": "known", "due": 1_000_000] as [String: Any]) } + came.map { ($0, ["stage": "learning", "shown": false]) })
        let kept: [String: Any] = ["version": 3, "items": items, "asked": 0, "times": [Double](), "seen": [String](), "levels": [String: Double]()]
        return Course(subject, settings, try Scores.file(JSONSerialization.data(withJSONObject: kept), "\(subject.rawValue).json", in: UUID().uuidString).deletingLastPathComponent())
    }
    /// "I*2-V*2" in this key, in all its voicings.
    private func twoChords(_ key: Int, _ harmony: Course) throws -> Set<String> {
        let own = Set(harmony.path.filter { Harmony.split($0)?.progression.id == "I*2-V*2" && Harmony.key($0)?.rawValue == key })
        try #require(!own.isEmpty)
        return own
    }

    @Test func aProgressionWaitsForItsChords() throws {
        let harmony = try course(.harmony), later = Together.later(try course(.chords, known: Self.firm), harmony).harmony
        #expect(try later.isSuperset(of: twoChords(Self.c, harmony)))
        #expect(try later.isDisjoint(with: twoChords(Self.g, harmony)))
    }

    /// A7 is in fewer songs than G and D one after the other. Without that progression in reach nothing holds it up.
    @Test func aRareChordWaitsForACommonProgression() throws {
        let harmony = try course(.harmony), later = Together.later(try course(.chords, known: Self.firm), harmony).chords
        #expect(later.contains("9:7") && later.isDisjoint(with: Self.firm))
        #expect(try Together.later(course(.chords), harmony).chords.isEmpty)
    }

    /// Begun in any key a progression holds up no chord; one that came in and was never played has not begun.
    @Test func whatIsBegunHoldsUpNothing() throws {
        let chords = try course(.chords, known: Self.firm), all = try course(.harmony), inReach = Set(all.path).subtracting(Together.later(chords, all).harmony)
        #expect(try Together.later(chords, course(.harmony, known: Array(inReach))).chords.isEmpty)
        #expect(try Together.later(chords, course(.harmony, came: Array(inReach))).chords.contains("9:7"))
    }

    /// Of a thousand songs more have G than C, and more have C than D; in jazz ii V I in F is more common than the chord F♯7.
    @Test func commonComesBeforeRare() throws {
        func share(_ chord: String) -> Double { Together.share(chord: chord, .songs) }
        #expect(share("7:") > share("0:") && share("0:") > share("2:") && share("0:nothing") == 0)
        let jazz = try #require(Progression.named["ii7-V7-Imaj7*2"]), f = try #require((0..<30).map { MusicKey(rawValue: $0) }.first { $0.name == "F" })
        #expect(Together.share(jazz, in: f, .jazz) > Together.share(chord: "6:7", .jazz))
    }

    /// B and C flat sound the same, and B is how it is written.
    @Test func keysThatSoundTheSame() {
        let (b, flat) = (MusicKey(rawValue: 12), MusicKey(rawValue: 0))
        #expect(Together.tonic(b) == 11 && Together.tonic(flat) == 11)
        #expect(Together.spelled(b) > 0.8 && Together.spelled(flat) < 0.2)
    }
}
