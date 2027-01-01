import Foundation
import os

/// A tune with chord symbols, cut into eight or four bars (tools/sight-reading/make-leads.py).
struct Tune: Decodable {
    /// A chord by its place in the key: letters and semitones above the tonic; its bass note the same way, where it is another one.
    struct Change: Decodable {
        let tick: Int, letter: Int, semitones: Int, type: ChordType, bass: (letter: Int, semitones: Int)?

        init(from decoder: Decoder) throws {
            var parts = try decoder.unkeyedContainer()
            (tick, letter, semitones) = (try parts.decode(Int.self), try parts.decode(Int.self), try parts.decode(Int.self))
            guard let type = ChordType(rawValue: try parts.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: parts, debugDescription: "chord") }
            self.type = type
            bass = parts.isAtEnd ? nil : (try parts.decode(Int.self), try parts.decode(Int.self))
        }
    }
    struct Bar: Decodable {
        /// Step, sign, type, dots, two numbers of a triplet, tied to the next; step -1 for a rest.
        let n: [[Int]], c: [Change]
    }
    /// `number`: its place in the tune, from 1 on, where parts that came again are left out (tools/sight-reading/same.py).
    /// `swing`: from which tick on it is swung, and what, see `Piece.Swing` (tools/sight-reading/swing.py); by the score, or by the style of the standard.
    struct Extract: Decodable { let time: [Int], sharps: Int, bars: [Bar], level: Double, number: Int?, swing: [[Int]]? }

    let id: String, title: String, by: String, year: String?, styles: [String], from: String, minor: Bool, extracts: [Extract]
    /// It is played even and swung, as ballads are: both are right (tools/sight-reading/swing.py).
    let either: Bool?

    var isSwung: Bool { extracts.contains { $0.swing?.contains { $0[1] > 0 } == true } }
    /// Two eighths are a beat of it.
    var canSwing: Bool { extracts.contains { $0.time[1] < 8 } }
    /// The tune of an extract without its chords. `swings`: whether it is swung, where the user says it.
    func line(_ number: Int, tempo: Int) -> Sheet { line(extracts[number], tempo: tempo) }
    func line(_ own: Extract, tempo: Int, swings: Bool? = nil) -> Sheet {
        let swing = swings.map { $0 ? [[0, 8]] : [] } ?? own.swing ?? [], time = Sheet.Time(beats: own.time[0], unit: own.time[1])
        var plain = Sheet()
        (plain.title, plain.composer, plain.tempo, plain.isMinor) = (title, by, tempo, minor)
        if either == true, swings == nil, swing.isEmpty, time.unit < 8 { plain.either = true }
        plain.bars = own.bars.enumerated().map { index, bar in
            let events = bar.n.map { n in
                Sheet.Event(pitches: n[0] < 0 ? [] : [Sheet.Pitch(step: n[0], alter: n[1], isTied: n[6] == 1)], length: Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]))
            }
            return Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: events)], time: index == 0 ? time : nil, sharps: index == 0 ? own.sharps : nil, swing: swing.first { $0[0] == index * time.ticks }?[1])
        }
        return plain
    }
}

/// All tunes in the app: every file NAME.leads.
final class LeadBook {
    static let shared = LeadBook()
    /// The public repository has none.
    static let isThere = Bundle.main.url(forResource: nil, withExtension: "leads") != nil
    let tunes: [Tune]
    /// Each extract: which tune, which of its extracts.
    let all: [(tune: Int, extract: Int)]
    let styles: [String]

