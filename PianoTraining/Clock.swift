import AVFoundation

/// The time by which music is played, heard and judged, in seconds. A test sets it: from then on it stands still, and the test moves it.
enum Clock {
    nonisolated(unsafe) private static var held: Double?
    static var now: Double {
        get { held ?? AVAudioTime.seconds(forHostTime: mach_absolute_time()) }
        set { held = newValue }
    }
    /// It goes on by itself again.
    static func release() { held = nil }
    /// How to let so many seconds go by; a test that holds the time puts its own way here.
    nonisolated(unsafe) static var wait: @MainActor (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0), tolerance: .zero) }
}
