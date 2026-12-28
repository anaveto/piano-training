import Foundation

/// Chords and progressions by one measure, so that a common progression can come before a rare chord: of a thousand songs and of a thousand
/// jazz standards, so many have it (SongOrder.swift).
enum Together {
    private typealias Shares = [String: (songs: Double, jazz: Double)]
    private static func read(_ text: String) -> Shares {
        Dictionary(uniqueKeysWithValues: text.split { $0 == ";" || $0 == "\n" }.compactMap { entry in
            let parts = entry.split(separator: " ")
            return parts.count == 3 ? (String(parts[0]), (Double(parts[1])!, Double(parts[2])!)) : nil
        })
    }
    private static let chords = read(songsWithChord), progressions = read(songsWithProgression)

    private static func share(_ own: (songs: Double, jazz: Double), _ source: ChordSource) -> Double {
        switch source { case .both: own.songs + own.jazz; case .songs: own.songs; case .jazz: own.jazz }
    }

    /// "0:m7"; 0 for what fewer than one in a thousand has.
    static func share(chord: String, _ source: ChordSource) -> Double { chords[chord].map { share($0, source) } ?? 0 }

    /// A progression in a key; half for one with two chords in a bar. One chord and two are the way to all others, in jazz, too, where charts do not
    /// have them by themselves: they go by the songs. What was not counted key by key goes by its own number and by how often the key is used.
    static func share(_ own: Progression, in key: MusicKey, _ source: ChordSource) -> Double {
        let half = own.chords.contains { $0.beats < 4 } ? 0.5 : 1
        let source = own.group == .first ? .songs : source
        if let counted = progressions["\(own.id):\(tonic(key))"] { return half * max(0.01, share(counted, source)) }
        return half * max(0.05, share((Double(own.songs), Double(own.jazz)), source)) * MusicKey.uses[key.rawValue] / 1000
    }

    /// How often a key is written in this way and not in the other that sounds the same: nearly 1 for B, little for C flat.
    static func spelled(_ key: MusicKey) -> Double {
        MusicKey.uses[key.rawValue] / MusicKey.uses.indices.filter { MusicKey(rawValue: $0).isMinor == key.isMinor && tonic(MusicKey(rawValue: $0)) == tonic(key) }.reduce(0) { $0 + MusicKey.uses[$1] }
    }

    /// 0 for C: keys that sound the same have the same.
    static func tonic(_ key: MusicKey) -> Int { ((key.sharps * 7 + (key.isMinor ? 9 : 0)) % 12 + 12) % 12 }

    /// What Automatic practice leaves for later in each of the two: a progression waits for its chords, and a chord for the progressions that more songs
    /// have, as soon as all chords of theirs are firm. A chord that is not in the path, since it was not chosen, holds up nothing.
    @MainActor static func later(_ chords: Course, _ harmony: Course) -> (chords: Set<String>, harmony: Set<String>) {
        struct Place: Hashable { let progression: String, tonic: Int }
        let path = Set(chords.path), source = chords.settings.chordSource
        var begun: Set<Place> = [], ready: [Place: Double] = [:], waiting: [(item: String, place: Place)] = [], known: [Place: Bool] = [:]
        for item in harmony.path {
            guard let (own, _) = Harmony.split(item), let key = Harmony.key(item) else { continue }
            let place = Place(progression: own.id, tonic: tonic(key))
            if harmony[item].stage != .waiting { begun.insert(place); continue }
            waiting.append((item, place))
            if known[place] == nil {
                known[place] = own.chords.allSatisfy { chord in
                    let id = "\((place.tonic + chord.semitones) % 12):\(chord.type.rawValue)"
                    return !path.contains(id) || chords.isFirm(id)
                }
                if known[place]! { ready[place] = share(own, in: key, source) }
            }
        }
        let next = ready.filter { !begun.contains($0.key) }.values.max() ?? 0
        return (path.filter { chords[$0].stage == .waiting && share(chord: $0, source) < next }, Set(waiting.filter { known[$0.place] == false }.map(\.item)))
    }
}