    init(_ files: [URL] = Bundle.main.urls(forResourcesWithExtension: "leads", subdirectory: nil) ?? []) {
        let tunes = files.sorted { $0.lastPathComponent < $1.lastPathComponent }.flatMap { url -> [Tune] in
            do { return try JSONDecoder().decode([Tune].self, from: (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data) } catch {
                log.error("\(url.lastPathComponent, privacy: .public): \(error, privacy: .public)")
                return []
            }
        }
        self.tunes = tunes
        all = tunes.indices.flatMap { tune in tunes[tune].extracts.indices.map { (tune, $0) } }
        styles = Dictionary(grouping: tunes.flatMap(\.styles).filter { $0 != "Non-Music" }) { $0 }.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.map(\.key)
    }

    func id(_ index: Int) -> String {
        let tune = tunes[all[index].tune], place = all[index].extract
        return "\(tune.id)/\(tune.extracts[place].number ?? place + 1)"
    }
    func level(_ index: Int) -> Double { tunes[all[index].tune].extracts[all[index].extract].level }
    /// How many of its chords are not among these, "0:m7", in the key with so many sharps.
    func unread(_ index: Int, sharps: Int, _ reads: Set<String>) -> Int {
        let tune = tunes[all[index].tune], key = sharps * 7 + (tune.minor ? 9 : 0) + 84
        return Set(tune.extracts[all[index].extract].bars.flatMap(\.c).map { "\((key + $0.semitones) % 12):\($0.type.rawValue)" }).subtracting(reads).count
    }

    /// The extracts that were played right: their tune in Lead sheets, a phrase of it by ear, or as they are written in Transposition.
    static var known: Set<String> { Set(UserDefaults.standard.stringArray(forKey: "knownTunes") ?? []) }
    static func learn(_ id: String) { UserDefaults.standard.set(known.union([id]).sorted(), forKey: "knownTunes") }

    /// The chords on I, ii, IV and V as most tunes have them.
    private static let plain: [Int: Set<String>] = [0: ["", "6", "maj7", "m", "m7"], 2: ["m", "m7"], 5: ["", "6", "maj7", "m", "m7"], 7: ["", "7"]]

    /// The extracts for a step of Transposition: any, those with these degrees in the bass, all but one of them at least, or a tune on five notes.
    func takes(_ step: Transposing.Step) -> [Int] {
        all.indices.filter { index in
            let own = tunes[all[index].tune].extracts[all[index].extract]
            guard step.levels.contains(own.level) else { return false }
            if step.isKnown {
                let notes = own.bars.flatMap(\.n).filter { $0[0] >= 0 }.map { Sheet.Pitch(step: $0[0], alter: $0[1]) }, steps = notes.map(\.step), keys = notes.map(\.key)
                return Set(keys).count > 2 && steps.max()! - steps.min()! <= 4 && keys.max()! - keys.min()! <= 7
            }
            let chords = own.bars.flatMap(\.c)
            return step.degrees.isEmpty || Set(chords.map(\.semitones)).count >= max(2, step.degrees.count - 1) && chords.allSatisfy { chord in
                step.degrees.contains(chord.semitones) && chord.bass == nil && Self.plain[chord.semitones]?.contains(chord.type.rawValue) == true
            }
        }
    }
    func bars(_ index: Int) -> Int { tunes[all[index].tune].extracts[all[index].extract].bars.count }

    /// The extracts that the settings allow.
    func takes(_ settings: Leads) -> [Int] {
        all.indices.filter { index in
            let tune = tunes[all[index].tune]
            return (settings.tunes.isEmpty || settings.tunes.contains(tune.id)) && (settings.styles.isEmpty || !settings.styles.isDisjoint(with: tune.styles))
                && (!settings.byLevel || level(index) >= Double(settings.levelLow) / 10 && level(index) <= Double(settings.levelHigh) / 10)
        }
    }
}

/// How a lead sheet is played.
enum LeadWay: String, Codable, CaseIterable, Identifiable {
    case bass, position, roots, left, shell, rootless, under, block, guide, spread, stride, walking, fills
    /// The user plays the tune with chords, or puts the chords under the tune in one hand, or accompanies the tune that the app plays.
    enum Group: String, CaseIterable { case tune = "Tune and chords", under = "Chords under the tune", accompany = "Accompany the tune" }

    var id: String { rawValue }
    var group: Group { switch self { case .roots, .left, .shell, .rootless, .stride, .walking, .fills: .tune; case .under: .under; default: .accompany } }
    /// The hand plays what is written, not what it makes of the symbols.
    var isWritten: Bool { self == .walking || self == .fills }
    /// With so many keys at least one tune in twenty fits, by 120 of them for each way (31 December 2026).
    var least: Int { switch self { case .roots, .under, .shell, .stride, .walking: 32; case .fills: 29; default: 25 } }
    /// How the chords lie, but for the roots alone and the chords under the tune.
    var voicing: Voicing? { [.position: .position, .left: .left, .shell: .shell, .rootless: .rootless, .block: .close, .guide: .guide, .spread: .spread][self] }

