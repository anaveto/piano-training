import Foundation

/// For the keyboard of the tests: the questions without single notes (EarRows.swift), whole tunes (Recall.swift), another key (Shift.swift) and the library.
struct EarRow {}
enum Library { static let isThere = false }
enum Recall { struct Want {} }
struct WholeTune { enum Form { case listen, line, bass, chords, free } }
enum WholeTunes { static let all: [(id: String, phrase: Int)] = [] }
enum Shift {
    static let items: [String] = []
    static func tune(_ item: String) -> Tune? { nil }
}
