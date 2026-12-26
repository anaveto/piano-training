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
    struct Extract: Decodable { let time: [Int], sharps: Int, bars: [Bar], level: Double }

    let id: String, title: String, by: String, year: String?, styles: [String], from: String, minor: Bool, extracts: [Extract]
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

    func id(_ index: Int) -> String { "\(tunes[all[index].tune].id)/\(all[index].extract + 1)" }
    func level(_ index: Int) -> Double { tunes[all[index].tune].extracts[all[index].extract].level }

    /// The extracts that the settings allow.
    func takes(_ settings: Leads) -> [Int] {
        all.indices.filter { index in
            let tune = tunes[all[index].tune]
            return (settings.tunes.isEmpty || settings.tunes.contains(tune.id)) && (settings.styles.isEmpty || !settings.styles.isDisjoint(with: tune.styles))
                && (!settings.byLevel || level(index) >= Double(settings.lowest) && level(index) <= Double(settings.highest))
        }
    }
}

/// How a lead sheet is played.
enum LeadWay: String, Codable, CaseIterable, Identifiable {
    case bass, position, roots, left, shell, rootless, under, block, guide, spread
    /// The user plays the tune with chords, or puts the chords under the tune in one hand, or accompanies the tune that the app plays.
    enum Group: String, CaseIterable { case tune = "Tune and chords", under = "Chords under the tune", accompany = "Accompany the tune" }

    var id: String { rawValue }
    var group: Group { switch self { case .roots, .left, .shell, .rootless: .tune; case .under: .under; default: .accompany } }
    /// How the chords lie, but for the roots alone and the chords under the tune.
    var voicing: Voicing? { [.position: .position, .left: .left, .shell: .shell, .rootless: .rootless, .block: .close, .guide: .guide, .spread: .spread][self] }

    var name: String {
        ["bass": "Accompany: bass notes", "position": "Accompany: chords on their root", "roots": "Tune and bass notes", "left": "Tune and chords", "shell": "Tune and shells", "rootless": "Tune and rootless chords", "under": "Chords under the tune",
         "block": "Accompany: root and chord", "guide": "Accompany: root, third and seventh", "spread": "Accompany: rootless, two hands"][rawValue]!
    }
    var details: String {
        ["bass": "the app plays the tune; the left hand the note that each symbol names", "position": "the app plays the tune; the left hand each chord from its root up, 1 3 5 or 1 3 5 7",
         "roots": "the left hand plays the note that each symbol names", "left": "the left hand plays each chord in the nearest position", "shell": "root and seventh, or root and third",
         "rootless": "third, fifth, seventh and ninth; the app plays the bass", "under": "the right hand has two notes of the chord under the tune at each new chord, the left hand the bass",
         "block": "the app plays the tune; left hand the root, right hand the chord", "guide": "the app plays the tune; left hand the root, right hand third and seventh",
         "spread": "the app plays the tune and the bass; third and seventh left, ninth and fifth right"][rawValue]!
    }
    /// How much harder than the first one, in steps of the path, and how fast against it.
    var level: Double { [.bass: -2, .position: -1, .roots: 0, .left: 1, .block: 1.5, .shell: 2, .guide: 2.5, .under: 3.5, .rootless: 4.5, .spread: 5.5][self]! }
    var pace: Double { [.bass: 1, .position: 1, .roots: 1, .left: 0.85, .block: 1, .shell: 0.9, .guide: 1, .under: 0.7, .rootless: 0.75, .spread: 0.8][self]! }
}

/// The settings of Lead sheets.
struct Leads: Codable, Equatable {
    var ways: Set = [LeadWay.roots]
    /// Of the signatures, 7 flats to 7 sharps; a tune in minor comes in minor.
    var keys = Set(-7...7)
    var order = Technique.Order.fourths
    /// Where none is chosen, all.
    var tunes: Set<String> = [], styles: Set<String> = []
    var byLevel = false
    var lowest = 1
    var highest = 10
    /// The notes of the chords stand there; else they come up after they were due.
    var showsNotes = false
    var tempo = 80
    /// Which accompaniment that was taken from a piece the left hand plays in "Tune and chords".
    var accompaniment: String?
    var listens = false
    /// The app plays the bass where the voicing has none; the octave of a chord has to be right, too; milliseconds that are still green.
    var bass = true
    var exact = false
    var timing = 120
    var judgeLength = true
    /// Per cent of a beat that the first of two eighths has.
    var swing = 50
    /// The automatic mode: only the chosen ways and keys; quarter notes a minute at the very start and at the most, and per cent by which that changes.
    var chosen = false
    var first = 60
    var most = 160
    var step = 5
    /// What is new comes with all its notes written down, until it was right once.
    var showsNew = false