    var name: String {
        ["bass": "Accompany: bass notes", "position": "Accompany: chords on their root", "roots": "Tune and bass notes", "left": "Tune and chords", "shell": "Tune and shells", "rootless": "Tune and rootless chords", "under": "Chords under the tune",
         "block": "Accompany: root and chord", "guide": "Accompany: root, third and seventh", "spread": "Accompany: rootless, two hands", "stride": "Tune and stride", "walking": "Tune and walking bass", "fills": "Tune with fills"][rawValue]!
    }
    var details: String {
        ["bass": "the left hand plays the note that each symbol names", "position": "the left hand plays each chord from its root up, 1 3 5 or 1 3 5 7, even if the symbol names another bass note",
         "roots": "the left hand plays the note that each symbol names", "left": "the left hand plays each chord in the nearest position, over the bass note that the symbol names", "shell": "root and seventh, or root and third; for G/B the B instead of the root",
         "rootless": "third, fifth, seventh and ninth", "under": "the right hand has two notes of the chord under the tune at each new chord, the left hand the bass",
         "block": "left hand the root, right hand the chord", "guide": "left hand the root, right hand third and seventh",
         "spread": "third and seventh left, ninth and fifth right",
         "stride": "the left hand has the bass note on the strong beats and the chord on the others", "walking": "the left hand walks from chord to chord, a note on each beat; it is written out", "fills": "where the tune pauses, the right hand fills in with chord notes, written out; the left hand has the chords"][rawValue]!
    }
    /// How much harder than the first one, in steps of the path, and how fast against it.
    var level: Double { [.bass: -2, .position: -1, .roots: 0, .left: 1, .block: 1.5, .shell: 2, .guide: 2.5, .under: 3.5, .rootless: 4.5, .spread: 5.5, .stride: 5, .walking: 6, .fills: 6.5][self]! }
    var pace: Double { [.bass: 1, .position: 1, .roots: 1, .left: 0.85, .block: 1, .shell: 0.9, .guide: 1, .under: 0.7, .rootless: 0.75, .spread: 0.8, .stride: 0.65, .walking: 0.7, .fills: 0.7][self]! }
}

/// The settings of Lead sheets.
struct Leads: Codable, Equatable {
    var ways: Set = [LeadWay.roots]
    /// Of the signatures, 7 flats to 7 sharps; a tune in minor comes in minor.
    var keys = Set(-7...7)
    var order = Technique.Order.fourths
    /// Where none is chosen, all.
    var tunes: Set<String> = [], styles: Set<String> = []
    /// Tunes that are swung with this user, or even, against their file.
    var swings: [String: Bool] = [:]
    var byLevel = false
    /// In tenths of the measure of the extracts.
    var levelLow = 0
    var levelHigh = 100
    /// The notes of the chords stand there; else they come up after they were due.
    var showsNotes = false
    var tempo = 80
    /// Which accompaniment that was taken from a piece the left hand plays in "Tune and chords".
    var accompaniment: String?
    /// The app plays the tune that is accompanied.
    var tune = true
    /// Milliseconds off the beat that are still green.
    var timing = 120
    /// The automatic mode: only the chosen ways and keys; quarter notes a minute at the very start and at the most, and per cent by which that changes.
    var chosen = false
    var first = 60
    var most = 120
    var step = 5
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0

    func isSwung(_ tune: Tune) -> Bool { swings[tune.id] ?? tune.isSwung }
    mutating func turnSwing(of tune: Tune) { swings[tune.id] = isSwung(tune) == tune.isSwung ? !tune.isSwung : nil }

    /// "left:3": a way and a signature. The easy ways and the keys that occur most first.
    var items: [String] {
        var all: [(level: Double, item: String)] = []
        for way in LeadWay.allCases where !chosen || ways.isEmpty || ways.contains(way) {
            for sharps in chosen && !keys.isEmpty ? keys.sorted() : Array(-7...7) { all.append((way.level + 0.35 * MusicKey.place(signs: sharps), "\(way.rawValue):\(sharps)")) }
        }
        return all.sorted { ($0.level, $0.item) < ($1.level, $1.item) }.map(\.item)
    }

