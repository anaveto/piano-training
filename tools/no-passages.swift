import Foundation

/// For the keyboard of the tests and the checks that are built without the library: Theory without its passages of real pieces (Examples.swift).
struct Example {}
enum ExampleBook { static let isThere = false, hasSongs = false }
extension Question { static func example(_ item: String, in key: MusicKey, met: Bool, most level: Double) -> Question? { nil } }

/// And without the extracts of Rhythm.
struct RhythmBook { static let things: Set<String> = [] }
extension Rhythm {
    static let piece = 4, notes = 5, uses: [String: Double] = [:]
}

/// And without the counts of chords and progressions in songs (Together.swift): all as common as each other.
enum Together {
    static func share(_ own: Progression, in key: MusicKey, _ source: ChordSource) -> Double { 1 }
    static func spelled(_ key: MusicKey) -> Double { 1 }
    static func share(chord: String, _ source: ChordSource) -> Double { 1 }
    static func tonic(_ key: MusicKey) -> Int { 0 }
}

/// And without those of Fingering.
extension Fingering { static let isThere = false }
