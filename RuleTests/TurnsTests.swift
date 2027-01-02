import Foundation
import Testing

/// What the tests that let time go by stand on: each task goes on in its turn (tools/session/waits.swift).
@MainActor struct TurnsTests {
    init() { begin() }

    /// What this thread has done so far, in instructions of the processor: the same on an idle Mac and on a full one.
    private func instructions() throws -> UInt64 {
        typealias Counts = @convention(c) (UInt32, UnsafeMutableRawPointer, Int) -> Int32
        var counts: (instructions: UInt64, cycles: UInt64) = (0, 0)
        let ask = unsafeBitCast(try #require(dlsym(dlopen(nil, 0), "thread_selfcounts")), to: Counts.self)
        try #require(ask(1, &counts, MemoryLayout.size(ofValue: counts)) == 0)
        return counts.instructions
    }

    /// Five minutes of practice took 29 seconds in place of one: each step of each task was looked up among all names of the program (1 January 2027). Without that one takes 10,000 to 40,000 instructions, with it 200,000 and more.
    @Test func aTaskCostsNextToNothing() throws {
        let before = try instructions()
        for _ in 0..<1000 { Task.detached {} }
        let each = try (instructions() - before) / 1000
        #expect(each < 100_000, "\(each) instructions")
    }
}