    /// Everything once, but for the tunes: those come by chance.
    var list: [(way: LeadWay, sharps: Int)] {
        let own = order.sorted(keys.map { MusicKey(rawValue: $0 + 7) }, minor: false).map(\.sharps)
        return LeadWay.allCases.filter(ways.contains).flatMap { way in own.map { (way, $0) } }
    }

    static func split(_ item: String) -> (way: LeadWay, sharps: Int)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count == 2, let way = LeadWay(rawValue: parts[0]), let sharps = Int(parts[1]) else { return nil }
        return (way, sharps)
    }
    static func group(_ item: String) -> String { String(item.prefix { $0 != ":" }) }
    static func name(_ item: String) -> String? {
        if let way = LeadWay(rawValue: item) { return way.name }
        return split(item).map { "\($0.way.name), \(signs($0.sharps))" }
    }
    static func pace(_ group: String) -> Double { LeadWay(rawValue: group)?.pace ?? 1 }
    static func signs(_ sharps: Int) -> String { sharps == 0 ? "no signs" : "\(abs(sharps)) \(sharps > 0 ? "sharp" : "flat")\(abs(sharps) == 1 ? "" : "s")" }
}

/// Some bars of a tune in one key and one way: the notes, and what is written above them.
struct LeadExercise {
    let tune: Tune, way: LeadWay, key: MusicKey
    let sheet: Sheet
    /// Even and swung eighths are both right.
    var isEither: Bool { sheet.either == true }
    let symbols: [(tick: Int, name: String, form: String)], tensions: [(tick: Int, keys: Set<Int>)]
    /// What the app plays: the tune where the user accompanies it, and the bass where the voicing has none.
    let line: [(key: Int, start: Int, end: Int)], bass: [(key: Int, start: Int, end: Int)]
    /// In which positions each chord can lie, where they come close to one another. Over a bass note that the symbol names there is one.
    let positions: [Positions]
    /// Where the first chord does not begin on its root.
    let begins: String?
    /// The chord notes, which nobody has to read: by staff, beginning and key.
    private let chords: Set<[Int]>

    func isChord(staff: Int, start: Int, key: Int) -> Bool { chords.contains([staff, start, key]) }

    /// The tune by the time of each note, the tied ones in one.
    static func line(_ sheet: Sheet, _ whole: Int) -> [(key: Int, start: Int, end: Int)] {
        var line: [(key: Int, start: Int, end: Int)] = [], isHeld = false
        for (index, bar) in sheet.bars.enumerated() {
            let begins = Sheet.starts(bar.voices[0].events, bar: whole)
            for (event, note) in bar.voices[0].events.enumerated() {
                let from = index * whole + begins[event], to = index * whole + begins[event + 1]
                if let pitch = note.pitches.first {
                    if isHeld, line.last?.key == pitch.key { line[line.count - 1].end = to } else { line.append((pitch.key, from, to)) }
                    isHeld = pitch.isTied
                } else { isHeld = false }
            }
        }
        return line
    }

    /// The chords, each until the next one or the end of its bar.
    static func changes(_ own: Tune.Extract, _ whole: Int) -> [(from: Int, to: Int, chord: Tune.Change)] {
        var changes: [(from: Int, to: Int, chord: Tune.Change)] = []
        for (index, bar) in own.bars.enumerated() {
            var here = bar.c.map { ($0.tick, $0) }
            if here.first?.0 != 0, let last = changes.last { here.insert((0, last.chord), at: 0) }
            for (place, (tick, chord)) in here.enumerated() { changes.append((index * whole + tick, index * whole + (place + 1 < here.count ? here[place + 1].0 : whole), chord)) }
        }
        return changes
    }

