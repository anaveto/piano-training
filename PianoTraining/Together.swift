import Foundation

/// Chords, progressions and tunes by one measure, so that a common progression can come before a rare chord: of a thousand songs and of a thousand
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

    /// One progression in one key, whatever its voicing.
    private struct Place { let progression: Progression, key: MusicKey, chords: [String], number: Int }
    @MainActor private static var places: [String: Place] = [:], numbers: [String: Int] = [:]
    @MainActor private static func place(_ item: String) -> Place? {
        if let own = places[item] { return own }
        guard let (own, _) = Harmony.split(item), let key = Harmony.key(item) else { return nil }
        let root = tonic(key), name = "\(own.id):\(root)", number = numbers[name] ?? numbers.count
        numbers[name] = number
        places[item] = Place(progression: own, key: key, chords: own.chords.map { "\((root + $0.semitones) % 12):\($0.type.rawValue)" }, number: number)
        return places[item]
    }

    /// Whether the chords of one progression at least are firm. A chord that is not in the path, since it was not chosen, holds up nothing.
    @MainActor static func isReady(_ chords: Course, _ harmony: Course) -> Bool {
        let path = Set(chords.path)
        return harmony.path.contains { place($0)?.chords.allSatisfy { !path.contains($0) || chords.isFirm($0) } ?? false }
    }

    // MARK: Lead sheets

    /// Whether a chord is firm, by its name in Chord notation. One that is not in the path, since it was not chosen, holds up nothing; of one with another bass
    /// note the chord itself is asked for then.
    @MainActor static func knows(_ chords: Course) -> (String) -> Bool {
        let path = Set(chords.path)
        return { id in
            let own = path.contains(id) ? id : String(id.prefix { $0 != "|" })
            return !path.contains(own) || chords.isFirm(own)
        }
    }

    /// The signatures in which there is a tune all of whose chords are firm, and those with a whole one: found anew when the chords or the chosen tunes change.
    @MainActor private static var ready: (open: Set<String>, tunes: Leads, some: Set<Int>, whole: Set<Int>)?

    /// What Automatic practice leaves for later in Lead sheets: the keys in which no tune can come yet, and the styles in which no progression goes well yet, as long as
    /// Progressions brings them.
    @MainActor static func later(_ chords: Course, leads: Course, harmony: Course? = nil) -> Set<String> {
        let book = LeadBook.shared, own = leads.settings.leads
        guard !book.all.isEmpty else { return [] }
        let open = Set(chords.path.filter { !chords.isFirm($0) })
        if ready?.open != open || ready?.tunes != own {
            let knows = knows(chords), some = book.takes(own), whole = book.takes(own, whole: true)
            func keys(_ places: [LeadBook.Place]) -> Set<Int> { Set((-7...7).filter { !book.known(places, sharps: $0, knows).isEmpty }) }
            ready = (open, own, keys(some), keys(whole))
        }
        let styles = Dictionary(grouping: harmony?.path.filter { Harmony.style($0) != nil } ?? []) { Harmony.style($0)!.id }, waiting = Set(styles.filter { !$0.value.contains(where: harmony!.isFirm) }.keys)
        return Set(leads.path.filter { item in waiting.contains(Leads.group(item)) || Leads.split(item).map { !($0.way.isWhole ? ready!.whole : ready!.some).contains($0.sharps) } ?? false })
    }

    // MARK: What comes later

    /// What Automatic practice leaves for later in each of the two: a progression waits for its chords, and a chord for the progressions that more songs
    /// have, as soon as all chords of theirs are firm.
    @MainActor static func later(_ chords: Course, _ harmony: Course) -> (chords: Set<String>, harmony: Set<String>) {
        let path = Set(chords.path), source = chords.settings.chordSource
        var begun: Set<Int> = [], ready: [Int: Double] = [:], waiting: [(item: String, number: Int)] = [], known: [Int: Bool] = [:]
        for item in harmony.path {
            guard let own = place(item) else { continue }
            // What came in before it was played has not begun.
            if harmony[item].stage != .waiting && !harmony.isNew(item) { begun.insert(own.number); continue }
            waiting.append((item, own.number))
            guard known[own.number] == nil else { continue }
            let isKnown = own.chords.allSatisfy { !path.contains($0) || chords.isFirm($0) }
            known[own.number] = isKnown
            if isKnown { ready[own.number] = share(own.progression, in: own.key, source) }
        }
        let next = ready.filter { !begun.contains($0.key) }.values.max() ?? 0
        // A kind that goes wrong in lead sheets is not held up.
        let called = SkillMap.shared.called(.chords)
        func isCalled(_ item: String) -> Bool { !called.isEmpty && called[Chord(id: item)?.type.rawValue ?? ""] != nil }
        return (next == 0 ? [] : path.filter { chords[$0].stage == .waiting && share(chord: $0, source) < next && !isCalled($0) }, Set(waiting.filter { known[$0.number] == false }.map(\.item)))
    }
}

extension Songs {
    /// What waits, and what comes first: a song waits until its chords are firm; a tune that was met comes before the others, and a song whose progressions
    /// are firm. `isStrict`: as in Automatic practice; else nothing waits while no song has all its chords firm.
    @MainActor static func arrange(_ courses: [Subject: Course], isStrict: Bool) {
        guard let solo = courses[.solo], !all.isEmpty else { return }
        let met = [Subject.leads, .byEar, .solo].reduce(into: Set<String>()) { $0.formUnion(courses[$1]?.seen ?? []) }
        let progressions = Set((courses[.harmony].map { own in own.items(.learning).filter(own.isFirm) + own.items(.known) } ?? []).compactMap { item in Harmony.key(item).map { "\(item.prefix { $0 != ":" }):\(Together.tonic($0))" } })
        solo.sooner = Set(all.flatMap { song in
            (met.contains(mark(song.id)) ? [song.item(.half), song.item(.varied)] : []) + (!song.progressions.isEmpty && song.progressions.allSatisfy(progressions.contains) ? [song.item(.chorus)] : [])
        })
        func isWaiting(_ item: String) -> Bool { solo[item].stage == .waiting || solo.isNew(item) }
        // The first song to improvise over is a blues, where one was chosen: the others come once it was played. Tunes to vary are not held up.
        let path = Set(solo.path), blues = all.filter { $0.isBlues && path.contains($0.item(.chorus)) }
        let held = blues.isEmpty || !blues.allSatisfy({ isWaiting($0.item(.chorus)) }) ? [] : Set(all.filter { !$0.isBlues }.map { $0.item(.chorus) }.filter(isWaiting))
        solo.sooner.subtract(held)
        guard let chords = courses[.chords] else { return solo.later = held }
        // A chord that is not in the path, since it was not chosen, holds up nothing.
        let known = Set(chords.path), firm = Set((chords.items(.learning) + chords.items(.known)).filter(chords.isFirm))
        let (ready, waiting) = all.reduce(into: ([Entry](), [Entry]())) { if $1.chords.allSatisfy({ firm.contains($0) || !known.contains($0) }) { $0.0.append($1) } else { $0.1.append($1) } }
        guard isStrict || ready.contains(where: { song in SoloWay.onSongs.contains { isWaiting(song.item($0)) } }) else { return solo.later = held }
        // What was played once goes on.
        solo.later = held.union(waiting.flatMap { song in SoloWay.onSongs.map(song.item).filter(isWaiting) })
    }
}
