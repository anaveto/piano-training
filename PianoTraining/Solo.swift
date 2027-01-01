import Foundation

/// What the user improvises with, from the narrowest choice to the widest.
enum SoloWay: String, Codable, CaseIterable, Identifiable {
    case few, tones, scale, guide, fours, motif, altered
    /// Over whole songs (SoloSong.swift).
    case half, varied, chorus
    static let onSongs = [half, varied, chorus]
    /// The public repository has no songs.
    static var there: [SoloWay] { Songs.all.isEmpty ? allCases.filter { !$0.isOnSongs } : allCases }
    var isOnSongs: Bool { Self.onSongs.contains(self) }

    var id: String { rawValue }
    var name: String { ["few": "Two notes", "altered": "Altered scales", "tones": "Chord tones", "scale": "Scale of each chord", "guide": "Guide tones", "fours": "Trading fours", "motif": "A motif",
                               "half": "A tune, its second half changed", "varied": "A tune, all of it changed", "chorus": "A chorus over a song"][rawValue]! }
    var details: String {
        ["few": "ideas of two notes, the same over nearly all chords", "altered": "over each dominant chord that leads home, its altered scale, with ♭9, ♯9, ♯11 and ♭13; over the others, their own scale",
         "tones": "only notes of the current chord", "scale": "all notes of the scale that goes with each chord; a half step on the way counts, too", "guide": "each new chord begins with its third or seventh on top; then any notes of its scale",
         "fours": "the app plays four bars, then you do", "motif": "a short motif in every bar, moved so that it fits the chord",
         "half": "the app plays a tune over its chords; you play its first half as it is, and make the second half your own", "varied": "the app plays a tune over its chords; you play it as it is, then changed from beginning to end",
         "chorus": "you play back the first bars of a tune; then the app plays bass and chords of the whole song, and you improvise over all of it"][rawValue]!
    }
    var level: Double { [.few: -1.2, .altered: 4.5, .tones: 0, .scale: 1, .guide: 1.8, .fours: 2.4, .motif: 3, .half: 5, .varied: 6, .chorus: 5.5][self]! }
    /// Two notes are for the beginning; altered scales need a dominant that leads home.
    func suits(_ progression: Progression) -> Bool {
        switch self {
        case .few: [.first, .major, .minor].contains(progression.group)
        case .half, .varied, .chorus: false
        case .altered: progression.chords.indices.contains { SoloExercise.leadsHome(progression, $0) }
        default: true
        }
    }
    var pace: Double { [.few: 1, .altered: 0.8, .tones: 1, .scale: 1, .guide: 0.9, .fours: 0.95, .motif: 0.85, .half: 0.9, .varied: 0.9, .chorus: 0.9][self]! }
}

/// The settings of Improvisation.
struct Solo: Codable, Equatable {
    var progressions: Set = ["I-V-vi-IV"]
    var ways: Set = [SoloWay.tones]
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Technique.Order.fourths
    /// Whole songs, where none is chosen all; how many bars of a tune are varied, 0 for all of them.
    var songs: Set<String> = []
    var length = 8
    /// The signatures in which the chosen songs come, one in minor in minor; none: each in its own key.
    var songKeys: Set<Int> = []
    /// The notes that fit stand on the keyboard on the page.
    var shows = true
    /// Before the user's own line there is one to copy: the app plays it alone, then along with the user, so many times; then comes the
    /// user's own, so many times round. `writes`: it stands on the staff, and its keys light up. A silence longer than so many beats is a gap.
    var listens = true
    var matches = 1
    var frees = 1
    var writes = false
    var along = true
    var rest = 3
    /// Quarter notes a minute; at least so many bars in each key where fours are traded; what the app plays.
    var tempo = 80
    var bars = 16
    var chords = true
    var bass = true
    /// Of 100, for progressions of jazz and blues: the first of two eighths.
    var swing = 62
    /// What is done with an idea that was copied, by hand; in the automatic mode the course knows (Course.step).
    var goal = SoloStep.copy
    /// The automatic mode does always the same with an idea; nothing: as it goes.
    var always: SoloStep?
    /// Of each chord so many notes, by hand, in the way that asks for its notes; 3 for all of them.
    var notes = 3
    /// The same, with 0 for all of them.
    var asked: Int { notes > 2 ? 0 : notes }
    /// The automatic mode, as in Progressions.
    var chosen = false
    var oneKey = true
    var first = 70
    var most = 120
    var step = 5
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0

    /// An idea sounds before it is copied, always where it is neither written nor played along: else nobody knows what to copy.
    func hears(_ step: SoloStep) -> Bool { listens || isUnseen(step) }
    func isUnseen(_ step: SoloStep) -> Bool { !writes && !along && (step != .own || matches > 0) }

    /// The songs for a way, in their order: without keys of their own those that stand in a chosen one.
    func songs(_ way: SoloWay, _ source: ChordSource = .both) -> [Songs.Entry] {
        Songs.order(way, source).filter { (songs.isEmpty || songs.contains($0.id)) && (!songKeys.isEmpty || keys.contains($0.key) || keys.contains($0.key.relative)) }
    }

    /// A song in each key in which it comes; its own one first, then those that occur most.
    func items(_ song: Songs.Entry, _ way: SoloWay) -> [String] {
        guard !songKeys.isEmpty else { return [song.item(way)] }
        return songKeys.map { MusicKey(rawValue: $0 + (song.key.isMinor ? 22 : 7)) }.sorted { ($0 == song.key ? 0 : 1, $0.place, $0.rawValue) < ($1 == song.key ? 0 : 1, $1.place, $1.rawValue) }.map { song.item(way, in: $0) }
    }

    /// "I-V-vi-IV:tones", as they are listed.
    var groups: [String] { Progression.all.filter { progressions.contains($0.id) }.flatMap { own in SoloWay.allCases.filter { ways.contains($0) && $0.suits(own) }.map { "\(own.id):\($0.rawValue)" } } }

    /// Everything that is chosen once, as `items` has it: the progressions in every key, then the songs in their own.
    var list: [String] {
        groups.flatMap { group in
            let progression = Self.split(group)!.progression, open = Set(progression.keys), own = keys.intersection(open)
            return order.sorted(Array(own.isEmpty ? Set(keys.map(\.relative)) : own), minor: progression.isMinor).map { "\(group):\($0.rawValue)" }
        } + SoloWay.onSongs.filter(ways.contains).flatMap { way in songs(way).flatMap { items($0, way) } }
    }

