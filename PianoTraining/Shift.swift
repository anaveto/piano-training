import Foundation

/// Transposing by ear: something is heard in one key and played in another. What is asked is made in both keys by the functions of the other trainings by ear.
enum Shift {
    /// Tunes that begin within five fingers, the first forty; phrases by their level; whole tunes within an octave; eight bars with I and V, then with IV; rows of
    /// chords; both hands; and songs.
    static let items = ranked.map(\.item)
    /// How hard each of them is.
    static let heights = Dictionary(ranked.map { ($0.item, $0.level) }) { one, _ in one }
    private static let ranked: [(level: Double, item: String)] = {
        var all: [(level: Double, item: String)] = []
        for (rank, own) in openings.prefix(40).enumerated() { all.append((1 + 0.12 * Double(rank), "familiar:\(own.id)")) }
        for level in 1...Phrase.levels { all.append((1.5 + 0.9 * Double(level), "phrase:\(level)")) }
        for (rank, id) in narrow.enumerated() { all.append((5 + 0.1 * Double(rank), "memory:\(id)")) }
        for (rank, id) in simple.enumerated() { all += [(6 + 0.1 * Double(rank), "bassed:\(id)"), (6.5 + 0.1 * Double(rank), "chorded:\(id)")] }
        for (rank, id) in rows.enumerated() { all.append((7 + 0.12 * Double(rank), "row:\(id)")) }
        for level in stride(from: 1, through: both, by: 1) { all.append((8 + 1.1 * Double(level), "both:\(level)")) }
        for (rank, id) in songs.enumerated() { all.append((10 + 0.1 * Double(rank), "song:\(id)")) }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element)
    }()

    // MARK: The music for it

    /// How tunes begin that stay within five fingers there, the easy ones first, and among those the folk songs that most people know.
    static let openings: [(id: String, phrase: Phrase)] = LeadBook.shared.tunes.compactMap { tune in opening(tune).map { (tune, $0) } }
        .map { tune, phrase in (id: tune.id, phrase: phrase, level: phrase.level - (tune.by.localizedCaseInsensitiveContains("traditional") ? 3 : 0)) }
        .sorted { ($0.level, $0.id) < ($1.level, $1.id) }.map { ($0.id, $0.phrase) }
    static func opening(_ tune: Tune) -> Phrase? {
        guard let song = tune.song, let first = song.parts.first else { return nil }
        let tonic = Question.tonic(MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), from: 60), own = song.written.filter { first.contains($0.start) }
        guard (4...14).contains(own.count), let begin = own.first?.start else { return nil }
        let steps = own.map(\.note.step), keys = own.map(\.note.key)
        guard steps.max()! - steps.min()! <= 4, keys.max()! - keys.min()! <= 7, Set(keys).count > 2 else { return nil }
        return Phrase(title: "“\(tune.title)”", isMinor: tune.minor, notes: own.map { Phrase.Note(letters: $0.note.step - tonic.step, semitones: $0.note.key - tonic.key, start: $0.start - begin, length: min(960, $0.end - $0.start)) }, swing: Phrase.swing(song.swing, at: begin))
    }

    /// Whole tunes that stay within an octave.
    private static let narrow: [String] = WholeTunes.all.map(\.id).filter { id in
        let keys = LeadBook.shared.named[id]?.song?.line.map(\.key) ?? []
        return !keys.isEmpty && keys.max()! - keys.min()! <= 12
    }
    /// Extracts whose chords are I and V, then those with IV as well, of each tune the first one, in the order of the tunes.
    private static let simple: [String] = {
        let places = Dictionary(uniqueKeysWithValues: WholeTunes.all.enumerated().map { ($1.id, $0) })
        var all: [(count: Int, place: Int, id: String)] = []
        for tune in LeadBook.shared.tunes {
            for count in 2...3 {
                let fits = tune.extracts.enumerated().first { _, own in
                    let roots = Set(own.bars.flatMap(\.c).map { $0.semitones % 12 })
                    return own.bars.count >= 4 && roots == (count == 2 ? [0, 7] : [0, 5, 7])
                }
                if let (number, own) = fits { all.append((count, places[tune.id] ?? places.count, "\(tune.id)/\(own.number ?? number + 1)")) }
            }
        }
        return all.sorted { ($0.count, $0.place, $0.id) < ($1.count, $1.place, $1.id) }.map(\.id)
    }()
    /// By their use: V–I and I–IV first, then whole progressions.
    private static let rows: [String] = {
        let first = Progression.order(.both).filter { $0.group == .first && $0.chords.count > 1 }, others = Progression.order(.both).filter { $0.group != .first && $0.chords.count <= 8 }
        var met: Set<[String]> = []
        return (first + others.prefix(40)).filter { met.insert($0.chords.map(\.text)).inserted }.map(\.id)
    }()
    /// Two bars, then four.
    static let both = Library.isThere ? 8 : 0
    private static let songs: [String] = WholeTunes.all.map(\.id).filter { LeadBook.shared.named[$0]?.song?.count ?? 0 >= 16 }

    /// The tune of an item; an extract is named by its number behind a stroke.
    static func tune(_ item: String) -> Tune? { LeadBook.shared.named[String(Quiz.rest(item).prefix { $0 != "/" })] }
    /// The whole song, or the extract in two parts as if it were one.
    static func song(_ item: String) -> Song? {
        guard let tune = tune(item) else { return nil }
        guard let number = Quiz.rest(item).split(separator: "/").dropFirst().first.flatMap({ Int($0) }) else { return tune.song }
        guard let own = tune.extracts.enumerated().first(where: { ($1.number ?? $0 + 1) == number })?.element else { return nil }
        let whole = 1920 * own.time[0] / own.time[1]
        return Song(time: own.time, sharps: own.sharps, bars: own.bars, order: Array(own.bars.indices), phrases: [0, own.bars.count / 2 * whole], swing: own.swing)
    }

    // MARK: The keys

    /// The keys of one mode in the order of their use: C, G, F, D, E flat, B flat, A.
    static func used(_ keys: some Sequence<MusicKey>) -> [MusicKey] { keys.sorted { (MusicKey.uses[$1.rawValue], $0.rawValue) < (MusicKey.uses[$0.rawValue], $1.rawValue) } }

    private static func pitch(_ key: MusicKey) -> Int { Question.tonic(key, from: 60).key }
    static func isSame(_ one: MusicKey, _ other: MusicKey) -> Bool { pitch(one) == pitch(other) }

    /// Those of the same mode that are none of these, by their use; where there is none among `keys`, the five that music has most.
    static func others(than none: [MusicKey], among keys: [MusicKey]) -> [MusicKey] {
        func open(_ all: [MusicKey]) -> [MusicKey] { used(all.filter { key in key.isMinor == none[0].isMinor && !none.contains { isSame($0, key) } }) }
        let own = open(keys)
        return own.isEmpty ? Array(open((0..<30).map(MusicKey.init)).prefix(5)) : own
    }

    /// A key in which it is heard: another one of the same mode, as often as music has it.
    static func other(than key: MusicKey, among keys: [MusicKey]) -> MusicKey {
        let all = others(than: [key], among: keys)
        var place = Double.random(in: 0..<all.reduce(0) { $0 + MusicKey.uses[$1.rawValue] })
        return all.first { place -= MusicKey.uses[$0.rawValue]; return place < 0 } ?? all[0]
    }

    /// Each of these keys with those in which it may be heard, so many half steps away; any distance where none is given.
    static func pairs(_ heard: [MusicKey], _ keys: [MusicKey], _ far: Set<Int>) -> [(key: MusicKey, heard: MusicKey)] {
        keys.flatMap { key in heard.filter { $0.isMinor == key.isMinor && !isSame($0, key) && (far.isEmpty || far.contains(abs(distance($0, key)))) }.map { (key, $0) } }
    }

    /// "a whole step lower"; the nearer way.
    static func way(from: MusicKey, to: MusicKey) -> String {
        let off = distance(from, to), name = Quiz.sizes[abs(off)]
        return off == 0 ? "in the same key" : "a\(["o", "a", "e", "i", "u"].contains(name.prefix(1)) ? "n" : "") \(name) \(off > 0 ? "higher" : "lower")"
    }
    static func distance(_ from: MusicKey, _ to: MusicKey) -> Int {
        let off = ((pitch(to) - pitch(from)) % 12 + 12) % 12
        return off > 6 ? off - 12 : off
    }

    /// The key so many half steps higher, as music writes it.
    static func moved(_ key: MusicKey, by semitones: Int) -> MusicKey {
        let tonic = pitch(key) + semitones
        return used((key.isMinor ? 15..<30 : 0..<15).map(MusicKey.init)).first { (pitch($0) - tonic) % 12 == 0 } ?? key
    }

    /// The place of a chord in the key: I, V7, ii7, ♭VII; "I over 3" with the third note of the key in the bass. An added sixth is written out: I6 is a chord over its third.
    static func number(_ chord: Numeral, over bass: (letter: Int, semitones: Int)?) -> String {
        number(chord) + (bass.flatMap { ($0.semitones - chord.semitones) % 12 == 0 ? nil : " over \(Numeral.place($0.letter, $0.semitones, isMinor: false))" } ?? "")
    }
    static func number(_ chord: Numeral) -> String {
        let name = ["I", "♭II", "II", "♭III", "III", "IV", "♯IV", "V", "♭VI", "VI", "♭VII", "VII"][(chord.semitones % 12 + 12) % 12], type = chord.type.rawValue
        if type.hasPrefix("maj") { return name + type }
        if type == "aug" { return name + "+" }
        if type == "6" || type == "m6" { return (type == "6" ? name : name.lowercased()) + "(add6)" }
        if type.hasPrefix("dim") { return name.lowercased() + "°" + type.dropFirst(3) }
        if type == "m7♭5" { return name.lowercased() + "ø7" }
        return type.hasPrefix("m") ? name.lowercased() + type.dropFirst() : name + type
    }
}

