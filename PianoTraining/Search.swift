import Foundation

/// What can be found: a setting, an entry of a list, or a page.
struct Findable: Identifiable, Sendable { let id: String, name: String, about: String?, place: [String], also: [String] }

/// Made once when a search begins; `find` answers at each letter typed.
struct Finder: Sendable {
    private let all: [Findable]

    init(_ all: [Findable]) { self.all = all }

    func find(_ typed: String, limit: Int = 60) -> [Findable] {
        func has(_ text: String) -> Bool { text.localizedStandardContains(typed) }
        let named = all.filter { has($0.name) }, names = Set(named.map(\.id))
        return Array((named + all.filter { !names.contains($0.id) && ($0.also.contains(where: has) || has($0.about ?? "")) }).prefix(limit))
    }
}