    /// A left hand over the bass note that the symbol names: the whole chord within an octave above it, without its root where it is a chord of four notes
    /// over a strange bass; a shell as bass and one note. As near to `hand` as can be, and `hand` itself where nothing fits under the tune.
    static func over(_ bass: Sheet.Pitch, _ chord: Numeral, _ hand: [Sheet.Pitch], in key: MusicKey, isShell: Bool, under: Int) -> [Sheet.Pitch] {
        let tones = Voicing.tones(chord, in: key).map { Sheet.Pitch(step: $0.letter, alter: $0.alter) }, own = (bass.key % 12 + 12) % 12
        func place(_ pitch: Sheet.Pitch) -> Int { (pitch.key - own + 120) % 12 }
        let isStrange = !tones.contains { place($0) == 0 }
        var others = tones.filter { place($0) != 0 }
        if isStrange, tones.count > 3 { others.removeFirst() }
        if isShell {
            // Its upper note stays, unless that is the bass itself: then the root.
            guard let top = hand.last else { return hand }
            others = [others.first { place($0) == place(top) } ?? others[0]]
        }
        let middle = Double(hand.map(\.key).reduce(0, +)) / Double(max(1, hand.count))
        let all = [-14, -7, 0, 7, 14].compactMap { steps -> [Sheet.Pitch]? in
            let low = Sheet.Pitch(step: bass.step + steps, alter: bass.alter)
            let out = [low] + others.map { tone in
                var pitch = tone
                while pitch.key <= low.key { pitch.step += 7 }
                // Two notes at the bottom stand at least a third apart.
                if isShell, pitch.key - low.key < 3 { pitch.step += 7 }
                return pitch
            }.sorted { $0.key < $1.key }
            return low.key >= 36 && out.last!.key < under ? out : nil
        }
        return all.min { abs(Double($0.map(\.key).reduce(0, +)) / Double($0.count) - middle) < abs(Double($1.map(\.key).reduce(0, +)) / Double($1.count) - middle) } ?? hand
    }

    /// A note on each beat of a chord: its root, notes of the chord, and a step below or above the next root before that comes.
    private static func walk(_ chord: Numeral, in key: MusicKey, from root: Sheet.Pitch, to next: Sheet.Pitch, _ count: Int, under top: Int, after last: Sheet.Pitch?) -> [Sheet.Pitch] {
        let tones = Voicing.tones(chord, in: key).filter { $0.degree < 7 }
        /// The one that lies nearest to where the hand is.
        func near(_ letter: Int, _ alter: Int, _ to: Int) -> Sheet.Pitch {
            let all = (1...5).map { Sheet.Pitch(step: 7 * $0 + letter, alter: alter) }.filter { (33...57).contains($0.key) && $0.key < top }
            return all.min { (abs($0.key - to), $0.key) < (abs($1.key - to), $1.key) } ?? root
        }
        var out = [near(root.step % 7, root.alter, (last ?? root).key)]
        for step in 1..<max(1, count) {
            let before = out.last!
            if step == count - 1, count > 1 {
                // From the side on which the line is.
                let goal = near(next.step % 7, next.alter, before.key), side = before.key > goal.key ? 1 : -1
                let (letter, alter) = Numeral.spelled((goal.step + side + 7) % 7, ((goal.key + side) % 12 + 12) % 12, most: 1), own = near(letter, alter, goal.key + side)
                if own.key != before.key { out.append(own); continue }
            }
            let order = [2, 4, 2, 0, 4], degree = order[(step - 1) % order.count], tone = tones.first { $0.degree == degree } ?? tones[min(tones.count - 1, 1)]
            out.append(near(tone.letter, tone.alter, before.key))
        }
        return out
    }

