import Foundation

private final class Here {}

/// The app's files lie in the bundle of the tests, not in that of the program that runs them.
enum Bundle { static let main = Foundation.Bundle(for: Here.self) }

/// Nothing of the Mac's user is read or written.
extension URL { static var applicationSupportDirectory: URL { scratch.appending(path: "Application Support") } }

/// As at the first start of the app: nothing is kept, and no check-up comes first.
@MainActor func begin() {
    let own = UserDefaults.standard
    own.dictionaryRepresentation().keys.filter { own.persistentDomain(forName: Foundation.Bundle.main.bundleIdentifier ?? "xctest")?[$0] != nil }.forEach(own.removeObject)
    own.register(defaults: ["checkUp": false])
    settle()
    Clock.now = 1000
}
