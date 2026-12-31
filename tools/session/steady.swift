import Foundation

/// The first thing that a program of tools/ does (build.sh puts it there): from here on the same draws come in each run (PianoTraining/Chance.swift), and Swift goes through its sets in the same order.
/// That order is settled when a program starts, so it starts itself once more with it.
func steady() {
    let name = "SWIFT_DETERMINISTIC_HASHING"
    if getenv(name) == nil, let own = Foundation.Bundle.main.executablePath {
        setenv(name, "1", 1)
        execv(own, CommandLine.unsafeArgv)
    }
    Chance.begin()
}