    /// "I-V-vi-IV:tones:7", the last number the key: the frequent progressions, the narrow choices and the keys that occur most first.
    func items(_ source: ChordSource = .both) -> [String] {
        let some = chosen ? SoloWay.onSongs.filter(ways.contains) : SoloWay.onSongs, every = chosen && !(groups.isEmpty && some.isEmpty) ? Set(groups) : nil
        var all: [(level: Double, item: String)] = []
        for (own, level) in Progression.ladder(source) {
            for way in SoloWay.allCases where way.suits(own) {
                let group = "\(own.id):\(way.rawValue)"
                if let every, !every.contains(group) { continue }
                let open = own.keys.filter { !chosen || keys.contains($0) || keys.contains($0.relative) && keys.isDisjoint(with: own.keys) }
                for key in open.isEmpty ? own.keys : open { all.append((level + way.level + 0.35 * key.place, "\(group):\(key.rawValue)")) }
            }
        }
        let own = all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
        return Self.woven(own, some.map { way in chosen ? songs(way, source).flatMap { items($0, way) } : Songs.order(way, source).map { $0.item(way) } })
    }

    /// The songs come once the scales of a whole progression were met; from there on every third item is one: a tune, a song to improvise over, a tune that is
    /// varied as a whole. In Automatic practice, which goes by areas, they are the last ones (Course.divide).
    private static func woven(_ own: [String], _ songs: [[String]]) -> [String] {
        let turns = (0..<(songs.map(\.count).max() ?? 0)).flatMap { number in songs.compactMap { $0.count > number ? $0[number] : nil } }
        guard !turns.isEmpty else { return own }
        let begin = own.firstIndex { split($0).map { $0.way == .scale && $0.progression.group != .first } ?? false }.map { $0 + 1 } ?? own.count
        var out = Array(own[..<begin])
        for number in 0..<max(turns.count, (own.count - begin + 1) / 2) {
            if number < turns.count { out.append(turns[number]) }
            out += own[min(own.count, begin + 2 * number)..<min(own.count, begin + 2 * number + 2)]
        }
        return out
    }

    /// Of an item over a progression; those over songs: `Songs.split`.
    static func split(_ item: String) -> (progression: Progression, way: SoloWay)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count > 1, let progression = Progression.named[parts[0]], let way = SoloWay(rawValue: parts[1]) else { return nil }
        return (progression, way)
    }
    static func way(_ item: String) -> SoloWay? { item.split(separator: ":").dropFirst().first.flatMap { SoloWay(rawValue: String($0)) } }
    static func name(_ item: String) -> String? {
        if let (song, way) = Songs.split(item) {
            let key = Harmony.key(item)
            return "\(song.title)\(key == nil || key == song.key ? "" : " in \(key!.name)"), \(way.name.prefix(1).lowercased())\(way.name.dropFirst())"
        }
        guard let (progression, way) = split(item) else { return nil }
        return "\(progression.name ?? progression.title)\(Harmony.key(item).map { " in \($0.name)" } ?? ""), \(way.name.prefix(1).lowercased())\(way.name.dropFirst())"
    }
    static func pace(_ group: String) -> Double {
        if let way = way(group), way.isOnSongs { return way.pace }
        guard let (progression, way) = split(group) else { return 1 }
        return way.pace * (progression.chords.contains { $0.beats < 4 } ? 0.75 : 1)
    }
}

/// A progression, or a whole song, to improvise over in one key: which notes fit when, and what the app plays. All times in beats from the first bar on.
struct SoloExercise {
    struct Moment {
        let from: Double, to: Double
        let symbol: String, numeral: String
        /// Pitch classes: the root, the chord, its third and seventh (of a triad the third alone), and its scale.
        var root = 0
        let tones: Set<Int>, guide: Set<Int>, scale: Set<Int>
        /// What fits besides, and is not marked.
        var more: Set<Int> = []
        /// Of a dominant with its altered scale: the notes that make it one.
        var altered: Set<Int> = []
    }
    struct Note: Equatable { var key: Int, on: Double, off: Double, force: Double }
    /// A bar's rhythm, and the way it goes up and down in steps of the scale from its first note.
    struct Motif: Equatable { let beats: [Double], steps: [Int], end: Double }

    /// Of a song all its chords, once.
    let progression: Progression, way: SoloWay, key: MusicKey
    var tune: Tune?
    /// Quarter notes of a bar, and of a beat as it is counted.
    let bar: Double, pulse: Double
    let moments: [Moment]
    let bars: Int
    let backing: [Note]
    /// Of the fours: what the app plays, and in which bars.
    var phrases: [Note]
    let motif: Motif?
    let isSwung: Bool
    /// The line to copy, or the tune, once round, its beats from 0 on; how many beats that is, how long it is copied, and how long the app plays or counts before the first bar.
    var line: [Note] = []
    var round = 0.0, copied = 0.0, lead = 4.0
    /// What is done with it after it was copied, and what is changed of it; where it comes from.
    var step = SoloStep.own, change = SoloChange.rhythm, source: String?
    /// Of each chord at most so many different notes; 0 for all of them.
    var notes = 0
    /// Of the beats before the first bar those that the app plays; then a bar is counted. Over a song `modelled` more come after that, in which its first bars
    /// are played back.
    var listened = 0.0, modelled = 0.0
    /// Of a tune: where its second half begins; and how it is written.
    var half = 0.0, score: Sheet?
    /// The beats that are counted before the first bar.
    let count: Int
    /// In beats: a longer silence is a gap.
    var rest = 3.0
    /// The right hand's keys begin here, where both hands play: what lies below is not its line. On few keys there is one line, wherever it lies.
    var middle = 60

    /// What the app plays to be copied or answered lies on the keys as they are now.
    @MainActor mutating func lie(on room: Room) {
        let place = room.lying((line + phrases).map(\.key))
        for index in line.indices { line[index].key = place(line[index].key) }
        for index in phrases.indices { phrases[index].key = place(phrases[index].key) }
    }

    var beats: Double { bar * Double(bars) }
    /// Where something sounds first, or is played back: before the first bar what the app plays alone, and the bars that are copied from it.
    var first: Double { isHeard ? -lead : -modelled }
    var counted: Double { Double(count) * pulse }
    /// As many beats as fill a time in quarter notes.
    static func counted(_ time: Double, _ pulse: Double = 1) -> Int { Int((time / pulse - 0.001).rounded(.up)) }
    /// The app plays the line before the beats are counted.
    var isHeard: Bool { listened > 0 }
    func isUsers(_ beat: Double) -> Bool { way != .fours || step != .own || Int(beat / 16) % 2 == 1 }
    func moment(at beat: Double) -> Int { moments.lastIndex { $0.from <= beat } ?? 0 }

    static let motifs = [
        Motif(beats: [0, 1, 2], steps: [0, 1, 2], end: 3.5), Motif(beats: [0, 1, 1.5, 2], steps: [0, 2, 1, 0], end: 3.5), Motif(beats: [0, 0.5, 1, 2], steps: [0, 1, 2, 0], end: 3),
        Motif(beats: [0, 1.5, 2], steps: [0, -1, 0], end: 3.5), Motif(beats: [0, 1, 1.5, 2.5], steps: [0, 2, 1, -1], end: 3.5), Motif(beats: [0.5, 1, 1.5, 2], steps: [0, 1, 2, 4], end: 3.5),
        Motif(beats: [0, 0.5, 1.5, 2, 3], steps: [0, 2, 1, 3, 2], end: 3.8), Motif(beats: [0, 1.5, 2, 2.5], steps: [4, 2, 1, 0], end: 3.8),
    ]

