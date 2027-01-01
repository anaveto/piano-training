import Foundation

/// What the user improvises with, from the narrowest choice to the widest.
enum SoloWay: String, Codable, CaseIterable, Identifiable {
    case few, tones, scale, guide, fours, motif, altered

    var id: String { rawValue }
    var name: String { ["few": "Two notes", "altered": "Altered scales", "tones": "Chord tones", "scale": "Scale of each chord", "guide": "Guide tones", "fours": "Trading fours", "motif": "A motif"][rawValue]! }
    var details: String {
        ["few": "only two notes, the same over nearly all chords: you only choose the rhythm", "altered": "over each dominant chord that leads home, its altered scale, with ♭9, ♯9, ♯11 and ♭13; over the others, their own scale",
         "tones": "only notes of the current chord", "scale": "all notes of the scale that goes with each chord; a half step on the way counts, too", "guide": "each new chord begins with its third or seventh on top; then any notes of its scale",
         "fours": "the app plays four bars, then you do", "motif": "a short motif in every bar, moved so that it fits the chord"][rawValue]!
    }
    var level: Double { [.few: -1.2, .altered: 4.5, .tones: 0, .scale: 1, .guide: 1.8, .fours: 2.4, .motif: 3][self]! }
    /// Two notes are for the beginning; altered scales need a dominant that leads home.
    func suits(_ progression: Progression) -> Bool {
        switch self {
        case .few: [.first, .major, .minor].contains(progression.group)
        case .altered: progression.chords.indices.contains { SoloExercise.leadsHome(progression, $0) }
        default: true
        }
    }
    var pace: Double { [.few: 1, .altered: 0.8, .tones: 1, .scale: 1, .guide: 0.9, .fours: 0.95, .motif: 0.85][self]! }
}

/// The settings of Improvisation.
struct Solo: Codable, Equatable {
    var progressions: Set = ["I-V-vi-IV"]
    var ways: Set = [SoloWay.tones]
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Technique.Order.fourths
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
    /// The automatic mode, as in Progressions.
    var chosen = false
    var first = 70
    var most = 120
    var step = 5
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0

    /// "I-V-vi-IV:tones", as they are listed.
    var groups: [String] { Progression.all.filter { progressions.contains($0.id) }.flatMap { own in SoloWay.allCases.filter { ways.contains($0) && $0.suits(own) }.map { "\(own.id):\($0.rawValue)" } } }

    var list: [(progression: Progression, way: SoloWay, key: MusicKey)] {
        groups.flatMap { group in
            let (progression, way) = Self.split(group)!, open = Set(progression.keys), own = keys.intersection(open)
            return order.sorted(Array(own.isEmpty ? Set(keys.map(\.relative)) : own), minor: progression.isMinor).map { (progression, way, $0) }
        }
    }

    /// "I-V-vi-IV:tones:7", the last number the key: the frequent progressions, the narrow choices and the keys that occur most first.
    func items(_ source: ChordSource = .both) -> [String] {
        let every = chosen && !groups.isEmpty ? Set(groups) : nil
        var all: [(level: Double, item: String)] = []
        for (own, level) in Progression.ladder(source) {
            for way in SoloWay.allCases where way.suits(own) {
                let group = "\(own.id):\(way.rawValue)"
                if let every, !every.contains(group) { continue }
                let open = own.keys.filter { !chosen || keys.contains($0) || keys.contains($0.relative) && keys.isDisjoint(with: own.keys) }
                for key in open.isEmpty ? own.keys : open { all.append((level + way.level + 0.35 * key.place, "\(group):\(key.rawValue)")) }
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }

    static func split(_ item: String) -> (progression: Progression, way: SoloWay)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count > 1, let progression = Progression.named[parts[0]], let way = SoloWay(rawValue: parts[1]) else { return nil }
        return (progression, way)
    }
    static func name(_ item: String) -> String? {
        guard let (progression, way) = split(item) else { return nil }
        return "\(progression.name ?? progression.title)\(Harmony.key(item).map { " in \($0.name)" } ?? ""), \(way.name.prefix(1).lowercased())\(way.name.dropFirst())"
    }
    static func pace(_ group: String) -> Double {
        guard let (progression, way) = split(group) else { return 1 }
        return way.pace * (progression.chords.contains { $0.beats < 4 } ? 0.75 : 1)
    }
}

/// A progression to improvise over in one key: which notes fit when, and what the app plays. All times in beats from the first bar on.
struct SoloExercise {
    struct Moment {
        let from: Double, to: Double
        let symbol: String, numeral: String
        /// Pitch classes: the chord, its third and seventh (of a triad the third alone), and its scale.
        let tones: Set<Int>, guide: Set<Int>, scale: Set<Int>
        /// What fits besides, and is not marked.
        var more: Set<Int> = []
        /// Of a dominant with its altered scale: the notes that make it one.
        var altered: Set<Int> = []
    }
    struct Note: Equatable { var key: Int, on: Double, off: Double, force: Double }
    /// A bar's rhythm, and the way it goes up and down in steps of the scale from its first note.
    struct Motif: Equatable { let beats: [Double], steps: [Int], end: Double }

