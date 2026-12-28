import Foundation

/// For the keyboard of the tests and the checks that are built without the library: Theory without its passages of real pieces (Examples.swift).
struct Example {}
enum ExampleBook { static let isThere = false }
extension Question { static func example(_ item: String, in key: MusicKey, met: Bool, most level: Double) -> Question? { nil } }

/// And without the extracts of Rhythm.
struct RhythmBook { static let things: Set<String> = [] }
extension Rhythm {
    static let piece = 4, uses: [String: Double] = [:]
}

/// And without those of Fingering.
extension Fingering { static let isThere = false }
