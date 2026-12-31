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
        guard let own = Harmony.split(item)?.progression ?? Solo.split(item)?.progression, let key = Harmony.key(item) else { return nil }
        let root = tonic(key), name = "\(own.id):\(root)", number = numbers[name] ?? numbers.count
        numbers[name] = number
        places[item] = Place(progression: own, key: key, chords: own.chords.map { "\((root + $0.semitones) % 12):\($0.type.rawValue)" }, number: number)
        return places[item]
    }

    /// Whether the chords of one progression at least are firm. A chord that is not in the path, since it was not chosen, holds up nothing.
    /// Of lead sheets those of one tune: 62 of the 100 easiest ones have only I, IV and V.
    @MainActor static func isReady(_ chords: Course, _ own: Course) -> Bool {
        let path = Set(chords.path)
        func isKnown(_ all: [String]) -> Bool { all.allSatisfy { !path.contains($0) || chords.isFirm($0) } }
        if own.subject == .leads { return !own.path.allSatisfy(later(chords, leads: own).contains) }
        return own.path.contains { place($0).map { isKnown($0.chords) } ?? false }
    }

    /// Improvisations over chords that are not firm yet.
    @MainActor static func waiting(_ chords: Course, _ solo: Course) -> Set<String> {
        let path = Set(chords.path)
        return Set(solo.path.filter { solo[$0].stage == .waiting && place($0)?.chords.contains { path.contains($0) && !chords.isFirm($0) } ?? false })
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

    // MARK: In a real song

    /// A progression that is firm in a key, and the way in which Lead sheets plays its chords under a tune: as they lie there, where it has that way.
    struct Sequence {
        let progression: Progression, key: MusicKey, way: LeadWay
        /// The same in two keys that sound the same.
        var id: String { "\(progression.id):\(Together.tonic(key))" }
        /// "I V vi IV in G", or "1 5 6- 4 in G".
        func name(numbers: Bool) -> String {
            let long = progression.chords.count > 6 ? progression.name : nil
            return (long ?? (numbers ? progression.chords.map { $0.number(isMinor: progression.isMinor) }.joined(separator: " ") : progression.title)) + " in \(key.name)"
        }
    }
    /// A tune that has it: eight bars, and once they went well all of it. `sharps`: its signature; its own key may be another one than that of the progression.
    /// `id`: what it is played for; `others`: what else stands there and is firm. `isLast`: no more of it comes. `goesOn`: all of the tune, after its eight bars.
    struct Turn {
        let id: String, sequence: Sequence, others: [String], place: LeadBook.Place, sharps: Int, shift: Int, isLast: Bool, goesOn: Bool
        var item: String { "\(sequence.way.rawValue):\(sharps)" }
        var rest: Turn { Turn(id: id, sequence: sequence, others: others, place: .init(tune: place.tune, extract: nil), sharps: sharps, shift: shift, isLast: true, goesOn: true) }
    }

    /// The progressions that are firm in a key with their chords, not with their bass notes alone. The one that became so last goes before the others, and of those
    /// from one check-up the one that most songs have. `items`: these instead of the firm ones.
    @MainActor static func sequences(_ harmony: Course, of items: [String]? = nil) -> [Sequence] {
        var all: [Int: (own: Sequence, since: Int, isLeads: Bool)] = [:]
        for item in items ?? harmony.path.filter(harmony.isFirm) {
            guard let own = place(item), let voicing = Harmony.split(item)?.voicing, voicing != .root, own.progression.chords.count > 1 else { continue }
            let way = LeadWay.allCases.first { $0.group == .accompany && $0.voicing == voicing }, since = harmony[item].firm ?? harmony[item].since, old = all[own.number]
            let isBetter = old.map { ($0.isLeads ? 1 : 0, $0.since) < (way == nil ? 0 : 1, since) } ?? true
            all[own.number] = (isBetter ? Sequence(progression: own.progression, key: own.key, way: way ?? .position) : old!.own, max(since, old?.since ?? 0), way != nil || old?.isLeads == true)
        }
        let source = harmony.settings.chordSource
        return all.values.map { (own: $0.own, since: $0.since, share: share($0.own.progression, in: $0.own.key, source)) }.sorted { ($0.since, $0.share, $0.own.id) > ($1.since, $1.share, $1.own.id) }.map(\.own)
    }

    @MainActor private static var having: [String: [LeadBook.Place: Set<Int>]] = [:]
    private static let named = Dictionary((LeadBook.shared.all + LeadBook.shared.songs).map { (LeadBook.shared.id($0), $0) }) { first, _ in first }

    /// The tunes that have a progression, see LeadBook.
    @MainActor static func places(of own: Progression) -> [LeadBook.Place: Set<Int>] {
        if having[own.id] == nil { having[own.id] = LeadBook.shared.places(of: own) }
        return having[own.id]!
    }

    /// What Lead sheets plays next for the progressions that are firm: all of a tune whose eight bars went well, else eight bars for the first one that has had no
    /// tune yet, in its key, or in another one where there is none; all of a tune at once where it stands in no eight bars. Only with chords that are firm, and first
    /// where those of the whole tune are, too. `chosen`: for these, in their way, and once more for one that had all of its tune.
    @MainActor static func turn(_ leads: Course, for chosen: [Sequence]? = nil, not recent: [LeadBook.Place] = []) -> Turn? {
        guard chosen != nil || !leads.isPlacing, let all = chosen ?? leads.sequences?(), !all.isEmpty else { return nil }
        let book = LeadBook.shared, some = Set(book.takes(leads.settings.leads)), whole = Set(book.takes(leads.settings.leads, whole: true)), path = Set(leads.path)
        var open: [Int: Set<LeadBook.Place>] = [:], new: [Sequence] = []
        func isOpen(_ place: LeadBook.Place, _ sharps: Int) -> Bool {
            if open[sharps] == nil { open[sharps] = Set(leads.knows.map { book.known(Array(some.union(whole)), sharps: sharps, $0) } ?? Array(some.union(whole))) }
            return open[sharps]!.contains(place)
        }
        func song(_ place: LeadBook.Place) -> LeadBook.Place? { whole.contains(.init(tune: place.tune, extract: nil)) ? .init(tune: place.tune, extract: nil) : nil }
        /// In its way, or in another one of that kind where only that one was chosen.
        func fitting(_ own: Sequence, _ sharps: Int) -> LeadWay? {
            chosen != nil ? own.way : ([own.way] + LeadWay.allCases.filter { $0.group == .accompany && $0 != .bass && $0 != .chart }).first { path.contains("\($0.rawValue):\(sharps)") }
        }
        /// The signatures in which a tune has this tonic, the one that is written most first.
        func signatures(_ tonic: Int, isMinor: Bool) -> [Int] {
            (0..<15).map { MusicKey(rawValue: $0 + (isMinor ? 15 : 0)) }.filter { Together.tonic($0) == tonic }.sorted { MusicKey.uses[$0.rawValue] > MusicKey.uses[$1.rawValue] }.map(\.sharps)
        }
        func made(_ own: Sequence, _ place: LeadBook.Place, _ shift: Int, _ sharps: Int, goesOn: Bool = false) -> Turn? {
            guard let way = fitting(own, sharps) else { return nil }
            let tune = tonic(MusicKey(rawValue: sharps + (book.tunes[place.tune].minor ? 22 : 7)))
            // Written as the tune is where both have one signature.
            let keys = own.progression.keys.filter { tonic($0) == (tune + shift) % 12 }, key = keys.first { $0.sharps == sharps } ?? keys.max { MusicKey.uses[$0.rawValue] < MusicKey.uses[$1.rawValue] }!
            let others = new.filter { $0.id != own.id && (places(of: $0.progression)[place] ?? []).contains((tonic($0.key) - tune + 12) % 12) }.map(\.id)
            return Turn(id: own.id, sequence: Sequence(progression: own.progression, key: key, way: way), others: others, place: place, sharps: sharps, shift: shift, isLast: place.extract == nil || song(place) == nil, goesOn: goesOn)
        }
        let had = Set(all.compactMap { leads.sung($0.id).flatMap { named[$0.place]?.tune } })
        var begun: [(own: Sequence, state: Course.Sung, place: LeadBook.Place)] = []
        for own in all {
            guard let state = leads.sung(own.id), !state.isDone || chosen == nil else { new.append(own); continue }
            guard !state.isDone else { continue }
            if let place = named[state.place], some.contains(place) || whole.contains(place), chosen == nil || !recent.contains(place) { begun.append((own, state, place)) } else { new.append(own) }
        }
        for (own, state, part) in begun {
            if let place = state.turns == 0 ? part : song(part), isOpen(place, state.sharps), let next = made(own, place, state.shift, state.sharps, goesOn: state.turns > 0) { return next }
        }
        for own in new {
            let every = places(of: own.progression), eight = every.filter { some.contains($0.key) }, has = eight.isEmpty ? every.filter { whole.contains($0.key) } : eight
            let others = own.progression.keys.sorted { MusicKey.uses[$0.rawValue] > MusicKey.uses[$1.rawValue] }.map(tonic)
            for home in has.isEmpty ? [] : [tonic(own.key)] + others {
                var groups: [[Int]: [LeadBook.Place]] = [:]
                for (place, shifts) in has {
                    for shift in shifts {
                        guard let sharps = signatures((home - shift + 12) % 12, isMinor: book.tunes[place.tune].minor).first(where: { fitting(own, $0) != nil }), isOpen(place, sharps) else { continue }
                        // All of it on two pages, all of it, or eight bars alone for now; and the key of the tune before another one in it.
                        let size = song(place).map { isOpen($0, sharps) ? book.tunes[place.tune].song!.count <= 36 ? 0 : 1 : 2 } ?? 2
                        groups[[2 * size + (shift == 0 ? 0 : 1), shift, sharps], default: []].append(place)
                    }
                }
                // The best ones; among as good ones the key in which there are more.
                guard let (name, places) = groups.min(by: { ($0.key[0], -$0.value.count, $0.key[1], $0.key[2]) < ($1.key[0], -$1.value.count, $1.key[1], $1.key[2]) }) else { continue }
                let sorted = places.sorted { ($0.tune, $0.extract ?? -1) < ($1.tune, $1.extract ?? -1) }, fresh = sorted.filter { !had.contains($0.tune) }
                if let place = book.pick(fresh.isEmpty ? sorted : fresh, near: leads.tuneLevel, not: recent, sharps: name[2], leads.settings.chordSource), let next = made(own, place, name[1], name[2]) { return next }
            }
        }
        return nil
    }

    /// What "In a song" on the page of Progressions is for: the firm ones; before there is one those that went well once, else the first of all. Without the automatic mode the chosen ones.
    @MainActor static func played(_ harmony: Course, _ settings: Settings) -> [Sequence] {
        guard settings.autoHarmony else { return sequences(harmony, of: settings.harmony.list.map { "\($0.progression.id):\($0.voicing.rawValue):\($0.key.rawValue)" }) }
        let firm = sequences(harmony), begun = firm.isEmpty ? sequences(harmony, of: harmony.path.filter { harmony[$0].steps > 0 }) : firm
        return begun.isEmpty ? harmony.path.lazy.map { sequences(harmony, of: [$0]) }.first { !$0.isEmpty } ?? [] : begun
    }

    /// Those of them that a tune has.
    @MainActor static func inSongs(_ all: [Sequence], _ leads: Leads) -> [Sequence] {
        let takes = LeadBook.shared.takes(leads) + LeadBook.shared.takes(leads, whole: true)
        return all.filter { own in let places = places(of: own.progression); return takes.contains { places[$0] != nil } }
    }

    /// Eight bars of a tune for one of them, and then all of it.
    @MainActor static func songs(for own: Sequence, _ leads: Course, not recent: [LeadBook.Place]) -> [Turn] {
        turn(leads, for: [own], not: recent).map { $0.isLast ? [$0] : [$0, $0.rest] } ?? []
    }

    // MARK: What comes later

    /// What Automatic practice leaves for later in each of the two: a progression waits for its chords, and a chord for the progressions that more songs
    /// have, as soon as all chords of theirs are firm in one key. One that was begun in any key holds up nothing: its other keys come as it gets faster.
    @MainActor static func later(_ chords: Course, _ harmony: Course) -> (chords: Set<String>, harmony: Set<String>) {
        let path = Set(chords.path), source = chords.settings.chordSource
        var begun: Set<String> = [], ready: [String: Double] = [:], waiting: [(item: String, number: Int)] = [], known: [Int: Bool] = [:]
        for item in harmony.path {
            guard let own = place(item) else { continue }
            // What came in before it was played has not begun.
            if harmony[item].stage != .waiting && !harmony.isNew(item) { begun.insert(own.progression.id); continue }
            waiting.append((item, own.number))
            guard known[own.number] == nil else { continue }
            let isKnown = own.chords.allSatisfy { !path.contains($0) || chords.isFirm($0) }
            known[own.number] = isKnown
            if isKnown { ready[own.progression.id] = max(ready[own.progression.id] ?? 0, share(own.progression, in: own.key, source)) }
        }
        let next = ready.filter { !begun.contains($0.key) }.values.max() ?? 0
        // A kind that goes wrong in lead sheets is not held up.
        let called = SkillMap.shared.called(.chords)
        func isCalled(_ item: String) -> Bool { !called.isEmpty && called[Chord(id: item)?.type.rawValue ?? ""] != nil }
        return (next == 0 ? [] : path.filter { chords[$0].stage == .waiting && share(chord: $0, source) < next && !isCalled($0) }, Set(waiting.filter { known[$0.number] == false }.map(\.item)))
    }
}

