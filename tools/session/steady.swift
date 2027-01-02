import Foundation

/// Where the kept settings of this program stand, also the name by which they are emptied.
let settingsFile = NSHomeDirectory() + "/settings"

/// What a program does at its end, whichever way it ends.
var leaving: [() -> Void] = []

/// In the place of `exit`, which a program of tools/ finds under that name (build.sh): that one takes apart what C++ has made while the other threads go on, and Verovio, which still drew a page for later,
/// crashed in it at the end of `check-session upcoming` (2 January 2027).
func leave(_ code: Int32) -> Never {
    fflush(nil)
    leaving.forEach { $0() }
    _exit(code)
}

/// The first thing that a program of tools/ does (build.sh puts it there): from here on the same draws come in each run (PianoTraining/Chance.swift), Swift goes through its sets in the same order,
/// and nothing is kept from the run before: a new empty home folder holds the files and the settings, so that two at once share none. The home and that order are settled when a program starts, so it
/// starts itself once more with them; a program that it starts later begins anew, too, as its own number tells. tools/steady_test.py shows it.
func steady() {
    let number = String(getpid()), files = FileManager.default
    if ProcessInfo.processInfo.environment["STEADY"] != number, let own = Foundation.Bundle.main.executablePath {
        let home = files.temporaryDirectory.appending(path: "steady-home-" + number)
        try? files.removeItem(at: home)   // of an earlier program with this number, which was ended from outside
        try! files.createDirectory(at: home, withIntermediateDirectories: true)
        setenv("CFFIXED_USER_HOME", home.path, 1)
        setenv("SWIFT_DETERMINISTIC_HASHING", "1", 1)
        setenv("STEADY", number, 1)
        execv(own, Swift.CommandLine.unsafeArgv)
    }
    // macOS keeps the settings of a program in the real home folder whatever its own is (cfprefsd); a file named by its whole path stays where it is told.
    let kept = UserDefaults(suiteName: settingsFile)!, give: @convention(block) (AnyObject) -> UserDefaults = { _ in kept }
    method_setImplementation(class_getClassMethod(UserDefaults.self, #selector(getter: UserDefaults.standard))!, imp_implementationWithBlock(give))
    leaving.append {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if home.lastPathComponent.hasPrefix("steady-home-") { try? FileManager.default.removeItem(at: home) }
    }
    atexit { leaving.forEach { $0() } }
    Chance.begin()
}
