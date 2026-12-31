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

extension Settings {
    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: "settings") else { return Settings() }
        do { return try Settings(saved: data) } catch {
            log.error("settings not read: \(error, privacy: .public)")
            // One value that this version does not know: all others stay.
            guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                log.error("all settings begin anew, \(data.count) bytes kept as \(log.keep(data, "settings.json"))")
                return Settings()
            }
            let known = all.filter { key, value in (try? Settings(saved: JSONSerialization.data(withJSONObject: [key: value]))) != nil }
            log.error("settings that begin anew: \(all.keys.filter { known[$0] == nil }.sorted()); all of them kept as \(log.keep(data, "settings.json"))")
            return (try? Settings(saved: JSONSerialization.data(withJSONObject: known))) ?? Settings()
        }
    }
}
