import Foundation
import Testing

/// "After a fermata the metronome waits for your next key and goes on with it, after 5 seconds without one." Four bars at 60, a fermata at the end of the second one: the next note is due 8 seconds after the first.
@MainActor struct FermataTests {
    init() { begin() }

    nonisolated private static let plain = "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4 D5:4^ | C5:4 D5:4 E5:4 F5:4 | G5:1", rest = "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4^ r:4 | C5:4 D5:4 E5:4 F5:4 | G5:1"

    private func sitting(_ line: String, isOn: Bool = true, repeats: Bool = true) -> Sitting {
        var settings = Settings()
        settings.fermatas = isOn
        // The hand here strikes every key alike.
        settings.options.dynamics = .no
        return Sitting(.passages, with: settings, .init(id: Scores.piece(line).id, bars: 0..<4, tempo: 60, repeats: repeats))
    }

    /// The player goes on so many seconds late: so long the music stands, all after it is due later by as much, and nothing of it is wrong.
    @Test(arguments: [(plain, 0.0), (plain, 0.06), (plain, 2.3), (rest, 2.3)]) func theBeatWaitsForTheNextKey(_ line: String, _ late: Double) throws {
        let own = sitting(line), passage = own.reader.passages[0], begun = passage.start, apart = own.reader.passages[1].start - passage.end
        own.hand.change = { number, tick, _, hit in
            let held = line == Self.rest ? 2880 : 3360
            return [Hit(key: hit.key, on: hit.on + (number == 0 && tick == 3840 ? late : 0), off: hit.off + (number == 0 && (tick == 3840 || tick == held) ? late : 0))]
        }
        own.hand.go(begun + 8 + late + 7.9)
        #expect(abs(passage.start - begun - late) < 0.03)
        #expect(passage.reasons.isEmpty && passage.marks.indices.allSatisfy { !passage.isPlayed($0) || passage.piece.notes[$0].key == 0 || passage.marks[$0] == .right }, "\(row(passage))")
        // The metronome goes on with the key, and what stands behind the exercise keeps its distance.
        let beats = own.player.clicks.map(\.at).filter { $0 > begun - 0.001 && $0 < passage.end - 0.001 }, wanted = (0..<8).map { begun + Double($0) } + (0..<8).map { begun + 8 + late + Double($0) }
        #expect(beats.count == 16 && zip(beats, wanted).allSatisfy { abs($0 - $1) < 0.03 }, "\(beats.map { $0 - begun })")
        #expect(abs(own.reader.passages[1].start - passage.end - apart) < 0.001)
        own.reader.stop()
    }

    /// Without a key it goes on after five seconds, and what was due then is missed.
    @Test func notForLongerThanFiveSeconds() throws {
        let own = sitting(Self.plain), passage = own.reader.passages[0], begun = passage.start
        own.hand.change = { number, tick, _, hit in number == 0 && tick >= 3840 ? [] : [hit] }
        own.hand.go(begun + 8 + 5 + 2)
        #expect(abs(passage.start - begun - 5) < 0.05)
        #expect(passage.piece.notes.indices.filter { passage.piece.notes[$0].start == 3840 && passage.piece.notes[$0].key > 0 }.allSatisfy { passage.marks[$0] == .wrong })
        own.reader.stop()
    }

    /// Switched off the music goes on as written.
    @Test func switchedOffItNeverWaits() throws {
        let own = sitting(Self.plain, isOn: false), passage = own.reader.passages[0], begun = passage.start
        own.hand.change = { number, tick, _, hit in number == 0 && tick == 3840 ? [Hit(key: hit.key, on: hit.on + 2.3, off: hit.off + 2.3)] : [hit] }
        own.hand.go(begun + 15)
        #expect(passage.start == begun && passage.fermatas.isEmpty)
        own.reader.stop()
    }

    /// A pause while the beat waits: after the count the music goes on with the same note, and does not wait once more.
    @Test func aPauseWhileItWaits() throws {
        let own = sitting(Self.plain, repeats: false), reader = own.reader, passage = reader.passages[0]
        var stays = true
        own.hand.change = { _, tick, _, hit in tick == 3840 && stays ? [] : [hit] }
        own.hand.go(passage.start + 9.5)
        let before = own.player.clicks.count
        reader.pause()
        stays = false
        own.hand.go(Clock.now + 3)
        reader.resume()
        own.hand.again()
        own.hand.go(passage.end - 0.02)
        #expect(own.player.clicks[before...].map { Int((($0.at - passage.start) / passage.tick).rounded()) } == (4..<16).map { $0 * 480 })
        #expect(passage.reasons.isEmpty)
        reader.stop()
    }
}