    /// Where a note or a rest of the tune lasts two beats and more, notes of the chord go on after its first beat, down and up again. False where there is no such place.
    private static func fill(_ sheet: inout Sheet, _ changes: [(from: Int, to: Int)], _ chords: [Numeral], in key: MusicKey, _ whole: Int, over low: [Int]) -> Bool {
        var found = false, last = 72
        for bar in sheet.bars.indices {
            var out: [Sheet.Event] = [], at = Double(bar * whole), isHeld = false
            for event in sheet.bars[bar].voices[0].events {
                let from = Int(at.rounded()), ticks = Int(event.length.ticks.rounded()), top = event.pitches.first, isTied = top?.isTied == true
                at += event.length.ticks
                defer { isHeld = isTied }
                if let top { last = top.key }
                guard ticks >= 960, ticks % 240 == 0, from % 240 == 0, !isTied, !isHeld else { out.append(event); continue }
                // As many eighths as there is room for before the last half beat, which is for the way to the next note.
                let count = max(2, ticks / 240 - 3)
                var filled: [Sheet.Pitch] = []
                for number in 0..<count {
                    let now = from + 480 + 240 * number, index = changes.lastIndex { $0.from <= now } ?? 0
                    let open = Voicing.tones(chords[index], in: key).flatMap { tone in (3...7).map { Sheet.Pitch(step: 7 * $0 + tone.letter, alter: tone.alter) } }
                        .filter { $0.key > max(low[index], last - 13) && $0.key < last }.sorted { $0.key > $1.key }
                    // With fewer notes it would only repeat them.
                    guard open.count > 2 else { break }
                    let turn = [0, 1, 2, 1][number % 4]
                    filled.append(open[turn] == filled.last ? open[turn == 0 ? 1 : turn - 1] : open[turn])
                }
                guard filled.count == count else { out.append(event); continue }
                out.append(Sheet.Event(pitches: event.pitches, length: Sheet.Length(type: 4)))
                out += filled.map { Sheet.Event(pitches: [$0], length: Sheet.Length(type: 8)) }
                if count == ticks / 240 - 3 { out.append(Sheet.Event(length: Sheet.Length(type: 8))) }
                found = true
            }
            sheet.bars[bar].voices[0].events = out
        }
        return found
    }