/// What kind of music a song is: by it the first one to improvise over is like those that the player plays.
enum SongStyle: CaseIterable {
    case pop, jazz, folk, stage, latin, classical

    /// As the tunes, the scores for Sight reading and the tags of the list of pieces have them.
    private static let names: [SongStyle: Set<String>] = [
        .pop: ["Pop", "Rock", "Funk / Soul", "Reggae", "Electronic", "Pop and rock"], .jazz: ["Jazz", "Jazz standards", "Blues", "Jazz and blues", "Ragtime", "jazz", "blues", "boogie", "rag"],
        .folk: ["Folk, World, & Country", "Folk", "Country", "Hymns", "Gospel"], .stage: ["Stage & Screen", "Musicals", "Film and TV"], .latin: ["Latin", "latin", "tango"],
        .classical: ["Classical", "Renaissance", "Baroque", "Romantic", "Early modern", "Minimalist and new music", "Four parts"]]
    static func of(_ own: some Sequence<String>) -> Set<SongStyle> { let own = Set(own); return Set(allCases.filter { !names[$0]!.isDisjoint(with: own) }) }
    static func of(_ work: ListedPiece) -> Set<SongStyle> {
        let own = of(work.tags ?? [])
        return own.isEmpty && work.era.map { $0 != .modern } == true ? [.classical] : own
    }
}