    /// The notes that go with a chord, by the key and by the chords before and after it; `more`: what books allow there besides.
    /// Mulholland and Hojnacki, Harmony 2 (Berklee), on secondary and extended dominants, and Open Music Theory, "Chord-Scale Theory" and "ii–V–I".
    static func scales(_ chords: [Numeral], _ index: Int, in key: MusicKey, moves: Bool = false) -> (own: Set<Int>, more: Set<Int>) {
        let chord = chords[index], next = chords[(index + 1) % chords.count], before = chords[(index + chords.count - 1) % chords.count]
        let root = (home(key) + chord.semitones) % 12, own = scale(chord, in: key), kinds = chord.type.intervals.map(\.semitones)
        func by(_ steps: [Int]) -> Set<Int> { Set(steps.map { (root + $0) % 12 }) }
        // A progression that goes into another key has arrived there with its last chord.
        if moves, index == chords.count - 1 { return (by(chord.isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]), []) }
        if chord.isDominant, index + 1 < chords.count || !moves, chord.falls(to: next) {
            // To a major chord or another dominant Mixolydian. To a minor one the notes of the key, with ♭9, ♯9 and ♭13.
            guard next.isMinor else { return (by([0, 2, 4, 5, 7, 9, 10]), []) }
            return (own.contains((root + 6) % 12) ? by([0, 1, 4, 5, 7, 8, 10]) : own, by([1, 3, 8]))
        }
        // A major chord after its own dominant is home for a moment.
        if !chord.isMinor, !chord.isDominant, index > 0, before.isDominant, before.falls(to: chord) { return own == notes(key) ? (own, by([5])) : (by([0, 2, 4, 5, 7, 9, 11]), []) }
        // i with a major IV and without the sixth of the minor scale, as in i7 IV7: Dorian (Open Music Theory, "Modal Schemas").
        if key.isMinor, chord.semitones == 0, chord.isMinor, chords.contains(where: { $0.semitones == 5 && !$0.isMinor }), !chords.contains(where: { $0.semitones == 5 && $0.isMinor || $0.semitones == 8 }) { return (by([0, 2, 3, 5, 7, 9, 10]), []) }
        // i6: both sevenths. Harmony 2 takes the melodic minor scale, others Dorian.
        return (own, kinds.contains(3) && kinds.contains(9) && !kinds.contains(6) ? by([10, 11]) : [])
    }

    /// The tonic of a key, 0 to 11, and its notes.
    private static func home(_ key: MusicKey) -> Int { ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12 }
    private static func notes(_ key: MusicKey) -> Set<Int> { Set((key.isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]).map { (home(key) + $0) % 12 }) }

    /// Those of the key where the chord belongs to it, or leads to another one of it; else by its kind.
    static func scale(_ chord: Numeral, in key: MusicKey) -> Set<Int> {
        let root = (home(key) + chord.semitones) % 12, own = notes(key), kinds = chord.type.intervals.map(\.semitones), tones = Set(kinds.map { (root + $0) % 12 })
        let type = chord.type.rawValue, isDominant = kinds.contains(4) && kinds.contains(10), isMinor = kinds.contains(3) && !kinds.contains(6)
        func by(_ steps: [Int]) -> Set<Int> { tones.union(steps.map { (root + $0) % 12 }) }
        if tones.isSubset(of: own) { return own }
        if type.hasPrefix("dim") { return by([0, 2, 3, 5, 6, 8, 9, 11]) }
        if kinds.contains(6), kinds.contains(3) { return by([0, 1, 3, 5, 6, 8, 10]) }
        if own.contains(root), isDominant || kinds == [0, 4, 7], own.contains((root + 5) % 12) || own.contains((root + 7) % 12) && isDominant {
            // The key's notes, but for those next to the chord's that they stand in for. Without a fourth the high one stays, as over A♭7 in C minor.
            let third = (root + 3) % 12, seventh = (root + 11) % 12, below = kinds.contains(7) && own.contains((root + 5) % 12) ? [(root + 6) % 12] : []
            return tones.union(own.subtracting((isDominant ? [third, seventh] : [third]) + below))
        }
        if isDominant { return by([0, 2, 4, 6, 7, 9, 10]) }
        if isMinor { return kinds.contains(11) ? by([0, 2, 3, 5, 7, 9, 11]) : by([0, 2, 3, 5, 7, 9, 10]) }
        return by([0, 2, 4, 6, 7, 9, 11])
    }

    /// A dominant whose root goes down a fifth to the next chord. Not the first step of a blues, which is home there with its seventh, nor one that goes down a half step: that has the Lydian dominant scale.
    static func leadsHome(_ progression: Progression, _ index: Int) -> Bool {
        let own = progression.chords[index]
        return own.isDominant && own.falls(to: progression.chords[(index + 1) % progression.chords.count]) && !(progression.group == .blues && own.semitones == 0)
    }

    /// How an exercise with a line to copy goes: heard first, copied so many times, one's own so many times; the app plays along.
    /// `tunes`: how often a tune is played first; `writes`: it stands on the staff meanwhile.
    /// `step`: before one's own an idea is copied, once with the app and once alone, or changed the second time.
    /// `notes`: of each chord so many, where its notes are asked for.
    struct Plan { var listens = true, matches = 1, frees = 1, along = true, rest = 3, tunes = 1, writes = true, step = SoloStep.own, change = SoloChange.rhythm, notes = 0 }

    /// `turn`: which motif, or how the app's phrases go.
    init(_ progression: Progression, _ way: SoloWay, in key: MusicKey, bars least: Int = 16, turn: Int = 0, chords plays: Bool = true, bass low: Bool = true, plan: Plan? = nil, idea: Idea? = nil, count: Int = 4, on room: Room = .whole) {
        let once = max(1, Int((4 / Double(progression.bars)).rounded(.up)))
        notes = way == .tones ? plan?.notes ?? 0 : 0
        var plan = way == .fours && plan?.step ?? .own == .own ? nil : plan
        if let step = plan?.step, step != .own { (plan!.matches, plan!.frees, self.step) = (1, 1, step) }
        let rounds = plan.map { max(1, $0.matches + $0.frees) * once } ?? max(1, Int((Double(way == .fours ? max(16, least) : least) / Double(progression.bars)).rounded(.up)))
        let all = Array(repeating: progression.chords, count: rounds).flatMap { $0 }
        // Where the app plays first nothing is counted off: the player comes in after its four bars.
        (self.progression, self.way, self.key, self.count, lead, bar, pulse) = (progression, way, key, count, way == .fours ? 0 : Double(count), 4, 1)
        // Eight bars, or two turns of the fours, at least.
        bars = progression.bars * rounds
        var moments: [Moment] = [], at = 0.0
        // Two that fit over nearly all chords of the key: its fifth, and the note above it, in minor the one below.
        let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, few = Set([7, key.isMinor ? 5 : 9].map { (home + $0) % 12 })
        for (number, chord) in all.enumerated() {
            let to = at + Double(chord.beats), symbol = chord.symbol(in: key), place = number % progression.chords.count
            moments.append(Self.moment(place, of: progression.chords, in: key, moves: progression.group == .moving, from: at, to: to, symbol: symbol, isBlues: progression.group == .blues, few: way == .few ? few : nil,
                                       isAltered: way == .altered && Self.leadsHome(progression, place)))
            at += Double(chord.beats)
        }
        self.moments = moments
        let isJazz = [.jazz, .jazzMinor, .blues].contains(progression.group)
        isSwung = isJazz
        var motif = way == .motif ? Self.motifs[turn % Self.motifs.count] : nil
        if way == .motif, case .bar(let own, _)? = idea?.kind { motif = own }
        self.motif = motif
        var backing: [Note] = []
        if plays, let voicing = [Voicing.rootless, .left, .close].first(where: { $0.suits(progression) }), let hands = voicing.voiced(progression.chords, in: key, start: 0) {
            backing += Self.chords(moments, Self.fitting(moments, hands.map { $0.flatMap { $0 }.map(\.key) }, progression.chords, way), isJazz: isJazz)
        }
        if low { backing += Self.bass(moments, all.map { ($0, $0.low(in: key)) }, all.map { $0.bass != nil }, isJazz: isJazz) }
        guard let plan else {
            self.backing = backing
            phrases = way == .fours ? Self.phrases(moments, bars, turn, room.window(60...84)) : []
            return
        }
        let round = Double(4 * once * progression.bars), some = moments.filter { $0.from < round }, most = notes, own = idea.flatMap { Self.line($0, some, once * progression.bars, way, in: key, notes: most) }
        var line = own ?? Self.line(some, once * progression.bars, way, motif, turn, room, notes: most)
        if own != nil { source = idea?.source }
        if step == .change {
            change = plan.change
            // Over the first chord alone; the player takes it to the others.
            if change == .place { line = line.filter { $0.on < 4 }.map { Note(key: $0.key, on: $0.on, off: min($0.off, 4), force: $0.force) } }
        }
        (self.round, self.line, rest) = (round, line, Double(plan.rest))
        (copied, lead, listened) = (round * Double(plan.matches), (plan.listens ? round : 0) + Double(count), plan.listens ? round : 0)
        func moved(_ notes: [Note], _ beats: Double) -> [Note] { notes.map { Note(key: $0.key, on: $0.on + beats, off: $0.off + beats, force: $0.force) } }
        // Before the first bar it sounds as it will; then the beats are counted without it.
        self.backing = (plan.listens ? moved(backing.filter { $0.on < round }, -lead) : []) + backing
        phrases = (plan.listens ? moved(line, -lead) : []) + (plan.along ? (0..<plan.matches).flatMap { moved(line, round * Double($0)) } : [])
    }

    /// What fits over a chord, by those around it. `few`: only these, where they do; `isBlues`, `isAltered`: as the player hears it.
    static func moment(_ index: Int, of chords: [Numeral], in key: MusicKey, moves: Bool = false, from: Double, to: Double, symbol: String, isBlues: Bool, few: Set<Int>? = nil, isAltered: Bool = false) -> Moment {
        let chord = chords[index], root = chord.root(in: key), low = Sheet.Pitch(step: 28 + root.letter, alter: root.alter).key, kinds = chord.type.intervals.map(\.semitones)
        func classes(_ steps: [Int]) -> Set<Int> { Set(steps.map { ($0 + low) % 12 }) }
        let third = kinds.first { (3...5).contains($0) } ?? kinds[1], seventh = kinds.first { (9...11).contains($0) }
        var (scale, more) = Self.scales(chords, index, in: key, moves: moves)
        // In a blues the notes of its scale fit from the first bar to the last, and are marked over the three main chords.
        if isBlues {
            let blues = [0, 3, 5, 6, 7, 10].map { (home(key) + $0) % 12 }
            if [0, 5, 7].contains(chord.semitones) {
                if kinds == [0, 4, 7, 10], !key.isMinor { scale = classes([0, 2, 4, 5, 7, 9, 10]) }
                scale.formUnion(blues)
            } else { more.formUnion(blues) }
        }
        var tones = classes(kinds), altered: Set<Int> = []
        if let few {
            // Where neither fits, as over a chord from another key, the root and the fifth of the chord.
            let own = few.intersection(scale)
            (tones, scale, more) = own.isEmpty ? (classes([0, 7]), classes([0, 7]), []) : (own, own, [])
        } else if isAltered {
            (tones, scale, more, altered) = (classes([0, 4, 10]), classes([0, 1, 3, 4, 6, 8, 10]), [], classes([1, 3, 6, 8]))
        }
        return Moment(from: from, to: to, symbol: symbol, numeral: chord.text, root: low % 12, tones: tones, guide: classes([third] + (seventh.map { [$0] } ?? [])), scale: scale, more: more, altered: altered)
    }

    /// What sounds fits, too: in place of a 9 that the key has not the root, over a dominant the low 9 or 13. The keys of each moment.
    static func fitting(_ moments: [Moment], _ hands: [[Int]], _ chords: [Numeral], _ way: SoloWay) -> [[Int]] {
        moments.enumerated().map { index, moment in
            let isDominant = chords[index % chords.count].isDominant, open = way == .few ? Set(0..<12) : moment.scale.union(moment.more).union(way == .altered ? moment.scale : moment.tones)
            return Set(hands[index % hands.count].map { key in open.contains(key % 12) ? key : key - (isDominant ? 1 : 2) }).sorted()
        }
    }

    /// Held in songs, anew in each bar; on one and on the second half of two in jazz. `hands`: the keys of each chord, once round.
    static func chords(_ moments: [Moment], _ hands: [[Int]], isJazz: Bool, bar: Double = 4) -> [Note] {
        moments.enumerated().flatMap { index, moment -> [Note] in
            var out: [Note] = [], start = moment.from
            while start < moment.to {
                let end = min(moment.to, ((start / bar).rounded(.down) + 1) * bar)
                let strokes = !isJazz ? [(start, end - 0.1)] : end - start > 2 ? [(start, start + 1.3), (start + 1.5, start + 1.9)] : [(start, start + 0.9 * min(1, end - start))]
                for (on, off) in strokes { out += hands[index % hands.count].map { Note(key: $0, on: on, off: off, force: 0.8) } }
                start = end
            }
            return out
        }
    }

    /// Root and fifth in turns, or in jazz a walking bass. `lows`: the chords and their lowest notes; `isLow`: another one than the root.
    static func bass(_ moments: [Moment], _ lows: [(chord: Numeral, low: (letter: Int, alter: Int))], _ isLow: [Bool], isJazz: Bool, bar: Double = 4, pulse: Double = 1) -> [Note] {
        let roots = lows.map { own -> Int in let low = 36 + (Sheet.Pitch(step: own.low.letter, alter: own.low.alter).key + 8) % 12 - 8; return low < 33 ? low + 12 : low }
        let stroke = pulse > 1 ? pulse : bar == 3 ? 3 : 2
        var out: [Note] = []
        for (index, moment) in moments.enumerated() {
            let isLow = isLow[index % isLow.count], kinds = isLow ? [0, 12] : lows[index].chord.type.intervals.map(\.semitones), root = roots[index], next = roots[(index + 1) % roots.count], length = moment.to - moment.from
            let fifth = !moment.altered.isEmpty ? 6 : kinds.first { (6...8).contains($0) } ?? (isLow ? 0 : 7), third = kinds.first { (3...5).contains($0) } ?? (isLow ? 0 : 4)
            if isJazz {
                // The chord's notes, and a half step to the next root.
                let beats = max(1, Int(length))
                for beat in 0..<beats {
                    let on = moment.from + Double(beat), isLast = beat == beats - 1
                    out.append(Note(key: isLast && beats > 1 ? next + (next > root ? -1 : 1) : root + [0, third, fifth, third, 0, fifth, 12, fifth][beat % 8], on: on, off: on + 0.92 * min(1, length), force: 1))
                }
            } else {
                for number in 0..<max(1, Int((length / stroke).rounded(.up))) {
                    let on = moment.from + stroke * Double(number)
                    out.append(Note(key: number % 2 == 0 ? root : root + (root + fifth > 50 ? fifth - 12 : fifth), on: on, off: on + stroke < moment.to + 0.01 ? on + (stroke - 0.1) : moment.to - 0.1, force: 1))
                }
            }
        }
        return out
    }

    /// The app plays, and the player answers: by the line that is to be copied, or by four bars after its own.
    var isAnswered: Bool { copied > 0 || way == .fours }
    /// In free tempo the app plays up to this beat, and then the player has all the time.
    var opens: Double { way == .fours ? stride(from: 0, to: beats, by: 4).first(where: isUsers) ?? 0 : 0 }

    /// What is asked at a beat.
    enum Stage { case count, listen, copy, own, app }
    func stage(at beat: Double) -> Stage {
        if beat < 0 { return beat >= -modelled ? .copy : isHeard && beat < listened - lead ? .listen : .count }
        return way == .fours && step == .own ? isUsers(beat) ? .own : .app : beat < copied || step == .copy ? .copy : .own
    }

    /// The beats left before the user's part: those that are counted, or as many at the end of the app's four bars.
    func left(at beat: Double) -> Int? {
        let isBefore = beat < -modelled, next = isBefore ? -modelled : 16 * ((beat / 16).rounded(.down) + 1), left = Int(((next - beat) / pulse).rounded(.up))
        guard isBefore || beat >= 0 && !isUsers(beat), next < beats, isUsers(next), left <= (isBefore ? count : min(16, count)) else { return nil }
        return left
    }

    /// A line to copy, of the notes that this way of playing asks for: few notes, the same rhythm in each bar, and small steps from one to the next.
    private static func line(_ moments: [Moment], _ bars: Int, _ way: SoloWay, _ motif: Motif?, _ turn: Int, _ room: Room, notes: Int = 0) -> [Note] {
        // A motif goes on from its first note, farther up than down.
        let window = room.window(62...81, under: way == .motif ? 3 : 0, over: way == .motif ? 8 : 0), (low, high) = (window.lowerBound, window.upperBound), middle = (low + high + 1) / 2
        var out: [Note] = [], last = middle
        func moment(_ beat: Double) -> Moment { moments[moments.lastIndex { $0.from <= beat } ?? 0] }
        func nearest(_ classes: Set<Int>, not old: Int? = nil) -> Int {
            let open = window.filter { classes.contains($0 % 12) && $0 != old }
            // Back to the middle from the edges.
            return open.min { (abs($0 - last) + (abs($0 - middle) > 7 ? 3 : 0), $0) < (abs($1 - last) + (abs($1 - middle) > 7 ? 3 : 0), $1) } ?? last
        }
        let rhythms: [[Double]] = way == .few ? [[0, 1, 2], [0, 1.5, 2], [0, 0.5, 1, 2], [0, 1, 1.5, 2.5]] : way == .scale || way == .altered ? [[0, 1, 2, 3], [0, 1, 2], [0, 1, 1.5, 2], [0, 0.5, 1, 2]] : [[0, 2], [0, 1, 2], [0, 2, 3]], rhythm = rhythms[turn % rhythms.count]
        var isRising = true
        for bar in 0..<bars {
            let from = Double(4 * bar), isEnd = bar == bars - 1
            if way == .guide {
                for own in moments where own.from >= from && own.from < from + 4 || own.from < from && own.to > from {
                    last = nearest(own.guide)
                    out.append(Note(key: last, on: max(from, own.from), off: min(from + 4, own.to), force: 1.25))
                }
                continue
            }
            if let motif, way == .motif {
                let own = moment(from + motif.beats[0]), scale = (low - 12...high + 15).filter { own.scale.contains($0 % 12) }, begin = nearest(own.tones)
                let place = scale.firstIndex(of: begin)!
                for (index, beat) in motif.beats.enumerated() {
                    let to = index + 1 < motif.beats.count ? motif.beats[index + 1] : min(4, motif.end.rounded())
                    // Over a chord that came in the middle of the bar its nearest note.
                    let key = scale[place + motif.steps[index]], here = moment(from + beat), fits = here.scale.contains(key % 12) ? key : (-2...2).map { key + $0 }.filter { here.scale.contains($0 % 12) }.min { abs($0 - key) < abs($1 - key) }!
                    out.append(Note(key: room.isPart ? room.near(fits) : fits, on: from + beat, off: from + to, force: 1.25))
                }
                last = begin
                continue
            }
            let beats = !isEnd ? rhythm : moment(from + 2).altered.isEmpty ? [0] : [0, 2]
            for (index, beat) in beats.enumerated() {
                let own = moment(from + beat), isStrong = beat.truncatingRemainder(dividingBy: 2) == 0
                if way == .few {
                    // The same note some times, then the other one.
                    if out.isEmpty || !own.tones.contains(last % 12) { last = nearest(own.tones) } else if index == beats.count - 1, !isEnd { last = nearest(own.tones, not: last) }
                } else if notes > 0 {
                    // The root of each chord; of two notes the other one is its third or what stands there.
                    let two = own.guide.subtracting([own.root]).min().map { [own.root, $0] } ?? [own.root]
                    last = nearest([two[notes == 1 ? 0 : index % two.count]])
                } else if out.isEmpty { last = nearest(own.tones) } else if isStrong, !own.altered.isEmpty {
                    last = nearest(own.altered, not: last)
                } else if isStrong || way == .tones { last = nearest(own.tones, not: last) } else {
                    // A step up or down in the scale.
                    if last > high - 4 { isRising = false } else if last < low + 4 { isRising = true }
                    last = (1...3).map { isRising ? last + $0 : last - $0 }.first { own.scale.contains($0 % 12) } ?? nearest(own.scale, not: last)
                }
                out.append(Note(key: last, on: from + beat, off: from + (index + 1 < beats.count ? beats[index + 1] : 4), force: 1.25))
            }
        }
        return out
    }

    /// Eighths and quarters in the scale of each chord, with a note of the chord on each strong beat, by steps where they can be.
    private static func phrases(_ moments: [Moment], _ bars: Int, _ seed: Int, _ window: ClosedRange<Int>) -> [Note] {
        var state = UInt64(seed &* 7919 &+ 17), out: [Note] = [], last = (window.lowerBound + window.upperBound + 1) / 2
        func random(_ count: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(count))
        }
        let rhythms: [[Double]] = [[0, 1, 1.5, 2, 3], [0, 0.5, 1, 2, 2.5, 3], [0, 1, 2, 2.5, 3, 3.5], [0, 0.5, 1, 1.5, 2], [0, 1.5, 2, 3], [0.5, 1, 1.5, 2, 3]]
        for part in stride(from: 0, to: bars, by: 8) {
            for bar in part..<min(bars, part + 4) {
                let isEnd = bar == part + 3, rhythm = isEnd ? [0, 1, 2] : rhythms[random(rhythms.count)]
                for (index, beat) in rhythm.enumerated() {
                    let on = Double(4 * bar) + beat, moment = moments[moments.lastIndex { $0.from <= on } ?? 0], isStrong = beat.truncatingRemainder(dividingBy: 2) == 0
                    let open = window.filter { (isStrong ? moment.tones : moment.scale).contains($0 % 12) && $0 != last }
                    let near = open.sorted { (abs($0 - last), $0) < (abs($1 - last), $1) }
                    // Mostly the nearest ones, back to the middle from the edges.
                    let back = last > window.upperBound - 4 ? near.first { $0 < last } : last < window.lowerBound + 3 ? near.first { $0 > last } : nil, key = back ?? near[random(min(near.count, index == 0 ? 4 : 2))]
                    let next = index + 1 < rhythm.count ? Double(4 * bar) + rhythm[index + 1] : Double(4 * bar) + (isEnd ? 3.5 : 4)
                    out.append(Note(key: key, on: on, off: next - 0.05, force: 1.25))
                    last = key
                }
            }
        }
        return out
    }

    /// A beat as it sounds: the second eighth of a beat later in swing.
    static func swung(_ beat: Double, _ swing: Int) -> Double {
        let whole = beat.rounded(.down), part = beat - whole, share = Double(swing) / 100
        return whole + (part < 0.5 ? part * 2 * share : share + (part - 0.5) * 2 * (1 - share))
    }
    /// The other way round.
    static func straight(_ beat: Double, _ swing: Int) -> Double {
        let whole = beat.rounded(.down), part = beat - whole, share = Double(swing) / 100
        return whole + (part < share ? part / (2 * share) : 0.5 + (part - share) / (2 * (1 - share)))
    }

    // MARK: What fits

    /// `end`: when the key came up.
    struct Hit: Equatable { let key: Int, beat: Double; var end: Double? }
    /// `fits`: of each note that was played, 1, or 0. `right` and `count`: what the way asks for. `wrong`: the beats of all that takes something from
    /// it, and `half`: of what still counts a half.
    struct Result {
        var fits: [Double], right = 0.0, count = 0, text = "", wrong: [Double] = [], half: [Double] = []
        /// Of the line that was to be copied, alone.
        var line: Double?
        var share: Double { count == 0 ? 1 : right / Double(count) }
    }

    /// A note just before a new chord may belong to it already, and one just after it to the one before.
    private func near(_ beat: Double) -> [Moment] {
        let at = moment(at: beat), own = moments[at]
        return [own] + (at + 1 < moments.count && own.to - beat <= 0.55 ? [moments[at + 1]] : []) + (at > 0 && beat - own.from <= 0.15 ? [moments[at - 1]] : [])
    }

    func fits(_ key: Int, at beat: Double) -> Bool { tune != nil && isTune(key, at: beat) || near(beat).contains { (way == .tones ? $0.tones : $0.scale.union($0.more)).contains(key % 12) } }

    /// The colour of a key as it goes down, after the ones before: what it counts for at the end.
    func mark(_ key: Int, at beat: Double, after hits: [Hit]) -> Mark {
        func of(_ copy: [Hit], _ starts: [Double], until end: Double = .infinity) -> Mark {
            let own = matched(copy + [Hit(key: key, beat: beat)], starts, until: end).fits.last!
            return own == 1 ? .right : own > 0 ? .off : .wrong
        }
        // Over a song its first bars are played back before it begins.
        if modelled > 0, beat <= -early { return of(hits.filter { $0.beat <= -early }, [-modelled], until: modelled) }
        if copied > 0, beat < border { return of(hits.filter { $0.beat < border }, Array(stride(from: 0, to: copied, by: round))) }
        if step == .copy { return of(hits.filter { $0.beat >= border }, [copied]) }
        return fits(key, at: max(0, beat)) ? .right : .wrong
    }

    /// Where the user's own begins: a little before the bar, but after the last note of what is copied.
    var border: Double { copied - edge(round) }

    /// What is said at the end. `beat` of a hit without swing.
    /// `isWritten`: the line stands on the staff. By ear the keys were red or yellow as they went down, and nothing tells where in the line it was.
    func judged(_ hits: [Hit], isWritten: Bool = true) -> Result {
        if tune != nil { return judged(song: hits) }
        if step != .own { return judged(step: hits, isWritten: isWritten) }
        guard round > 0 else { return judged(own: hits, from: 0) }
        let hits = hits.filter { $0.beat > -0.55 && $0.beat < beats }, border = copied == 0 ? -1 : border, own = hits.filter { $0.beat >= border }
        var parts: [Double] = [], words: [String] = []
        let (fits, met, asked, wrong, half, flaws) = matched(hits.filter { $0.beat < border }, copied > 0 ? Array(stride(from: 0, to: copied, by: round)) : [])
        if copied > 0 {
            parts.append(met / Double(max(1, asked + fits.filter { $0 == 0 }.count)))
            words.append("the line: \(Int(met.rounded(.down))) of \(asked) notes")
            if isWritten, let flaw = named(flaws) { words.append(flaw) }
        }
        var result = Result(fits: fits, wrong: wrong, half: half, line: parts.first)
        if beats > copied {
            let gaps = gaps(own, from: copied), rest = judged(own: own, from: copied)
            parts.append(1 - gaps.beats / (beats - copied))
            words.append(own.isEmpty ? "nothing of your own" : gaps.count == 0 ? "your own without a gap" : "\(gaps.count) gap\(gaps.count == 1 ? "" : "s") in your own")
            if !own.isEmpty {
                parts.append(rest.count == 0 ? 0 : rest.right / Double(rest.count))
                words.append(rest.text)
            }
            result.fits += rest.fits
            result.wrong += gaps.at + rest.wrong
            result.half += rest.half
        }
        result.count = max(1, asked + own.count)
        result.right = parts.reduce(0, +) / Double(max(1, parts.count)) * Double(result.count)
        result.text = words.joined(separator: " · ")
        return result
    }

    /// Which notes are those of the line, each time that it is asked from one of `starts` on; what was met, and how many notes there were. What was not right stands by its beats:
    /// `wrong` is missing or not in the line, `half` early or late; and in words, one after the other.
    func matched(_ copy: [Hit], _ starts: [Double], until end: Double = .infinity) -> (fits: [Double], met: Double, asked: Int, wrong: [Double], half: [Double], flaws: [String]) {
        var fits = copy.map { _ in 0.0 }, met = 0.0, asked = 0, flaws: [(at: Double, text: String)] = []
        guard let begin = starts.first else { return (fits, met, asked, [], [], []) }
        for start in starts {
            for note in line where note.on < end {
                asked += 1
                let at = start + note.on
                // In any octave.
                let near = copy.indices.filter { fits[$0] == 0 && (copy[$0].key - note.key) % 12 == 0 && abs(copy[$0].beat - at) <= 0.7 }
                guard let best = near.min(by: { abs(copy[$0].beat - at) < abs(copy[$1].beat - at) }) else { flaws.append((at, "missing")); continue }
                fits[best] = abs(copy[best].beat - at) <= 0.35 ? 1 : 0.5
                met += fits[best]
                if fits[best] < 1 { flaws.append((at, copy[best].beat < at ? "early" : "late")) }
            }
        }
        for index in fits.indices where fits[index] == 0 { flaws.append((max(begin, copy[index].beat), "not in the line")) }
        let half = flaws.filter { ["early", "late"].contains($0.text) }.map(\.at), wrong = flaws.filter { !["early", "late"].contains($0.text) }.map(\.at)
        // By its place, not by its name: the line may be found by ear.
        return (fits, met, asked, wrong, half, flaws.sorted { $0.at < $1.at }.map { own in
            let beat = (own.at - begin).truncatingRemainder(dividingBy: bar) / pulse
            return "bar \(Int((own.at - begin) / bar) + 1), the note \(beat == beat.rounded() ? "on" : "after") beat \(Int(beat) + 1) \(own.text)"
        })
    }

    /// What kept it from being perfect, one by name.
    func named(_ flaws: [String]) -> String? { flaws.first.map { $0 + (flaws.count > 1 ? "; \(flaws.count - 1) more" : "") } }

    /// Silences that are longer than they may be, by how much in all, and the chords that they lie over, by their beats.
    func gaps(_ hits: [Hit], from: Double, to end: Double? = nil) -> (count: Int, beats: Double, at: [Double]) {
        let end = end ?? beats
        func over(_ begin: Double, _ end: Double) -> [Double] { moments.filter { $0.to > begin && $0.from < end }.map { max(begin, $0.from) } }
        guard !hits.isEmpty else { return (1, end - from, over(from, end)) }
        var sounds = from, count = 0, sum = 0.0, at: [Double] = []
        func silent(until beat: Double) {
            let more = beat - sounds - rest
            if more > 0.2 { (count, sum, at) = (count + 1, sum + more, at + over(beat - more, beat)) }
        }
        for hit in hits.sorted(by: { $0.beat < $1.beat }) {
            silent(until: hit.beat)
            sounds = max(sounds, hit.end ?? hit.beat)
        }
        silent(until: end)
        return (count, sum, at)
    }

    /// Of each chord, and of each bar of a longer one, the notes that were played most stay, as many as are asked for; how many others there were.
    private func bounded(_ hits: [Hit], _ fits: inout [Double]) -> Int {
        var played: [Double: [Int: [Int]]] = [:]
        for index in hits.indices where fits[index] == 1 {
            guard let own = near(max(0, hits[index].beat)).first(where: { $0.tones.contains(hits[index].key % 12) }) else { continue }
            played[max(own.from, 4 * ((hits[index].beat + 0.3) / 4).rounded(.down)), default: [:]][hits[index].key % 12, default: []].append(index)
        }
        let others = played.values.flatMap { $0.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.dropFirst(notes).flatMap(\.value) }
        for index in others { fits[index] = 0 }
        return others.count
    }

    func judged(own hits: [Hit], from start: Double) -> Result {
        let hits = hits.filter { $0.beat > start - 0.55 && $0.beat < beats && isUsers(max(0, $0.beat)) }, moments = moments.filter { $0.from >= start }
        var fits = hits.map { self.fits($0.key, at: max(0, $0.beat)) ? 1.0 : 0 }
        // A half step on the way to a note that fits.
        if way != .tones {
            for index in fits.indices.dropLast() where fits[index] == 0 && fits[index + 1] == 1 && abs(hits[index].key - hits[index + 1].key) == 1 && hits[index + 1].beat - hits[index].beat <= 1.05 { fits[index] = 1 }
        }
        let many = notes > 0 ? bounded(hits, &fits) : 0
        /// The line between two beats: with both hands that of the right one, and of notes struck together the highest.
        /// `count`: so many notes are looked for. One that goes across the middle has them only with those below it: such a note is nearer to the one beside it in the line than to the
        /// one struck under it. A chord of the left hand stands in for no note that is missing.
        func line(_ from: Double, _ to: Double, count: Int? = nil) -> [(hit: Hit, fit: Double)] {
            func top(_ all: [(Hit, Double)]) -> [(hit: Hit, fit: Double)] {
                all.reduce(into: []) { line, own in
                    if let last = line.last, own.0.beat - last.hit.beat < 0.12 { if own.0.key > last.hit.key { line[line.count - 1] = own } } else { line.append(own) }
                }
            }
            let own = zip(hits, fits).filter { $0.0.beat >= from && $0.0.beat < to }, every = top(own), upper = top(own.filter { $0.0.key >= middle })
            guard !upper.isEmpty, let count, upper.count != count, every.count == count else { return upper.isEmpty ? every : upper }
            let isLine = every.indices.allSatisfy { index in
                let hit = every[index].hit
                guard hit.key < middle else { return true }
                let beside = [index - 1, index + 1].filter(every.indices.contains).map { abs(every[$0].hit.key - hit.key) }.min() ?? 0
                let under = own.filter { abs($0.0.beat - hit.beat) < 0.12 && $0.0.key < hit.key }.map { hit.key - $0.0.key }.min() ?? 13
                return beside < under
            }
            return isLine ? every : upper
        }
        var result = Result(fits: fits, right: fits.reduce(0, +), count: fits.count, wrong: zip(hits, fits).filter { $1 == 0 }.map { max(0, $0.0.beat) })
        let share = result.count == 0 ? "no notes" : "\(Int(result.right)) of \(result.count) notes fit"
        switch way {
        case .few, .tones, .scale, .fours, .half, .varied, .chorus: result.text = share + (many > 0 ? " · more than \(notes == 1 ? "one note" : "two notes") of a chord" : "")
        case .altered:
            // Each dominant asks for one of its altered notes, and every note that does not fit counts.
            let leading = moments.filter { !$0.altered.isEmpty }, plain = leading.filter { own in !line(own.from - 0.15, own.to - 0.1).contains { own.altered.contains($0.hit.key % 12) } }, met = leading.count - plain.count, wrong = fits.filter { $0 == 0 }.count
            (result.right, result.count) = (Double(met), max(1, leading.count + wrong))
            result.wrong += plain.map(\.from)
            result.text = "altered notes over \(met) of \(leading.count) dominants · \(share)"
        case .guide:
            // The first note of each chord counts, and every note that does not fit.
            var met = 0
            for own in moments {
                let begin = own.from - 0.55
                if let first = line(begin, min(own.to, own.from + 1.5)).first(where: { own.guide.contains($0.hit.key % 12) || $0.hit.beat >= own.from - 0.15 }), own.guide.contains(first.hit.key % 12) { met += 1 } else { result.wrong.append(own.from) }
            }
            let wrong = fits.filter { $0 == 0 }.count
            (result.right, result.count) = (Double(met), moments.count + wrong)
            result.text = "\(met) of \(moments.count) chords begin with a third or seventh · \(share)"
        case .motif:
            guard let motif else { break }
            // Only what is heard as the motif counts.
            result.wrong = []
            var points = 0.0, there = 0
            let bars = Int(start / 4)..<bars
            for bar in bars {
                let from = Double(4 * bar), line = line(from - 0.3, from + 3.7, count: motif.beats.count)
                func without() { result.wrong += moments.filter { $0.to > from && $0.from < from + 4 }.map { max(from, $0.from) } }
                guard line.count == motif.beats.count else {
                    without()
                    continue
                }
                let isOnTime = zip(line, motif.beats).allSatisfy { abs($0.0.hit.beat - from - $0.1) <= 0.3 }
                let turns = zip(line, line.dropFirst()).map { ($1.hit.key - $0.hit.key).signum() }, wanted = zip(motif.steps, motif.steps.dropFirst()).map { ($1 - $0).signum() }
                guard isOnTime else {
                    without()
                    continue
                }
                there += 1
                if turns != wanted { result.half.append(from) }
                result.wrong += line.filter { $0.fit == 0 }.map { max(0, $0.hit.beat) }
                points += (turns == wanted ? 1 : 0.5) * (line.allSatisfy { $0.fit == 1 } ? 1 : 0.5)
            }
            (result.right, result.count) = (points, bars.count)
            result.text = "the motif in \(there) of \(bars.count) bars · \(share)"
        }
        return result
    }

    /// Enough was played to say something: a note for every two bars, at least.
    func isPlayed(_ hits: [Hit]) -> Bool { 2 * hits.filter { $0.beat > -early && isUsers(max(0, $0.beat)) }.count >= (change == .place && step == .change ? bars / 2 : way == .fours && step == .own ? bars / 2 : bars) }

    /// For the staff: the tune, the line to copy, else the motif on the first chord, one bar.
    var written: Sheet? {
        if tune != nil { return score }
        if !line.isEmpty { return sheet(line, bars: Int(round / 4)) }
        guard let motif, let first = moments.first else { return nil }
        let scale = (60...96).filter { first.scale.contains($0 % 12) }
        guard let begin = scale.firstIndex(where: { first.tones.contains($0 % 12) && $0 >= (motif.steps.min()! < 0 ? 64 : 60) }) else { return nil }
        return sheet(motif.beats.indices.map { index in
            Note(key: scale[min(scale.count - 1, max(0, begin + motif.steps[index]))], on: motif.beats[index], off: index + 1 < motif.beats.count ? motif.beats[index + 1] : min(4, motif.end.rounded()), force: 1)
        }, bars: 1)
    }

    private func sheet(_ notes: [Note], bars: Int) -> Sheet {
        var sheet = Sheet()
        sheet.isMinor = key.isMinor
        for bar in 0..<bars {
            var voice = Sheet.Voice(staff: 0), at = 0
            func fill(_ ticks: Int, _ pitches: [Sheet.Pitch]) {
                var left = ticks
                while left > 0 {
                    let length = Sheet.Length.filling(left)
                    left -= Int(length.plain)
                    voice.events.append(Sheet.Event(pitches: pitches.map { var own = $0; own.isTied = left > 0; return own }, length: length))
                }
            }
            for note in notes where Int(note.on / 4) == bar {
                let on = Int((note.on - Double(4 * bar)) * 480), end = min(1920, Int((note.off - Double(4 * bar)) * 480))
                if on > at { fill(on - at, []) }
                fill(end - on, [Self.pitch(note.key, in: key, progression.chords[moment(at: note.on) % progression.chords.count])])
                at = end
            }
            if at == 0 { voice.events = [Sheet.Event(length: Sheet.Length(type: 0))] } else if at < 1920 { fill(1920 - at, []) }
            sheet.bars.append(Sheet.Bar(voices: [voice, Sheet.Voice(staff: 1, events: [Sheet.Event(length: Sheet.Length(type: 0))])], time: bar == 0 ? Sheet.Time() : nil, sharps: bar == 0 ? key.sharps : nil))
        }
        return sheet
    }

    /// A key written as a note of the key, or of the chord.
    static func pitch(_ number: Int, in key: MusicKey, _ chord: Numeral) -> Sheet.Pitch {
        let order = [3, 0, 4, 1, 5, 2, 6], changed = key.sharps > 0 ? order.prefix(key.sharps) : order.suffix(-key.sharps), root = chord.root(in: key)
        let own = (0..<7).map { ($0, changed.contains($0) ? key.sharps.signum() : 0) }, low = Sheet.Pitch(step: 28 + root.letter, alter: root.alter)
        let chords = chord.type.intervals.map { interval -> (Int, Int) in
            let step = low.step + interval.letters, plain = Sheet.Pitch(step: step, alter: 0)
            return (step % 7, low.key + interval.semitones - plain.key)
        }
        for (letter, alter) in chords + own + (0..<7).map({ ($0, key.sharps < 0 ? -1 : 1) }) + (0..<7).map({ ($0, 0) }) {
            for octave in 3...8 { let pitch = Sheet.Pitch(step: 7 * octave + letter, alter: alter); if pitch.key == number { return pitch } }
        }
        return Sheet.Pitch(step: 28, alter: 0)
    }
}