extension Question {
    /// Asked in one key after it was heard in another. A tune is one that is known, or that is heard in both keys first.
    static func shifted(_ item: String, in key: MusicKey, heard: MusicKey, tempo: Int, given isGiven: Bool, on room: Room = .whole, _ library: Library = .shared) -> Question? {
        guard let kind = Quiz.kind(item), kind.isShift, !kind.isWhole, key.isMinor == heard.isMinor else { return nil }
        let rest = Quiz.rest(item)
        var made: Question?
        switch kind {
        case .familiar:
            guard let own = Shift.tune(item).flatMap(Shift.opening) else { return nil }
            made = Question(item: item, kind: kind, key: key)
            made!.take(own, 60 / Double(tempo), given: isGiven)
        case .phrase:
            guard let level = Int(rest) else { return nil }
            // Within an octave, or the keys that there are.
            let all = Phrase.all(level, minor: key.isMinor), most = min(12, room.keys - 1), narrow = all.indices.filter { index in
                let keys = all[index].notes.map(\.semitones)
                return keys.max()! - keys.min()! <= most
            }
            made = (narrow.randomElement() ?? all.indices.randomElement()).flatMap { Question("melody:\(level)", in: key, tempo: tempo, given: isGiven, phrase: $0) }
        case .row: made = Question("progression:\(rest)", in: key, tempo: tempo, given: isGiven)
        case .both:
            guard let level = Int(rest), level >= 1 else { return nil }
            made = level <= 4 ? .hands(item, bars: 2, middle: 0.6 + 0.7 * Double(level), most: 7 + 2 * level, in: key, tempo: tempo, given: isGiven, on: room, library)
                : .hands(item, bars: 4, middle: 1.7 + 0.8 * Double(level - 4), most: 13 + 3 * (level - 4), in: key, tempo: tempo, given: isGiven, on: room, library)
        default: return nil
        }
        guard var own = made else { return nil }
        (own.item, own.kind) = (item, kind)
        own.hear(in: heard)
        return own.asHeard == nil ? nil : own
    }