extension Songs {
    private static let styles = Dictionary(all.compactMap { song in LeadBook.shared.named[song.id].map { (song.id, SongStyle.of($0.styles)) } }) { first, _ in first }
    private static func plain(_ title: String) -> String { title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber } }
    /// The styles of all tunes and scores in the app by their titles.
    private static let titled = Dictionary(LeadBook.shared.tunes.map { (plain($0.title), SongStyle.of($0.styles)) } + Library.shared.works.map { (plain($0.title), SongStyle.of([$0.style])) }) { $0.isEmpty ? $1 : $0 }

    /// The style of most songs that the player plays: those in Repertoire but for what is only wanted, those in Pieces, and what was chosen in Lead sheets. Without any of these
    /// the tunes that were played there and by ear, which the app chose. Empty where nothing is known.
    @MainActor static func played(_ leads: Course?, met: Set<String>) -> Set<SongStyle> {
        let mine = Repertoire.shared, book = LeadBook.shared
        var own = mine.all.filter { $0.state != .want }.map { piece in mine.list[piece.id].map(SongStyle.of).flatMap { $0.isEmpty ? nil : $0 } ?? titled[plain(piece.title)] ?? [] }
        // Studies that the app has ready are no choice of a style until they are played.
        own += Pieces.shared.all.filter { $0.isExercise != true && ($0.source != .own || !$0.plays.isEmpty) }.map { titled[plain($0.title)] ?? [] }
        if let chosen = leads?.settings.leads { own += chosen.styles.map { SongStyle.of([$0]) } + chosen.tunes.map { SongStyle.of(book.named[$0]?.styles ?? []) } }
        if own.allSatisfy(\.isEmpty) { own = met.map { styles[String($0.dropFirst(mark("").count))] ?? [] } }
        let count = Dictionary(own.flatMap { $0 }.map { ($0, 1) }, uniquingKeysWith: +), most = count.values.max()
        return Set(count.filter { $0.value == most }.keys)
    }

    /// The first song to improvise over: the easiest of the short ones in such a style; where nothing is known of the player, or none is like that, a blues of twelve bars.
    static func first(_ open: [Entry], _ played: Set<SongStyle>) -> Entry? {
        let like = open.filter { styles[$0.id].map { !$0.isDisjoint(with: played) } ?? false }, own = like.isEmpty ? open.filter(\.isBlues) : like, short = own.filter { $0.bars <= 16 }
        return short.min { ($0.level, $0.id) < ($1.level, $1.id) } ?? own.min { ($0.bars, $0.level, $0.id) < ($1.bars, $1.level, $1.id) }
    }

    /// What waits, and what comes first: a song waits until its chords are firm; a tune that was met comes before the others, and a song whose progressions
    /// are firm. `isStrict`: as in Automatic practice; else nothing waits while no song has all its chords firm.
    @MainActor static func arrange(_ courses: [Subject: Course], isStrict: Bool) {
        guard let solo = courses[.solo], !all.isEmpty else { return }
        let own = solo.settings.solo
        func items(_ song: Entry, _ way: SoloWay) -> [String] { own.chosen ? own.items(song, way) : [song.item(way)] }
        let met = [Subject.leads, .byEar, .solo].reduce(into: Set<String>()) { $0.formUnion(courses[$1]?.seen ?? []) }
        let progressions = Set((courses[.harmony].map { own in own.items(.learning).filter(own.isFirm) + own.items(.known) } ?? []).compactMap { item in Harmony.key(item).map { "\(item.prefix { $0 != ":" }):\(Together.tonic($0))" } })
        solo.sooner = Set(all.flatMap { song in
            (met.contains(mark(song.id)) ? items(song, .half) + items(song, .varied) : []) + (!song.progressions.isEmpty && song.progressions.allSatisfy(progressions.contains) ? items(song, .chorus) : [])
        })
        func isWaiting(_ item: String) -> Bool { solo[item].stage == .waiting || solo.isNew(item) }
        // A chord that is not in the path, since it was not chosen, holds up nothing.
        let chords = courses[.chords], known = Set(chords?.path ?? []), firm = Set(chords.map { own in (own.items(.learning) + own.items(.known)).filter(own.isFirm) } ?? [])
        let (ready, waiting) = all.reduce(into: ([Entry](), [Entry]())) { if $1.chords.allSatisfy({ firm.contains($0) || !known.contains($0) }) { $0.0.append($1) } else { $0.1.append($1) } }
        // One song to improvise over comes first, if there is one whose chords are firm; the others once it was played. Tunes to vary are not held up, nor songs that were chosen.
        let path = Set(solo.path), choruses = all.filter { items($0, .chorus).contains(where: path.contains) }
        var held: Set<String> = []
        if own.songs.isEmpty || !own.chosen, choruses.allSatisfy({ items($0, .chorus).allSatisfy(isWaiting) }) {
            let style = played(courses[.leads], met: met), open = Set(choruses.map(\.id))
            if let first = choruses.first(where: { items($0, .chorus).contains(where: solo.isNew) }) ?? first(ready.filter { open.contains($0.id) }, style) ?? first(choruses, style) { held = Set(choruses.filter { $0.id != first.id }.flatMap { items($0, .chorus) }) }
        }
        solo.sooner.subtract(held)
        guard chords != nil else { return solo.later = held }
        guard isStrict || ready.contains(where: { song in SoloWay.onSongs.contains { items(song, $0).contains(where: isWaiting) } }) else { return solo.later = held }
        // What was played once goes on.
        solo.later = held.union(waiting.flatMap { song in SoloWay.onSongs.flatMap { items(song, $0) }.filter(isWaiting) })
    }
}
