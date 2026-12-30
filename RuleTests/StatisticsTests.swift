import Foundation
import Testing

/// The time that counts as practice, and what is kept of it.
@MainActor struct StatisticsTests {
    let folder = scratch.appending(path: UUID().uuidString)
    init() { begin() }

    /// From key to key it counts, for its training alone; a longer silence does not, and 45 seconds are told as one minute. The next start has it.
    @Test func timeOfPractice() {
        let statistics = Statistics(folder.appending(path: "statistics")), begin = Date.now
        for second in stride(from: 0.0, through: 40, by: 5) { statistics.practise(.notes, now: begin + second) }
        statistics.rest(now: begin + 45)
        statistics.practise(.notes, now: begin + 100)
        #expect(statistics.practise(.notes, now: begin + 100 + Double(statistics.idle) + 1) == 0)
        statistics.rest(now: begin + 101 + Double(statistics.idle))
        #expect(statistics.seconds(.notes, on: .practice) == 45 && statistics.seconds(.chords, on: .practice) == 0)
        #expect(spoken(45) == "1 min" && spoken(0) == "0 min" && spoken(20) == "< 1 min" && spoken(48 * 60) == "48 min")
        statistics.flush()
        #expect(Statistics(folder.appending(path: "statistics")).seconds(.notes, on: .practice) == 45)
    }
}
