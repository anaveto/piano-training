import Foundation
import Testing

/// How the tests wait for what goes on beside them.
@MainActor struct WaitTests {
    init() { begin() }

    /// The Mac is full and other work holds the main thread, one piece after the other, far longer than the wait may last: what comes after it is still waited for.
    @Test func whatHoldsTheMainThreadDoesNotCount() async {
        var isSo = false
        func hold(_ pieces: Int) {
            usleep(40_000)   // fixed wait: this is the work that holds the thread
            if pieces > 1 { Task { hold(pieces - 1) } } else { isSo = true }
        }
        Task { hold(8) }
        #expect(await comes(within: 0.05) { isSo })
    }

    @Test func whatNeverComesIsGivenUp() async { #expect(await !comes(within: 0.05) { false }) }
}
