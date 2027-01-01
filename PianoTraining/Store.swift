import Foundation
import Observation

/// The settings as they are now, one for the whole app: what is changed in the menu holds at once on every page, also on one that is open below it.
@MainActor @Observable final class Store {
    static let shared = Store()
    var settings = Settings.load() {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            Keyboards.shared.keep(settings)
        }
    }
}