    /// `swings`: whether it is swung, where the user says it.
    init?(_ tune: Tune, _ number: Int, _ way: LeadWay, sharps: Int, tempo: Int, swings: Bool? = nil, own accompaniment: Accompaniment? = nil, start: Int = 0, on room: Room = .whole) {
        let own = tune.extracts[number], time = Sheet.Time(beats: own.time[0], unit: own.time[1]), whole = time.ticks
        (self.tune, self.way, key) = (tune, way, MusicKey(rawValue: sharps + (tune.minor ? 22 : 7)))
        guard var sheet = try? tune.line(own, tempo: tempo, swings: swings).transposed(to: sharps) else {
            log.notice("the tune \(tune.title, privacy: .public) cannot stand in \(sharps) signs")
            return nil
        }
        let line = Self.line(sheet, whole), changes = Self.changes(own, whole)
        var symbols: [(Int, String, String)] = []
        guard !changes.isEmpty, changes[0].from == 0 else { return nil }
        let numerals = Numeral.linked(changes.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type) }), key = key
        func name(_ change: Tune.Change) -> String {
            let chord = Numeral(letter: change.letter, semitones: change.semitones, type: change.type)
            return chord.symbol(in: key) + (change.bass.map { "/" + Numeral.name(chord.low($0.letter, $0.semitones, in: key)) } ?? "")
        }
        symbols = own.bars.enumerated().flatMap { index, bar in bar.c.map { (index * whole + $0.tick, name($0), "") } }
        tensions = zip(changes, numerals).map { ($0.from, Voicing.tensions($1, in: key)) }
        /// The bass note under each chord, between F1 and E2 or an octave higher.
        let bass = changes.map { change -> Sheet.Pitch in
            let chord = Numeral(letter: change.chord.letter, semitones: change.chord.semitones, type: change.chord.type)
            let root = change.chord.bass.map { chord.low($0.letter, $0.semitones, in: key) } ?? chord.root(in: key)
            var pitch = Sheet.Pitch(step: root.letter + 14, alter: root.alter)
            while pitch.key < 41 { pitch.step += 7 }
            return pitch
        }
        /// The lowest note of the tune from here to there.
        func low(_ from: Int, _ to: Int) -> Int { line.filter { $0.start < to && $0.end > from }.map(\.key).min() ?? 72 }
        // The left hand stays under the tune of the whole bars in which its chord stands: neither hand goes where the other one plays just before or after.
        let bars = changes.map { $0.from / whole...max($0.from, $0.to - 1) / whole }, lowest = bars.map { low($0.lowerBound * whole, ($0.upperBound + 1) * whole) }
        /// What the chords in the same bars have.
        func together(_ index: Int, _ keys: (Int) -> [Int]) -> [Int] { changes.indices.filter { bars[$0].overlaps(bars[index]) }.flatMap(keys) }
        /// A bass note, an octave lower where it would not lie under the right hand.
        func deep(_ bass: Sheet.Pitch, under low: Int) -> Sheet.Pitch { bass.key < low ? bass : Sheet.Pitch(step: bass.step - 7, alter: bass.alter) }
        var chords: Set<[Int]> = [], positions: [Positions] = [], begins: String?
        func place(_ hands: [[[Sheet.Pitch]]], _ voicing: Voicing) {
            guard !voicing.near.isEmpty else { return }
            if voicing.near != [1] || changes[0].chord.bass == nil { begins = voicing.begins(hands[0], numerals[0], in: key, mixed: true) }
            let ways = voicing.ways(numerals, in: key, bass: bass.map(\.key))
            positions = changes.indices.map { index in
                let isOver = voicing.near == [1] && changes[index].chord.bass != nil
                return .init(tick: changes[index].from, staves: voicing.near, forms: isOver ? [hands[index][1].map(\.key)] : voicing.positions(hands[index], numerals[index], in: key, mixed: true), under: way.group == .tune ? low(changes[index].from, changes[index].to) : nil, isNamed: index == 0 && begins != nil, way: ways[index])
            }
        }
        func add(_ hands: [[[Sheet.Pitch]]], to sheet: inout Sheet) {
            for bar in sheet.bars.indices {
                if way.group == .accompany { sheet.bars[bar].voices = [Sheet.Voice(staff: 0)] }
                sheet.bars[bar].voices.append(Sheet.Voice(staff: 1))
            }
            for (change, own) in zip(changes, hands) {
                for staff in 0...1 where staff == 1 || way.group == .accompany {
                    var at = change.from
                    while at < change.to {
                        // Few lengths take two notes, tied.
                        let length = Sheet.Length.filling(change.to - at), next = at + Int(length.plain)
                        sheet.bars[at / whole].voices[staff].events.append(Sheet.Event(pitches: own[staff].map { var pitch = $0; pitch.isTied = next < change.to; return pitch }, length: length))
                        own[staff].forEach { chords.insert([staff, at, $0.key]) }
                        at = next
                    }
                }
            }
        }
        if way == .left, let accompaniment, accompaniment.ticks == whole {
            for bar in sheet.bars.indices { sheet.bars[bar].voices.append(Sheet.Voice(staff: 1)) }
            for (index, change) in changes.enumerated() {
                var at = change.from
                for event in accompaniment.events(numerals[index], in: key, ticks: change.to - change.from, under: lowest[index]) {
                    sheet.bars[change.from / whole].voices[1].events.append(event)
                    event.pitches.forEach { chords.insert([1, at, $0.key]) }
                    at += Int(event.length.ticks.rounded())
                }
            }
        } else if way == .stride || way == .walking {
            guard let hands = Voicing.left.voiced(numerals, in: key, start: start, under: lowest, mixed: true, bass: bass.map(\.key)) else { return nil }
            // A beat is a dotted quarter where the metre goes in threes.
            let beat = time.unit == 8 && time.beats % 3 == 0 ? 720 : 1920 / time.unit, length = beat == 720 ? Sheet.Length(type: 4, dots: 1) : Sheet.Length(type: time.unit)
            for bar in sheet.bars.indices { sheet.bars[bar].voices.append(Sheet.Voice(staff: 1)) }
            var last = bass[0]
            for (index, change) in changes.enumerated() {
                let count = (change.to - change.from) / beat
                // A chord that comes within a beat: held, as it is.
                guard count > 0, (change.to - change.from) % beat == 0, change.from % beat == 0 else { return nil }
                let next = bass[(index + 1) % bass.count], line = way == .walking ? Self.walk(numerals[index], in: key, from: bass[index], to: next, count, under: lowest[index], after: index == 0 ? nil : last) : []
                for step in 0..<count {
                    let place = (change.from % whole) / beat + step, isStrong = step == 0 || (time.beats == 3 && beat != 720 ? place == 0 : place % 2 == 0), isLow = bass[index].key < lowest[index]
                    let pitches = way == .walking ? [line[step]] : isStrong ? [isLow ? bass[index] : Sheet.Pitch(step: bass[index].step - 7, alter: bass[index].alter)] : hands[index][1]
                    sheet.bars[change.from / whole].voices[1].events.append(Sheet.Event(pitches: pitches, length: length))
                    if way == .stride { pitches.forEach { chords.insert([1, change.from + step * beat, $0.key]) } }
                }
                last = line.last ?? last
            }
        } else if way == .fills {
            let under = lowest.map { min($0, max(60, $0 - 7)) }
            guard var hands = Voicing.left.voiced(numerals, in: key, start: start, under: under, mixed: true, bass: bass.map(\.key)) else { return nil }
            for index in hands.indices where changes[index].chord.bass != nil { hands[index][1] = Self.over(bass[index], numerals[index], hands[index][1], in: key, isShell: false, under: under[index]) }
            place(hands, .left)
            add(hands, to: &sheet)
            guard Self.fill(&sheet, changes.map { ($0.from, $0.to) }, numerals, in: key, whole, over: hands.indices.map { together($0) { [hands[$0][1].last!.key] }.max()! }) else { return nil }
        } else if let voicing = way.voicing {
            guard var hands = voicing.voiced(numerals, in: key, start: start, under: way.group == .tune ? lowest : nil, bars: bars, mixed: true, bass: bass.map(\.key), on: way.group == .tune ? .whole : room) else { return nil }
            // A left hand that has the root alone takes the note behind the stroke; on fewer keys in the octave in which the roots are.
            let low = room.isWhole ? 0 : hands.compactMap { $0[1].first?.key }.min() ?? 0
            if way == .block || way == .guide {
                for index in hands.indices where changes[index].chord.bass != nil {
                    let high = together(index) { hands[$0][0].map(\.key) }.min() ?? 127
                    var own = deep(bass[index], under: high)
                    while own.key < low, own.key + 12 < high { own.step += 7 }
                    hands[index][1] = [own]
                }
            }
            // One that has the whole chord, or root and seventh, has that note at the bottom.
            if way == .left || way == .shell {
                for index in hands.indices where changes[index].chord.bass != nil { hands[index][1] = Self.over(bass[index], numerals[index], hands[index][1], in: key, isShell: way == .shell, under: lowest[index]) }
            }
            symbols = symbols.map { symbol in (symbol.0, symbol.1, changes.firstIndex { $0.from == symbol.0 }.map { voicing.shown(hands[$0], numerals[$0], in: key) } ?? "") }
            place(hands, voicing)
            add(hands, to: &sheet)
        } else {
            add(zip(bass, lowest).map { [[], [deep($0, under: $1)]] }, to: &sheet)
        }
        if way == .under {
            // Two more notes of the chord, the nearest ones under the tune: third and seventh, or of a triad those that the tune does not have.
            for (index, change) in changes.enumerated() where own.bars[change.from / whole].c.contains(where: { $0.tick == change.from % whole }) {
                let bar = change.from / whole, begins = Sheet.starts(sheet.bars[bar].voices[0].events, bar: whole)
                guard let event = begins.firstIndex(of: change.from % whole), event < sheet.bars[bar].voices[0].events.count, let top = sheet.bars[bar].voices[0].events[event].pitches.first,
                      event == 0 || !sheet.bars[bar].voices[0].events[event - 1].pitches.contains(where: \.isTied) else { continue }
                let tones = Voicing.tones(numerals[index], in: key), few = tones.count > 3 ? tones.filter { [2, 1, 3, 6, 5].contains($0.degree) } : tones
                let under = few.compactMap { tone -> Sheet.Pitch? in
                    var pitch = Sheet.Pitch(step: tone.letter, alter: tone.alter)
                    while pitch.key + 12 < top.key { pitch.step += 7 }
                    return pitch.key < top.key && pitch.key > together(index) { [bass[$0].key] }.max()! && (top.key - pitch.key) % 12 != 0 ? pitch : nil
                }.sorted { $0.key < $1.key }.suffix(2)
                guard under.count == 2 else { continue }
                sheet.bars[bar].voices[0].events[event].pitches = under.map { var pitch = $0; pitch.isTied = false; return pitch } + [top]
                under.forEach { chords.insert([0, change.from, $0.key]) }
            }
        }
        (self.sheet, self.symbols, self.chords, self.positions, self.begins) = (sheet, symbols, chords, positions, begins)
        self.line = way.group == .accompany ? line : []
        self.bass = way.voicing?.needsBass == true && way != .left ? zip(bass, changes).map { ($0.key, $1.from, $1.to) } : []
    }
}