    /// "left:3": a way and a signature. The easy ways and few signs first.
    var items: [String] {
        var all: [(level: Double, item: String)] = []
        for way in LeadWay.allCases where !chosen || ways.isEmpty || ways.contains(way) {
            for sharps in chosen && !keys.isEmpty ? keys.sorted() : Array(-7...7) { all.append((way.level + 0.35 * Double(abs(sharps)) + (sharps < 0 ? 0.01 : 0), "\(way.rawValue):\(sharps)")) }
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
    let symbols: [(tick: Int, name: String)]
    /// What the app plays: the tune where the user accompanies it, and the bass where the voicing has none.
    let line: [(key: Int, start: Int, end: Int)], bass: [(key: Int, start: Int, end: Int)]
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

    init?(_ tune: Tune, _ number: Int, _ way: LeadWay, sharps: Int, tempo: Int, own accompaniment: Accompaniment? = nil, start: Int = 0) {
        let own = tune.extracts[number], time = Sheet.Time(beats: own.time[0], unit: own.time[1]), whole = time.ticks
        (self.tune, self.way, key) = (tune, way, MusicKey(rawValue: sharps + (tune.minor ? 22 : 7)))
        var plain = Sheet()
        (plain.title, plain.composer, plain.tempo, plain.isMinor) = (tune.title, tune.by, tempo, tune.minor)
        plain.bars = own.bars.enumerated().map { index, bar in
            let events = bar.n.map { n in
                Sheet.Event(pitches: n[0] < 0 ? [] : [Sheet.Pitch(step: n[0], alter: n[1], isTied: n[6] == 1)], length: Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]))
            }
            return Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: events)], time: index == 0 ? time : nil, sharps: index == 0 ? own.sharps : nil)
        }
        guard var sheet = try? plain.transposed(to: sharps) else { return nil }
        let line = Self.line(sheet, whole), changes = Self.changes(own, whole)
        var symbols: [(Int, String)] = []
        guard !changes.isEmpty, changes[0].from == 0 else { return nil }
        let numerals = changes.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type) }, key = key
        func name(_ change: Tune.Change) -> String {
            let bass = change.bass.map { "/" + Numeral(letter: $0.letter, semitones: $0.semitones, type: .major).symbol(in: key) } ?? ""
            return Numeral(letter: change.letter, semitones: change.semitones, type: change.type).symbol(in: key) + bass
        }
        symbols = own.bars.enumerated().flatMap { index, bar in bar.c.map { (index * whole + $0.tick, name($0)) } }
        /// The bass note under each chord, between F1 and E2 or an octave higher.
        let bass = changes.map { change -> Sheet.Pitch in
            let own = change.chord.bass ?? (change.chord.letter, change.chord.semitones), root = Numeral(letter: own.letter, semitones: own.semitones, type: .major).root(in: key)
            var pitch = Sheet.Pitch(step: root.letter + 14, alter: root.alter)
            while pitch.key < 41 { pitch.step += 7 }
            return pitch
        }
        // The lowest note of the tune over each chord: the left hand stays under it.
        let lowest = changes.map { change in line.filter { $0.start < change.to && $0.end > change.from }.map(\.key).min() ?? 72 }
        var chords: Set<[Int]> = []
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
        } else if let voicing = way.voicing {
            guard let hands = voicing.voiced(numerals, in: key, start: start, under: way.group == .tune ? lowest : nil, mixed: true) else { return nil }
            add(hands, to: &sheet)
        } else {
            add(zip(bass, lowest).map { [[], [$0.key < $1 ? $0 : Sheet.Pitch(step: $0.step - 7, alter: $0.alter)]] }, to: &sheet)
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
                    return pitch.key < top.key && pitch.key > bass[index].key && (top.key - pitch.key) % 12 != 0 ? pitch : nil
                }.sorted { $0.key < $1.key }.suffix(2)
                guard under.count == 2 else { continue }
                sheet.bars[bar].voices[0].events[event].pitches = under.map { var pitch = $0; pitch.isTied = false; return pitch } + [top]
                under.forEach { chords.insert([0, change.from, $0.key]) }
            }
        }
        (self.sheet, self.symbols, self.chords) = (sheet, symbols, chords)
        self.line = way.group == .accompany ? line : []
        self.bass = way.voicing?.needsBass == true && way != .left ? zip(bass, changes).map { ($0.key, $1.from, $1.to) } : []
    }
}
