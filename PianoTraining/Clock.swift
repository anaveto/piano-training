import AVFoundation

/// The time by which music is played, heard and judged, in seconds. A test sets it: from then on it stands still, and the test moves it.
enum Clock {
    nonisolated(unsafe) private static var held: Double?
    static var now: Double {
        get { held ?? AVAudioTime.seconds(forHostTime: mach_absolute_time()) }
        set { held = newValue }
    }
}