    let progression: Progression, way: SoloWay, key: MusicKey
    let moments: [Moment]
    let bars: Int
    let backing: [Note]
    /// Of the fours: what the app plays, and in which bars.
    private(set) var phrases: [Note]
    let motif: Motif?
    let isSwung: Bool
    /// The line to copy, once round, its beats from 0 on; how many beats that is, how long it is copied, and how long the app plays or counts before the first bar.
    private(set) var line: [Note] = []
    private(set) var round = 0.0, copied = 0.0, lead = 4.0
    /// The beats that are counted before the first bar.
    let count: Int
    /// In beats: a longer silence is a gap.
    private var rest = 3.0
    /// The right hand's keys begin here, where both hands play: what lies below is not its line. On few keys there is one line, wherever it lies.
    var middle = 60

    /// What the app plays to be copied or answered lies on the keys as they are now.
    @MainActor mutating func lie(on room: Room) {
        let place = room.lying((line + phrases).map(\.key))
        for index in line.indices { line[index].key = place(line[index].key) }
        for index in phrases.indices { phrases[index].key = place(phrases[index].key) }
    }

    var beats: Double { Double(4 * bars) }
    /// Where something sounds first: the line that the app plays alone, or the first bar.
    var first: Double { isHeard ? -lead : 0 }
    func isUsers(_ beat: Double) -> Bool { way != .fours || Int(beat / 16) % 2 == 1 }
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
    private static func scale(_ chord: Numeral, in key: MusicKey) -> Set<Int> {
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
    struct Plan { var listens = true, matches = 1, frees = 1, along = true, rest = 3 }

    /// `turn`: which motif, or how the app's phrases go.
    init(_ progression: Progression, _ way: SoloWay, in key: MusicKey, bars least: Int = 16, turn: Int = 0, chords plays: Bool = true, bass low: Bool = true, plan: Plan? = nil, count: Int = 4, on room: Room = .whole) {
        let once = max(1, Int((4 / Double(progression.bars)).rounded(.up))), plan = way == .fours ? nil : plan
        let rounds = plan.map { max(1, $0.matches + $0.frees) * once } ?? max(1, Int((Double(way == .fours ? max(16, least) : least) / Double(progression.bars)).rounded(.up)))
        let all = Array(repeating: progression.chords, count: rounds).flatMap { $0 }
        // Where the app plays first nothing is counted off: the player comes in after its four bars.
        (self.progression, self.way, self.key, self.count, lead) = (progression, way, key, count, way == .fours ? 0 : Double(count))
        // Eight bars, or two turns of the fours, at least.
        bars = progression.bars * rounds
        var moments: [Moment] = [], at = 0.0
        // Two that fit over nearly all chords of the key: its fifth, and the note above it, in minor the one below.
        let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, few = Set([7, key.isMinor ? 5 : 9].map { (home + $0) % 12 })
        for (number, chord) in all.enumerated() {
            let root = chord.root(in: key), low = Sheet.Pitch(step: 28 + root.letter, alter: root.alter).key, kinds = chord.type.intervals.map(\.semitones)
            func classes(_ steps: [Int]) -> Set<Int> { Set(steps.map { ($0 + low) % 12 }) }
            let third = kinds.first { (3...5).contains($0) } ?? kinds[1], seventh = kinds.first { (9...11).contains($0) }
            var (scale, more) = Self.scales(progression.chords, number % progression.chords.count, in: key, moves: progression.group == .moving)
            // In a blues the notes of its scale fit from the first bar to the last, and are marked over the three main chords.
            if progression.group == .blues {
                let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, blues = [0, 3, 5, 6, 7, 10].map { (home + $0) % 12 }
                if [0, 5, 7].contains(chord.semitones) {
                    if kinds == [0, 4, 7, 10], !key.isMinor { scale = classes([0, 2, 4, 5, 7, 9, 10]) }
                    scale.formUnion(blues)
                } else { more.formUnion(blues) }
            }
            var tones = classes(kinds), altered: Set<Int> = []
            if way == .few {
                // Where neither fits, as over a chord from another key, the root and the fifth of the chord.
                let own = few.intersection(scale)
                (tones, scale, more) = own.isEmpty ? (classes([0, 7]), classes([0, 7]), []) : (own, own, [])
            } else if way == .altered, Self.leadsHome(progression, number % progression.chords.count) {
                (tones, scale, more, altered) = (classes([0, 4, 10]), classes([0, 1, 3, 4, 6, 8, 10]), [], classes([1, 3, 6, 8]))
            }
            moments.append(Moment(from: at, to: at + Double(chord.beats), symbol: chord.symbol(in: key), numeral: chord.text, tones: tones, guide: classes([third] + (seventh.map { [$0] } ?? [])), scale: scale, more: more, altered: altered))
            at += Double(chord.beats)
        }
        self.moments = moments
        let isJazz = [.jazz, .jazzMinor, .blues].contains(progression.group)
        isSwung = isJazz
        motif = way == .motif ? Self.motifs[turn % Self.motifs.count] : nil
        var backing: [Note] = []
        if plays, let voicing = [Voicing.rootless, .left, .close].first(where: { $0.suits(progression) }), let hands = voicing.voiced(progression.chords, in: key, start: 0) {
            for (index, moment) in moments.enumerated() {
                // What sounds fits, too: in place of a 9 that the key has not the root, over a dominant the low 9 or 13.
                let isDominant = all[index].isDominant, open = way == .few ? Set(0..<12) : moment.scale.union(moment.more).union(way == .altered ? moment.scale : moment.tones)
                let keys = Set(hands[index % progression.chords.count].flatMap { $0 }.map(\.key).map { key in open.contains(key % 12) ? key : key - (isDominant ? 1 : 2) }).sorted()
                for start in stride(from: moment.from, to: moment.to, by: 4) {
                    let end = min(moment.to, start + 4)
                    // Held in songs; on one and on the second half of two in jazz.
                    let strokes = !isJazz ? [(start, end - 0.1)] : end - start > 2 ? [(start, start + 1.3), (start + 1.5, start + 1.9)] : [(start, start + 0.9)]
                    for (on, off) in strokes { backing += keys.map { Note(key: $0, on: on, off: off, force: 0.8) } }
                }
            }
        }
        if low {
            let roots = all.map { chord -> Int in let root = chord.low(in: key), low = 36 + (Sheet.Pitch(step: root.letter, alter: root.alter).key + 8) % 12 - 8; return low < 33 ? low + 12 : low }
            for (index, moment) in moments.enumerated() {
                let kinds = all[index].bass == nil ? all[index].type.intervals.map(\.semitones) : [0, 12], root = roots[index], next = roots[(index + 1) % roots.count], beats = Int(moment.to - moment.from)
                let isLow = all[index].bass != nil, fifth = !moment.altered.isEmpty ? 6 : kinds.first { (6...8).contains($0) } ?? (isLow ? 0 : 7), third = kinds.first { (3...5).contains($0) } ?? (isLow ? 0 : 4)
                for beat in 0..<beats {
                    let on = moment.from + Double(beat), isLast = beat == beats - 1
                    if isJazz {
                        // A walking bass: the chord's notes, and a half step to the next root.
                        backing.append(Note(key: isLast && beats > 1 ? next + (next > root ? -1 : 1) : root + [0, third, fifth, third, 0, fifth, 12, fifth][beat % 8], on: on, off: on + 0.92, force: 1))
                    } else if beat % 2 == 0 {
                        backing.append(Note(key: beat % 4 == 0 ? root : root + (root + fifth > 50 ? fifth - 12 : fifth), on: on, off: on + 1.9, force: 1))
                    }
                }
            }
        }
        guard let plan else {
            self.backing = backing
            phrases = way == .fours ? Self.phrases(moments, bars, turn, room.window(60...84)) : []
            return
        }
        let round = Double(4 * once * progression.bars), line = Self.line(moments.filter { $0.from < round }, once * progression.bars, way, motif, turn, room)
        (self.round, self.line, rest) = (round, line, Double(plan.rest))
        (copied, lead) = (round * Double(plan.matches), (plan.listens ? round : 0) + Double(count))
        func moved(_ notes: [Note], _ beats: Double) -> [Note] { notes.map { Note(key: $0.key, on: $0.on + beats, off: $0.off + beats, force: $0.force) } }
        // Before the first bar it sounds as it will; then the beats are counted without it.
        self.backing = (plan.listens ? moved(backing.filter { $0.on < round }, -lead) : []) + backing
        phrases = (plan.listens ? moved(line, -lead) : []) + (plan.along ? (0..<plan.matches).flatMap { moved(line, round * Double($0)) } : [])
    }

    /// The app plays the line before the beats are counted.
    var isHeard: Bool { lead > Double(count) }
    /// The app plays, and the player answers: by the line that is to be copied, or by four bars after its own.
    var isAnswered: Bool { copied > 0 || way == .fours }
    /// In free tempo the app plays up to this beat, and then the player has all the time.
    var opens: Double { way == .fours ? stride(from: 0, to: beats, by: 4).first(where: isUsers) ?? 0 : 0 }

    /// What is asked at a beat.
    enum Stage { case count, listen, copy, own, app }
    func stage(at beat: Double) -> Stage {
        if beat < 0 { return isHeard && beat < -Double(count) ? .listen : .count }
        return way == .fours ? isUsers(beat) ? .own : .app : beat < copied ? .copy : .own
    }

    /// The beats left before the user's part: those that are counted, or as many at the end of the app's four bars.
    func left(at beat: Double) -> Int? {
        guard count > 0, beat < 0 || !isUsers(beat) else { return nil }
        return (1...(way == .fours ? min(16, count) : count)).first { let next = beat.rounded(.down) + Double($0); return next >= 0 && next < beats && isUsers(next) }
    }

    /// A line to copy, of the notes that this way of playing asks for: few notes, the same rhythm in each bar, and small steps from one to the next.
    private static func line(_ moments: [Moment], _ bars: Int, _ way: SoloWay, _ motif: Motif?, _ turn: Int, _ room: Room) -> [Note] {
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

    func fits(_ key: Int, at beat: Double) -> Bool { near(beat).contains { (way == .tones ? $0.tones : $0.scale.union($0.more)).contains(key % 12) } }

    /// Where what is copied ends: a key just before it belongs to one's own.
    private var border: Double { copied == 0 ? -1 : copied - 0.3 }

    /// The colour of a key as it goes down, after the ones before: what it counts for at the end.
    func mark(_ key: Int, at beat: Double, after hits: [Hit]) -> Mark {
        guard round > 0, beat < border else { return fits(key, at: max(0, beat)) ? .right : .wrong }
        let own = copy(hits.filter { $0.beat < border } + [Hit(key: key, beat: beat)]).fits.last!
        return own == 1 ? .right : own > 0 ? .off : .wrong
    }

    /// The line as it was copied: what each key counts for, and in words which note was not right.
    private func copy(_ copy: [Hit]) -> (fits: [Double], met: Double, asked: Int, flaws: [String], wrong: [Double], half: [Double]) {
        var fits = copy.map { _ in 0.0 }, met = 0.0, asked = 0, flaws: [(at: Double, text: String)] = []
        guard copied > 0 else { return (fits, met, asked, [], [], []) }
        for start in stride(from: 0, to: copied, by: round) {
            for note in line {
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
        for index in fits.indices where fits[index] == 0 { flaws.append((max(0, copy[index].beat), "not in the line")) }
        let half = flaws.filter { ["early", "late"].contains($0.text) }.map(\.at), wrong = flaws.filter { !["early", "late"].contains($0.text) }.map(\.at)
        // By its place, not by its name: the line may be found by ear.
        return (fits, met, asked, flaws.sorted { $0.at < $1.at }.map { own in
            let beat = own.at.truncatingRemainder(dividingBy: 4)
            return "bar \(Int(own.at / 4) + 1), the note \(beat == beat.rounded() ? "on" : "after") beat \(Int(beat) + 1) \(own.text)"
        }, wrong, half)
    }

    /// What is said at the end. `beat` of a hit without swing.
    /// `isWritten`: the line stands on the staff. By ear the keys were red or yellow as they went down, and nothing tells where in the line it was.
    func judged(_ hits: [Hit], isWritten: Bool = true) -> Result {
        guard round > 0 else { return judged(own: hits, from: 0) }
        let hits = hits.filter { $0.beat > -0.55 && $0.beat < beats }, own = hits.filter { $0.beat >= border }, (fits, met, asked, flaws, wrong, half) = copy(hits.filter { $0.beat < border })
        var parts: [Double] = [], words: [String] = []
        if copied > 0 {
            parts.append(met / Double(max(1, asked + fits.filter { $0 == 0 }.count)))
            words.append("the line: \(Int(met.rounded(.down))) of \(asked) notes")
            // What kept it from being perfect, one by name.
            if isWritten, let first = flaws.first { words.append(first + (flaws.count > 1 ? "; \(flaws.count - 1) more" : "")) }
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

    /// Silences that are longer than they may be, by how much in all, and the chords that they lie over, by their beats.
    private func gaps(_ hits: [Hit], from: Double) -> (count: Int, beats: Double, at: [Double]) {
        func over(_ begin: Double, _ end: Double) -> [Double] { moments.filter { $0.to > begin && $0.from < end }.map { max(begin, $0.from) } }
        guard !hits.isEmpty else { return (1, beats - from, over(from, beats)) }
        var sounds = from, count = 0, sum = 0.0, at: [Double] = []
        func silent(until beat: Double) {
            let more = beat - sounds - rest
            if more > 0.2 { (count, sum, at) = (count + 1, sum + more, at + over(beat - more, beat)) }
        }
        for hit in hits.sorted(by: { $0.beat < $1.beat }) {
            silent(until: hit.beat)
            sounds = max(sounds, hit.end ?? hit.beat)
        }
        silent(until: beats)
        return (count, sum, at)
    }

    private func judged(own hits: [Hit], from start: Double) -> Result {
        let hits = hits.filter { $0.beat > start - 0.55 && $0.beat < beats && isUsers(max(0, $0.beat)) }, moments = moments.filter { $0.from >= start }
        var fits = hits.map { self.fits($0.key, at: max(0, $0.beat)) ? 1.0 : 0 }
        // A half step on the way to a note that fits.
        if way != .tones {
            for index in fits.indices.dropLast() where fits[index] == 0 && fits[index + 1] == 1 && abs(hits[index].key - hits[index + 1].key) == 1 && hits[index + 1].beat - hits[index].beat <= 1.05 { fits[index] = 1 }
        }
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
        case .few, .tones, .scale, .fours: result.text = share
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
    func isPlayed(_ hits: [Hit]) -> Bool { 2 * hits.filter { $0.beat > -0.55 && isUsers(max(0, $0.beat)) }.count >= (way == .fours ? bars / 2 : bars) }

    /// For the staff: the line to copy, else the motif on the first chord, one bar.
    var written: Sheet? {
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