    /// It sounds in another key, the nearer way. `others`: what sounds in place of its own notes, in the key in which it is played.
    mutating func hear(in heard: MusicKey, _ others: [Sheet.Sounding]? = nil) {
        let off = -Shift.distance(heard, key), moved = (others ?? sounds).map { Sheet.Sounding(key: $0.key + off, on: $0.on, off: $0.off, velocity: $0.velocity) }
        guard moved.allSatisfy({ (21...108).contains($0.key) }) else { return }
        (heardIn, asHeard) = (heard, moved)
        // What is judged note by note can be played back first where it was heard.
        guard want == nil else { return }
        let from = Self.tonic(key, from: 60), to = Self.tonic(heard, from: from.key + off)
        func down(_ notes: [[Written]]) -> [[Written]] { notes.map { $0.map { Self.above(to, $0.step - from.step, $0.key - from.key) } } }
        var first = self, then = self
        (first.key, first.answer, first.given, first.may) = (heard, down(answer), down(given), may.map { Set($0.map { (($0 + off) % 12 + 12) % 12 }) })
        (first.sounds, first.asHeard, first.isAgain, then.isAgain) = (moved, nil, true, true)
        (first.goal, first.says) = ([then], "")
        back = [first]
    }

    /// What sounds before the answer: once or twice; something new in both keys, one after the other.
    func asked(isNew: Bool) -> [Sheet.Sounding] {
        guard let asHeard else { return sounds }
        let after = (asHeard.map(\.off).max() ?? 0) + 0.7
        return asHeard + (isNew ? sounds : hearings > 1 ? asHeard : []).map { Sheet.Sounding(key: $0.key, on: $0.on + after, off: $0.off + after, velocity: $0.velocity) }
    }

    /// The two keys, in words.
    var keys: String? {
        guard let heardIn else { return nil }
        if isAgain { return goal.isEmpty ? "Now \(way ?? "in \(key.full)")" : "First in \(key.full), as it was heard" }
        return "\(part?.isFromMemory == true ? "Known" : "Heard") in \(heardIn.full). Play it \(way ?? "in \(key.full)")."
    }
}
