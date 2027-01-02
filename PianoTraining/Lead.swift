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

        private init(_ other: Change, _ tick: Int) { (self.tick, letter, semitones, type, bass) = (tick, other.letter, other.semitones, other.type, other.bass) }
        func moved(to tick: Int) -> Change { Change(self, tick) }
    }
    struct Bar: Decodable {
        /// Step, sign, type, dots, two numbers of a triplet, tied to the next; step -1 for a rest.
        let n: [[Int]], c: [Change]
    }
    /// `number`: its place in the tune, from 1 on, where parts that came again are left out (tools/sight-reading/same.py).
    /// `swing`: from which tick on it is swung, and what, see `Piece.Swing` (tools/sight-reading/swing.py); by the score, or by the style of the standard.
    struct Extract: Decodable { let time: [Int], sharps: Int, bars: [Bar], level: Double, number: Int?, swing: [[Int]]? }

    let id: String, title: String, by: String, year: String?, styles: [String], from: String, minor: Bool, extracts: [Extract]
    let song: Song?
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
    /// Some bars of a tune, or all of it as it is played.
    struct Place: Hashable {
        let tune: Int, extract: Int?
        var isWhole: Bool { extract == nil }
    }
    /// A chord symbol by its place in the key: semitones above the tonic, and its bass note above the root.
    struct Mark: Hashable {
        let semitones: Int, type: ChordType, bass: Int?
        /// As Chord notation names it, with C as 0.
        func id(tonic: Int) -> String { "\((tonic + semitones) % 12):\(type.rawValue)" + (bass.map { "|\($0)" } ?? "") }
    }

    /// A tune in one way and key on the keys that there are, moved by so many.
    struct Lying: Hashable { let place: Place, way: LeadWay, sharps: Int, style: String?, up: Int, room: Room, moved: Int }
    /// On few keys hundreds of tunes are looked through for each exercise, the same ones again and again, and the page of each has to be made for it: what was found stays.
    @MainActor private var lying: [Lying: Bool] = [:]
    @MainActor func lies(_ own: Lying, _ look: () -> Bool) -> Bool {
        if let known = lying[own] { return known }
        let found = look()
        if lying.count > 100_000 { lying = [:] }
        lying[own] = found
        return found
    }

    static let shared = LeadBook()
    /// The public repository has none.
    static let isThere = Bundle.main.url(forResource: nil, withExtension: "leads") != nil
    let tunes: [Tune]
    private(set) lazy var named = Dictionary(tunes.map { ($0.id, $0) }) { first, _ in first }
    /// Each extract, and each tune that is there from beginning to end.
    let all: [Place], songs: [Place]
    let styles: [String]
    /// The symbols of all tunes, each once, and which of them each place has.
    let marks: [Mark]
    private let has: [Place: [Int]]
    private lazy var steps: [Place: Steps] = Dictionary(uniqueKeysWithValues: (all + songs).map { place in
        let tune = tunes[place.tune], bars = place.extract.map { tune.extracts[$0].bars } ?? tune.song!.order.map { tune.song!.bars[$0] }
        return (place, Steps(bars.flatMap(\.c).map { ($0.semitones, $0.type, (($0.bass?.semitones ?? $0.semitones) - $0.semitones + 24) % 12) }))
    })

    init(_ files: [URL] = Bundle.main.urls(forResourcesWithExtension: "leads", subdirectory: nil) ?? []) {
        let began = ProcessInfo.processInfo.systemUptime
        defer { log.notice("\(self.tunes.count) tunes read in \(Int((ProcessInfo.processInfo.systemUptime - began) * 1000)) ms\(Thread.isMainThread ? ", and a page waited" : "", privacy: .public)") }
        let tunes = files.sorted { $0.lastPathComponent < $1.lastPathComponent }.flatMap { url -> [Tune] in
            do { return try JSONDecoder().decode([Tune].self, from: (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data) } catch {
                log.error("\(url.lastPathComponent, privacy: .public): \(error, privacy: .public)")
                return []
            }
        }
        self.tunes = tunes
        all = tunes.indices.flatMap { tune in tunes[tune].extracts.indices.map { Place(tune: tune, extract: $0) } }
        // In a few the symbols stop for dozens of bars: those come in extracts only.
        songs = tunes.indices.filter { tune in tunes[tune].song.map { own in own.changes.allSatisfy { $0.to - $0.from <= 16 * own.whole } } == true }.map { Place(tune: $0, extract: nil) }
        var marks: [Mark] = [], number: [Mark: Int] = [:], has: [Place: [Int]] = [:]
        for place in all + songs {
            let tune = tunes[place.tune], bars = place.extract.map { tune.extracts[$0].bars } ?? tune.song!.bars
            has[place] = Set(bars.flatMap(\.c).map { chord -> Int in
                let bass = chord.bass.map { ($0.semitones - chord.semitones + 24) % 12 }, mark = Mark(semitones: chord.semitones, type: chord.type, bass: bass == 0 ? nil : bass)
                if number[mark] == nil { number[mark] = marks.count; marks.append(mark) }
                return number[mark]!
            }).sorted()
        }
        (self.marks, self.has) = (marks, has)
        styles = Dictionary(grouping: tunes.flatMap(\.styles).filter { $0 != "Non-Music" }) { $0 }.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.map(\.key)
    }

    func id(_ place: Place) -> String {
        let tune = tunes[place.tune]
        return "\(tune.id)/" + (place.extract.map { "\(tune.extracts[$0].number ?? $0 + 1)" } ?? "song")
    }
    func level(_ place: Place) -> Double { place.extract.map { tunes[place.tune].extracts[$0].level } ?? tunes[place.tune].level }
    /// The metre in which the styles have it.
    func metre(_ place: Place) -> Style.Metre? { Style.Metre(Style.counted(place.extract.map { tunes[place.tune].extracts[$0].time } ?? tunes[place.tune].song!.time)) }
    /// Whether there is anything to find in it where the app plays the tune: another bass note, or another chord, at least once.
    func changes(_ place: Place, _ way: LeadWay) -> Bool { Set(has[place]!.map { way == .bass ? [(marks[$0].semitones + (marks[$0].bass ?? 0)) % 12] : [$0] }).count > 1 }
    /// How hard its symbols alone are to read, where the app plays the tune; of the bass notes only how often they change. Measured as the level of a tune with its symbols is (`hardness` in
    /// tools/sight-reading/make-leads.py), without all that is the tune's: each number by how far it spreads over the tunes of OpenEWLD. 1 is the easiest of these tunes, 0 nothing to read.
    func part(_ place: Place, _ way: LeadWay) -> Double {
        let own = music(place), chords = own.bars.flatMap(\.c), beat = own.time[1] == 8 ? 720 : 480, beats = Double(own.bars.count * 1920 * own.time[0] / own.time[1]) / Double(beat), types = chords.map(\.type.rawValue)
        let often = 2 * Double(chords.count) / beats / 0.262, kinds = Double(types.count { !["", "m", "7"].contains($0) }) / Double(max(1, types.count)) / 0.24 + Double(Set(types).count) / 6 / 0.258
        let hard = often + (way == .bass ? 0 : kinds), steps = [1.99, 4.84, 6.04, 7.19, 8.21, 9.04, 10.19, 11.65, 13.57, 52.6]
        guard let next = steps.firstIndex(where: { $0 >= hard }) else { return 10 }
        return next == 0 ? hard / steps[0] : Double(next) + (hard - steps[next - 1]) / (steps[next] - steps[next - 1])
    }
    /// How many bars it has.
    func bars(_ place: Place) -> Int { place.extract.map { tunes[place.tune].extracts[$0].bars.count } ?? tunes[place.tune].song!.count }
    /// Its bars.
    func music(_ place: Place) -> Tune.Extract {
        let tune = tunes[place.tune]
        return place.extract.map { tune.extracts[$0] } ?? tune.song!.extract(0..<tune.song!.count, level: tune.level)
    }

    /// The extracts that were played right: their tune in Lead sheets, a phrase of it by ear, or as they are written in Transposition.
    static var known: Set<String> { Set(UserDefaults.standard.stringArray(forKey: "knownTunes") ?? []) }
    static func learn(_ id: String) { UserDefaults.standard.set(known.union([id]).sorted(), forKey: "knownTunes") }

    /// The chords on I, ii, IV and V as most tunes have them.
    private static let plain: [Int: Set<String>] = [0: ["", "6", "maj7", "m", "m7"], 2: ["m", "m7"], 5: ["", "6", "maj7", "m", "m7"], 7: ["", "7"]]

    /// The extracts for a step of Transposition: any, those with these degrees in the bass, all but one of them at least, or a tune on five notes.
    func takes(_ step: Transposing.Step) -> [Place] {
        all.filter { place in
            let own = music(place)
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

    /// The extracts, or the whole tunes, that the settings allow.
    func takes(_ settings: Leads, whole: Bool = false) -> [Place] {
        (whole ? songs : all).filter { place in
            let tune = tunes[place.tune]
            return (settings.tunes.isEmpty || settings.tunes.contains(tune.id)) && (settings.styles.isEmpty || !settings.styles.isDisjoint(with: tune.styles))
                && (!settings.byLevel || level(place) >= Double(settings.levelLow) / 10 && level(place) <= Double(settings.levelHigh) / 10)
        }
    }

    /// Those of them that a way can take, or the style in its place: a style has its own metre, and where the rhythm is free the app has to know some for the metre.
    func takes(_ settings: Leads, _ way: LeadWay, _ style: Style?, whole: Bool) -> [Place] {
        takes(settings, whole: whole).filter { place in style.map { metre(place) == $0.metre } ?? (way.group != .styles || metre(place) != nil) }
    }

    private func tonic(_ place: Place, _ sharps: Int) -> Int { Together.tonic(MusicKey(rawValue: sharps + (tunes[place.tune].minor ? 22 : 7))) }

    /// The places all of whose chords are known in the key with this signature.
    func known(_ places: [Place], sharps: Int, _ knows: (String) -> Bool) -> [Place] {
        var told: [Int: Bool] = [:]
        return places.filter { place in
            let tonic = tonic(place, sharps)
            return has[place]!.allSatisfy { mark in
                let own = 12 * mark + tonic
                if told[own] == nil { told[own] = knows(marks[mark].id(tonic: tonic)) }
                return told[own]!
            }
        }
    }

    /// The same places, those whose chords occur most before the others, as in Chord notation: the rarest chord of a tune decides, then all of them.
    func byChords(_ places: [Place], sharps: Int, _ source: ChordSource) -> [Place] {
        places.map { place -> (place: Place, least: Double, all: Double) in
            let tonic = tonic(place, sharps), shares = has[place]!.map { Together.share(chord: marks[$0].id(tonic: tonic), source) }
            return (place, shares.min() ?? 0, shares.reduce(0, +) / Double(max(1, shares.count)))
        }.sorted { ($0.least, $0.all) > ($1.least, $1.all) }.map(\.place)
    }

    /// One of them near to a level, none of the `recent` ones, and of those one whose chords occur most.
    func pick(_ places: [Place], near level: Double, not recent: [Place], sharps: Int, _ source: ChordSource) -> Place? {
        let sorted = places.map { ($0, abs(self.level($0) - level)) }.sorted { $0.1 < $1.1 }, near = max(12, sorted.prefix { $0.1 < 0.6 }.count)
        let some = sorted.prefix(near).map(\.0), new = some.filter { !recent.contains($0) }
        return byChords(new.isEmpty ? some : new, sharps: sharps, source).prefix(12).randomElement()
    }
}

// MARK: Progressions in tunes

extension LeadBook {
    /// A chord as a progression looks at it: root and lowest note in half steps above the tonic, and whether it is major (M), minor (m), dominant (7), half or wholly
    /// diminished (h, d), augmented (+) or minor with a major seventh (x).
    struct Step: Equatable { let place: Int, low: Int, kind: Character }
    /// The chords of a tune one after the other, repeats of one as one: as they are, as triads, and as triads over their lowest notes.
    struct Steps {
        let full: [Step], plain: [Step], low: [Step]

        init(_ chords: [(semitones: Int, type: ChordType, bass: Int)]) {
            func merged(_ all: [Step]) -> [Step] { all.reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
            let all = chords.map { Step(place: $0.semitones % 12, low: ($0.semitones + $0.bass) % 12, kind: Self.kinds[$0.type]!) }
            full = merged(all.map { Step(place: $0.place, low: $0.place, kind: $0.kind) })
            plain = merged(all.map { Step(place: $0.place, low: $0.place, kind: Self.triad($0.kind)) })
            low = merged(all.map { Step(place: $0.place, low: $0.low, kind: Self.triad($0.kind)) })
        }

        static func triad(_ kind: Character) -> Character { ["7": "M", "h": "d", "x": "m"][kind] ?? kind }
        static func isMinor(_ type: ChordType) -> Bool { !["M", "7", "+"].contains(kinds[type]!) }
        private static let kinds = Dictionary(uniqueKeysWithValues: ChordType.allCases.map { type -> (ChordType, Character) in
            func has(_ letters: Int, _ semitones: Int) -> Bool { type.intervals.contains { $0.letters == letters && $0.semitones == semitones } }
            if has(2, 3) { return (type, has(4, 6) ? has(6, 10) ? "h" : "d" : has(6, 11) ? "x" : "m") }
            return (type, has(6, 10) ? "7" : has(4, 8) ? "+" : "M")
        })
    }

    /// The places that have a progression, each with the keys in which it stands there, in half steps above that of the tune. It is looked for as
    /// tools/count-progressions.py counts it. Among triads a seventh or another added note makes no difference; else a sixth chord or a triad may stand for a major or
    /// minor seventh, not for a dominant one; one with sevenths that ends on the tonic, and a blues, may stand in any key. All others stand in the key of the tune, or in
    /// the one with the same signature: many tunes in minor have a part in major, and the other way round.
    func places(of own: Progression) -> [Place: Set<Int>] {
        let steps = Steps(own.chords.map { chord in
            (chord.semitones, chord.type, chord.bass.flatMap { bass in chord.type.intervals.first { $0.letters + 1 == bass } ?? chord.type.intervals.last }?.semitones ?? 0)
        })
        let isBlues = own.group == .blues, isLow = own.group == .bass, isPlain = own.isTriads || isBlues, isAnywhere = isBlues || !isPlain && !isLow && steps.full.last!.place == 0
        var looked = isLow ? steps.low : isPlain ? steps.plain : steps.full
        // The turnaround at the end of a blues is played in many ways.
        if isBlues, let last = looked.lastIndex(of: looked[0]) { looked = Array(looked[...last]) }
        // Without a seventh on IV its chords are those of many a folk tune.
        func four(_ shift: Int) -> Step { Step(place: (shift + 5) % 12, low: (shift + 5) % 12, kind: "7") }
        let hasSeventh = isBlues && steps.full.contains(four(0))
        // Among chords with sevenths a triad may be any chord on it, unless the next one on that root is what the sequence is about.
        let isMixed = !isLow && !isPlain && zip(own.chords, own.chords.dropFirst()).allSatisfy { $0.semitones != $1.semitones }
        let triads = looked.indices.map { isMixed && ["", "m", "dim"].contains(own.chords[$0].type.rawValue) }
        func stands(in chords: [Step], at first: Int, _ shift: Int) -> Bool {
            var next = first
            for (step, isTriad) in zip(looked, triads) {
                func fits() -> Bool {
                    guard next < chords.count else { return false }
                    return chords[next] == Step(place: (step.place + shift) % 12, low: (step.low + shift) % 12, kind: isTriad ? chords[next].kind : step.kind) && (!isTriad || Steps.triad(chords[next].kind) == step.kind)
                }
                guard fits() else { return false }
                next += 1
                while isTriad, fits() { next += 1 }
            }
            return true
        }
        // As its tonic says: one that begins on ii in major is none in minor.
        let isMinor = own.chords.first { $0.semitones == 0 }.map { Steps.isMinor($0.type) } ?? own.isMinor
        var out: [Place: Set<Int>] = [:]
        for (place, all) in self.steps {
            let chords = isLow ? all.low : isPlain ? all.plain : all.full, own = tunes[place.tune].minor == isMinor ? 0 : isMinor ? 9 : 3
            for first in 0..<max(0, chords.count - looked.count + 1) {
                let shift = (chords[first].place - looked[0].place + 12) % 12
                if isAnywhere || shift == own, !hasSeventh || all.full.contains(four(shift)), stands(in: chords, at: first, shift) { out[place, default: []].insert(shift) }
            }
        }
        return out
    }
}

/// How a lead sheet is played.
enum LeadWay: String, Codable, CaseIterable, Identifiable {
    case bass, position, roots, left, shell, rootless, under, block, guide, spread, stride, walking, fills, yours, whole, heart, chart, named, choice
    /// The user plays the tune with chords, or puts the chords under the tune in one hand, or accompanies the tune that the app plays, or plays from
    /// the symbols what the left hand likes, or accompanies a song in a style that is named, or in one of their choice.
    enum Group: String, CaseIterable { case tune = "Tune and chords", under = "Chords under the tune", accompany = "Accompany the tune", yours = "The left hand is yours", styles = "The rhythm is yours" }

    var id: String { rawValue }
    var group: Group { switch self { case .roots, .left, .shell, .rootless, .stride, .walking, .fills: .tune; case .under: .under; case .yours, .whole, .heart: .yours; case .named, .choice: .styles; default: .accompany } }
    /// The tune from beginning to end, not eight bars of it.
    var isWhole: Bool { [.whole, .heart, .chart, .choice].contains(self) }
    /// Any notes that tell the chord are right, at any time before the next one.
    var isFree: Bool { group == .yours || group == .styles }
    /// What goes well before it in the same key.
    var before: LeadWay? { [.yours: .left, .whole: .yours, .heart: .whole][self] }
    /// Where the left hand has the bass notes, and has to keep them in their place.
    var basses: BassLine.Left? { switch self { case .bass, .roots, .under, .block, .guide, .chart: .all; case .stride: .alone; case .position: .chord; default: nil } }
    /// The hand plays what is written, not what it makes of the symbols.
    var isWritten: Bool { self == .walking || self == .fills }
    /// With so many keys at least one tune in twenty fits, by 120 of them for each way (31 December 2026).
    var least: Int { switch self { case .roots, .under, .shell, .stride, .walking: 32; case .fills: 29; default: 25 } }
    /// How the chords lie, but for the roots alone and the chords under the tune.
    var voicing: Voicing? { [.chart: .close, .position: .position, .left: .left, .shell: .shell, .rootless: .rootless, .block: .close, .guide: .guide, .spread: .spread][self] }

    var name: String {
        ["bass": "Accompany: bass notes", "position": "Accompany: chords on their root", "roots": "Tune and bass notes", "left": "Tune and chords", "shell": "Tune and shells", "rootless": "Tune and rootless chords", "under": "Chords under the tune",
         "block": "Accompany: root and chord", "guide": "Accompany: root, third and seventh", "spread": "Accompany: rootless, two hands", "stride": "Tune and stride", "walking": "Tune and walking bass", "fills": "Tune with fills",
         "yours": "Tune, left hand yours", "whole": "Whole tune, left hand yours", "heart": "Whole tune from memory", "chart": "Accompany: number chart", "named": "One song, three styles", "choice": "Whole song in your own style"][rawValue]!
    }
    var details: String {
        ["bass": "the left hand plays only the bass note of each symbol, G for G7", "position": "the left hand plays each chord from its root up, 1 3 5 or 1 3 5 7, even if the symbol names another bass note",
         "roots": "the left hand plays only the bass note of each symbol, G for G7", "left": "the left hand plays each chord in the nearest position, over the bass note that the symbol names", "shell": "root and seventh, or root and third; for G/B the B instead of the root",
         "rootless": "third, fifth, seventh and ninth", "under": "the right hand has two notes of the chord under the tune at each new chord, the left hand the bass",
         "block": "left hand the root, right hand the chord", "guide": "left hand the root, right hand third and seventh",
         "spread": "third and seventh left, ninth and fifth right",
         "stride": "the left hand has the bass note on the strong beats and the chord on the others", "walking": "the left hand walks from chord to chord, a note on each beat; it is written out", "fills": "where the tune pauses, the right hand fills in with chord notes, written out; the left hand has the chords",
         "yours": "only the tune and the symbols stand there; to each symbol the left hand plays its bass note and the third or seventh, in whatever pattern",
         "whole": "the same from the first bar to the last, over as many pages as it takes", "heart": "notes and symbols disappear, more of them each time that it goes well, until none is left",
         "chart": "a whole song as a page of numbers, 1 5 6- 4, four bars to a line; the key is said before the start, each time another one, and you play root and chord", "named": "the app names a style and gives two bars of drums; you accompany eight bars in it, then the same bars in two other styles; those that you choose under “Styles” come first",
         "choice": "you see the tune, the symbols and the tempo; you choose the style, and another one for the part between, or for the chorus: the app finds where the tune comes back"][rawValue]!
    }
    /// How much harder than the first one, in steps of the path, and how fast against it.
    var level: Double { [.bass: -2, .position: -1, .roots: 0, .left: 1, .block: 1.5, .shell: 2, .guide: 2.5, .under: 3.5, .rootless: 4.5, .spread: 5.5, .stride: 5, .walking: 6, .fills: 6.5, .yours: 1.2, .whole: 2.2, .heart: 3.2, .chart: 4, .named: 8.8, .choice: 9.4][self]! }
    var pace: Double { [.bass: 1, .position: 1, .roots: 1, .left: 0.85, .block: 1, .shell: 0.9, .guide: 1, .under: 0.7, .rootless: 0.75, .spread: 0.8, .stride: 0.65, .walking: 0.7, .fills: 0.7, .yours: 0.8, .whole: 0.8, .heart: 0.8, .chart: 1, .named: 1, .choice: 1][self]! }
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
    /// Every way of playing goes through whole tunes, by hand and with "Only what is chosen".
    var whole = false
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
    var oneKey = true
    var first = 60
    var most = 120
    var step = 5
    /// The styles that were chosen (Styles.swift).
    var rhythms: Set<String> = []
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0

    func isWhole(_ way: LeadWay, automatic: Bool) -> Bool { way.isWhole || whole && (!automatic || chosen) }

    func isSwung(_ tune: Tune) -> Bool { swings[tune.id] ?? tune.isSwung }
    mutating func turnSwing(of tune: Tune) { swings[tune.id] = isSwung(tune) == tune.isSwung ? !tune.isSwung : nil }

    /// "left:3": a way and a signature, "country:3" a style in the place of the way. The easy ways and the keys that occur most first.
    var items: [String] {
        var all: [(level: Double, item: String)] = []
        let hasSongs = !LeadBook.isThere || !LeadBook.shared.takes(self, whole: true).isEmpty
        let isAll = !chosen || ways.isEmpty && rhythms.isEmpty
        // Of tunes that were chosen no style comes that has another metre.
        let isCut = LeadBook.isThere && !(tunes.isEmpty && styles.isEmpty && !byLevel)
        func metres(whole: Bool) -> Set<Style.Metre> { isCut ? Set(LeadBook.shared.takes(self, whole: whole).compactMap(LeadBook.shared.metre)) : [.four, .three, .six] }
        let parts = metres(whole: isWhole(.block, automatic: true)), songs = metres(whole: true)
        let own = LeadWay.allCases.filter { way in (isAll || ways.contains(way)) && (hasSongs || !way.isWhole) && (way.group != .styles || !(way.isWhole ? songs : parts).isEmpty) }.map { (id: $0.rawValue, level: $0.level) }
        // The styles go on from the held chord.
        for way in own + Style.all.filter({ (isAll || rhythms.contains($0.id)) && parts.contains($0.metre) }).map({ (id: $0.id, level: LeadWay.block.level + $0.level) }) {
            // Number charts have another key each time (Course.chartKey), so they are one item.
            for sharps in way.id == LeadWay.chart.rawValue ? [0] : chosen && !keys.isEmpty ? keys.sorted() : Array(-7...7) { all.append((way.level + 0.35 * MusicKey.place(signs: sharps), "\(way.id):\(sharps)")) }
        }
        return all.sorted { ($0.level, $0.item) < ($1.level, $1.item) }.map(\.item)
    }

    /// The chosen ways, and the chosen styles in the place of a way.
    var plays: [(way: LeadWay, style: Style?)] { LeadWay.allCases.filter(ways.contains).map { ($0, nil) } + Style.all.filter { rhythms.contains($0.id) }.map { (.block, $0) } }
    /// Everything once, but for the tunes: those come by chance.
    var list: [(way: LeadWay, style: Style?, sharps: Int)] {
        let own = order.sorted(keys.map { MusicKey(rawValue: $0 + 7) }, minor: false).map(\.sharps)
        return plays.flatMap { play in own.map { (play.way, play.style, $0) } }
    }

    static func split(_ item: String) -> (way: LeadWay, sharps: Int)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count == 2, let way = LeadWay(rawValue: parts[0]) ?? Style.named[parts[0]].map({ _ in .block }), let sharps = Int(parts[1]) else { return nil }
        return (way, sharps)
    }
    /// The style in the place of the way: root and chord in its rhythm.
    static func style(_ item: String) -> Style? { Style.named[group(item)] }
    static func group(_ item: String) -> String { String(item.prefix { $0 != ":" }) }
    static func name(_ item: String) -> String? {
        guard let name = LeadWay(rawValue: group(item))?.name ?? style(item)?.name else { return nil }
        return split(item).flatMap { $0.way == .chart ? nil : "\(name), \(signs($0.sharps))" } ?? name
    }
    static func pace(_ group: String) -> Double { LeadWay(rawValue: group)?.pace ?? Style.named[group]?.pace ?? 1 }
    /// Behind which style, or which other way, those come that go on from them.
    private static let firsts: [LeadWay: String] = [.chart: "push", .named: "shuffle", .choice: "named"]
    /// The item that has to go well before this one comes: "left:3" before "yours:3".
    static func before(_ item: String) -> String? {
        guard let (way, sharps) = split(item) else { return nil }
        let before = style(item).map { $0.after ?? LeadWay.block.rawValue } ?? way.before?.rawValue ?? firsts[way]
        return before.map { "\($0):\(sharps)" }
    }
    static func signs(_ sharps: Int) -> String { sharps == 0 ? "no signs" : "\(abs(sharps)) \(sharps > 0 ? "sharp" : "flat")\(abs(sharps) == 1 ? "" : "s")" }
}

/// What a free left hand has to play from one symbol to the next: its bass note, and one of the `others`, the third or the seventh; tones, 0 to 11.
/// `fits`: every tone that belongs to the chord; `top`: the highest note of the tune over it.
struct Under { let from: Int, to: Int, bass: Int, others: Set<Int>, fits: Set<Int>, top: Int }

/// Some bars of a tune in one key and one way: the notes, and what is written above them.
struct LeadExercise {
    let tune: Tune, way: LeadWay, key: MusicKey
    let sheet: Sheet
    /// Even and swung eighths are both right.
    var isEither: Bool { sheet.either == true }
    let symbols: [(tick: Int, name: String, form: String)], tensions: [(tick: Int, keys: Set<Int>)]
    /// What the app plays: the tune where the user accompanies it, and the bass where the voicing has none.
    let line: [(key: Int, start: Int, end: Int)], bass: [(key: Int, start: Int, end: Int)]
    /// Where the left hand is free: what it has to play. The notes of its staff are one way to do so.
    let unders: [Under]
    /// In a style: which one, and the drums. Of a number chart: each bar with its chords, as they stand in it.
    let style: Style?, drums: [Style.Beat], chart: [(tick: Int, names: [String], chords: [String], strokes: [Int])]
    /// In which positions each chord can lie, where they come close to one another. Over a bass note that the symbol names there is one.
    let positions: [Positions]
    /// Where the left hand has the bass notes, which have their place (`BassLine`).
    let basses: BassLine.Left?
    /// What only the bass note is asked of: from each tick on a symbol and the tones of its chord, 0 to 11; none where more of the chord is played.
    let chordal: [(tick: Int, name: String, keys: Set<Int>)]
    /// Its first symbol with the one note that is asked for: "G for G7".
    let example: String?
    /// Up to this tick the chords stand there from the beginning, to show what to play: up to the second symbol, or to the end of the bar where there is only one.
    var opening: Int { symbols.dropFirst().first?.tick ?? ((symbols.first?.tick ?? 0) / bar + 1) * bar }
    private var bar: Int { sheet.bars[0].time!.ticks }
    /// How long its notes are held is up to the player.
    var isPedalled: Bool { way == .chart || style?.isDry == false }
    /// Where the first chord does not begin on its root.
    let begins: String?
    /// The chord notes, which nobody has to read: by staff, beginning and key.
    private let chords: Set<[Int]>

    func isChord(staff: Int, start: Int, key: Int) -> Bool { chords.contains([staff, start, key]) }

    /// The tune by the time of each note, the tied ones in one.
    /// How many beats each chord of a bar has, where they do not share it evenly; in 2/2 how many quarters.
    static func strokes(_ starts: [Int], of whole: Int, unit: Int) -> [Int] {
        guard starts.indices.contains(where: { starts[$0] * starts.count != whole * $0 }) else { return [] }
        return zip(starts, starts.dropFirst() + [whole]).map { ($1 - $0) / min(480, 1920 / unit) }
    }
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

    /// The chords, each until the next symbol, over as many bars as that takes; nothing before the first.
    private static func symbols(_ own: Tune.Extract, _ whole: Int) -> [(from: Int, to: Int, chord: Tune.Change)] {
        let all = own.bars.enumerated().flatMap { index, bar in bar.c.map { (index * whole + $0.tick, $0) } }
        return all.indices.map { (all[$0].0, $0 + 1 < all.count ? all[$0 + 1].0 : own.bars.count * whole, all[$0].1) }
    }

    /// Third and seventh of a chord, which tell it from all others, without the one that is in the bass already; the fourth of a suspended chord and the
    /// sixth of a sixth chord stand for them. Where that leaves none the root, or the fifth.
    private static func telling(_ chord: Numeral, over bass: Int, in key: MusicKey) -> [Sheet.Pitch] {
        let tones = Voicing.tones(chord, in: key), hasThird = tones.contains { $0.degree == 2 }, hasSeventh = tones.contains { $0.degree == 6 }
        func some(_ fits: (Int) -> Bool) -> [Sheet.Pitch] { tones.filter { fits($0.degree) }.map { Sheet.Pitch(step: $0.letter, alter: $0.alter) }.filter { ($0.key - bass) % 12 != 0 } }
        return [some { $0 == 2 || $0 == 6 || !hasThird && ($0 == 1 || $0 == 3) || !hasSeventh && $0 == 5 }, some { $0 == 0 }, some { _ in true }].first { !$0.isEmpty } ?? []
    }

    /// The tones that are not wrong under a chord: its own, those that a chord without its root has besides, and a step to the bass note that comes next.
    private static func fitting(_ chord: Numeral, over bass: Int, in key: MusicKey) -> Set<Int> {
        let more = Voicing.rootless.voiced([chord], in: key, mixed: true).map { $0[0].flatMap { $0 } } ?? []
        return Set((Voicing.tones(chord, in: key).map { Sheet.Pitch(step: $0.letter, alter: $0.alter) } + more).map { ($0.key % 12 + 12) % 12 } + [bass])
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

    /// A note on each beat of a chord: its root, notes of the chord, and a step below or above the next root before that comes. `top`: the keys that they stay under, `following`: those of the next root.
    static func walk(_ chord: Numeral, in key: MusicKey, from root: Sheet.Pitch, to next: Sheet.Pitch, _ count: Int, under top: Int, then following: Int? = nil, after last: Sheet.Pitch?) -> [Sheet.Pitch] {
        let tones = Voicing.tones(chord, in: key).filter { $0.degree < 7 }
        /// The one that lies nearest to where the hand is.
        func near(_ letter: Int, _ alter: Int, _ to: Int, under top: Int = top, else other: Sheet.Pitch = root) -> Sheet.Pitch {
            let all = (1...5).map { Sheet.Pitch(step: 7 * $0 + letter, alter: alter) }.filter { (33...BassLine.top).contains($0.key) && $0.key < top }
            return all.min { (abs($0.key - to), $0.key) < (abs($1.key - to), $1.key) } ?? other
        }
        var out = [near(root.step % 7, root.alter, (last ?? root).key)]
        for step in 1..<max(1, count) {
            let before = out.last!
            if step == count - 1, count > 1 {
                // From the side on which the line is.
                let goal = near(next.step % 7, next.alter, before.key, under: following ?? top, else: next), side = before.key > goal.key ? 1 : -1
                let all = [side, -side].map { side in
                    let (letter, alter) = Numeral.spelled((goal.step + side + 7) % 7, ((goal.key + side) % 12 + 12) % 12, most: 1)
                    return near(letter, alter, goal.key + side)
                }
                // At the end of its keys from the other side, for no seventh is leapt.
                if all[0].key != before.key, let own = all.first(where: { $0.key != before.key && BassLine.follows($0.key, before.key) }) { out.append(own); continue }
            }
            let order = [2, 4, 2, 0, 4], degree = order[(step - 1) % order.count], tone = tones.first { $0.degree == degree } ?? tones[min(tones.count - 1, 1)]
            let all = ([tone] + tones).map { near($0.letter, $0.alter, before.key) }
            out.append(all.first { BassLine.follows($0.key, before.key) } ?? all[0])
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
        self.init(tune, tune.extracts[number], way, sharps: sharps, tempo: tempo, swings: swings, own: accompaniment, start: start, on: room)
    }

    /// Any bars of it, also those of the whole song.
    /// `style`: root and chord, or what belongs to the style, in its rhythm. `waits`: the left hand may rest until a first chord that comes later, as in a whole song.
    init?(_ tune: Tune, _ own: Tune.Extract, _ way: LeadWay, sharps: Int, tempo: Int, swings: Bool? = nil, own accompaniment: Accompaniment? = nil, start: Int = 0, on room: Room = .whole, style: Style? = nil, waits: Bool = false) {
        let time = Sheet.Time(beats: own.time[0], unit: own.time[1]), whole = time.ticks
        (self.tune, self.way, self.style, key) = (tune, way, style, MusicKey(rawValue: sharps + (tune.minor ? 22 : 7)))
        guard var sheet = try? tune.line(own, tempo: tempo, swings: swings).transposed(to: sharps) else {
            log.notice("the tune \(tune.title, privacy: .public) cannot stand in \(sharps) signs")
            return nil
        }
        if let style {
            guard style.suits(own.time) else { return nil }
            // It says how the tune is played, too.
            for bar in sheet.bars.indices { sheet.bars[bar].swing = bar == 0 && style.isSwung ? 8 : nil }
        }
        let isFree = way.isFree, line = Self.line(sheet, whole), changes = isFree ? Self.symbols(own, whole) : Self.changes(own, whole)
        var symbols: [(Int, String, String)] = []
        // A free left hand and chords without the tune can wait for the first chord.
        guard !changes.isEmpty, isFree || waits || way.group == .accompany || changes[0].from == 0 else { return nil }
        let numerals = Numeral.linked(changes.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type) }), key = key
        func name(_ change: Tune.Change) -> String {
            let chord = Numeral(letter: change.letter, semitones: change.semitones, type: change.type)
            return chord.symbol(in: key) + (change.bass.map { "/" + Numeral.name(chord.low($0.letter, $0.semitones, in: key)) } ?? "")
        }
        symbols = own.bars.enumerated().flatMap { index, bar in bar.c.map { (index * whole + $0.tick, name($0), "") } }
        /// The bass note of each chord, in no octave yet.
        let roots = changes.map { change -> Sheet.Pitch in
            let chord = Numeral(letter: change.chord.letter, semitones: change.chord.semitones, type: change.chord.type)
            let root = change.chord.bass.map { chord.low($0.letter, $0.semitones, in: key) } ?? chord.root(in: key)
            var pitch = Sheet.Pitch(step: root.letter + 14, alter: root.alter)
            while pitch.key < 41 { pitch.step += 7 }
            return pitch
        }
        if isFree {
            let beat = time.unit == 8 && time.beats % 3 == 0 ? 720 : 1920 / time.unit, tones = roots.map { $0.key % 12 }
            tensions = changes.indices.flatMap { index -> [(tick: Int, keys: Set<Int>)] in
                let (from, to) = (changes[index].from, changes[index].to), own = Self.fitting(numerals[index], over: tones[index], in: key)
                // The first chord may be there before its symbol. The last beat may lead to the next one.
                guard index + 1 < changes.count else { return [(index == 0 ? 0 : from, own)] }
                return (to - from > beat ? [(index == 0 ? 0 : from, own)] : []) + [(to - from > beat ? to - beat : index == 0 ? 0 : from, own.union([10, 11, 0, 1, 2].map { (tones[index + 1] + $0) % 12 }))]
            }
        } else { tensions = zip(changes, numerals).map { ($0.from, Voicing.tensions($1, in: key)) } }
        /// The lowest note of the tune from here to there.
        func low(_ from: Int, _ to: Int) -> Int { line.filter { $0.start < to && $0.end > from }.map(\.key).min() ?? 72 }
        // The left hand stays under the tune of the whole bars in which its chord stands: neither hand goes where the other one plays just before or after.
        let bars = changes.map { $0.from / whole...max($0.from, $0.to - 1) / whole }, lowest = bars.map { low($0.lowerBound * whole, ($0.upperBound + 1) * whole) }
        /// What the chords in the same bars have.
        func together(_ index: Int, _ keys: (Int) -> [Int]) -> [Int] { changes.indices.filter { bars[$0].overlaps(bars[index]) }.flatMap(keys) }
        /// On fewer keys each has one octave, those between F2 and E3.
        func laid(under low: [Int], _ cost: (Int, Int) -> Double = { _, _ in 0 }) -> [Sheet.Pitch] { BassLine.line(roots, under: low, on: room.isWhole ? BassLine.keys : 41...52, least: room.isWhole ? 21 : 41, cost: cost) }
        var bass = laid(under: lowest)
        var chords: Set<[Int]> = [], unders: [Under] = [], positions: [Positions] = [], styled: Style.Bars?, begins: String?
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
            // What comes before the first chord is a rest.
            var at = 0
            while at < changes[0].from {
                let length = Sheet.Length.filling(min(changes[0].from, (at / whole + 1) * whole) - at)
                for staff in 0...1 where staff == 1 || way.group == .accompany { sheet.bars[at / whole].voices[staff].events.append(Sheet.Event(length: length)) }
                at += Int(length.plain)
            }
            for (change, own) in zip(changes, hands) {
                for staff in 0...1 where staff == 1 || way.group == .accompany {
                    var at = change.from
                    while at < change.to {
                        // Few lengths take two notes, tied; none goes over a bar line.
                        let length = Sheet.Length.filling(min(change.to, (at / whole + 1) * whole) - at), next = at + Int(length.plain)
                        sheet.bars[at / whole].voices[staff].events.append(Sheet.Event(pitches: own[staff].map { var pitch = $0; pitch.isTied = next < change.to; return pitch }, length: length))
                        own[staff].forEach { chords.insert([staff, at, $0.key]) }
                        at = next
                    }
                }
            }
        }
        if isFree {
            // One way to play it, for the page to show when a chord was due: the bass note, and over it within an octave what tells the chord.
            let telling = changes.indices.map { Self.telling(numerals[$0], over: roots[$0].key, in: key) }
            func hand(_ index: Int, _ low: Int) -> [Sheet.Pitch] {
                telling[index].map { tone in
                    var pitch = tone
                    while pitch.key <= low { pitch.step += 7 }
                    return pitch
                }.filter { $0.key < lowest[index] }.sorted { $0.key < $1.key }
            }
            bass = laid(under: lowest) { index, key in 20 * Double(telling[index].count - hand(index, key).count) }
            let hands = changes.indices.map { index -> [Sheet.Pitch] in
                unders.append(Under(from: changes[index].from, to: changes[index].to, bass: bass[index].key % 12, others: Set(telling[index].map { ($0.key % 12 + 12) % 12 }), fits: Self.fitting(numerals[index], over: bass[index].key % 12, in: key),
                                    top: line.filter { $0.start < changes[index].to && $0.end > changes[index].from }.map(\.key).max() ?? 128))
                return [bass[index]] + hand(index, bass[index].key)
            }
            add(hands.map { [[], $0] }, to: &sheet)
        } else if let style {
            let all = changes.indices.map { index -> Style.Change in
                let chord = numerals[index]
                return (changes[index].from, changes[index].to, chord, changes[index].chord.bass.map { chord.low($0.letter, $0.semitones, in: key) } ?? chord.root(in: key))
            }
            // A chord between two sixteenths, or one that is shorter, has no place in the pattern.
            guard all.allSatisfy({ $0.from % 120 == 0 && $0.to - $0.from >= 240 }), let own = style.bars(all, count: sheet.bars.count, in: key, start: start) else { return nil }
            for bar in sheet.bars.indices {
                sheet.bars[bar].voices = (0...1).map { Sheet.Voice(staff: $0, events: own.hands[$0][bar]) }
                for staff in 0...1 {
                    for (event, at) in zip(own.hands[staff][bar], Sheet.starts(own.hands[staff][bar], bar: whole)) { event.pitches.forEach { chords.insert([staff, bar * whole + at, $0.key]) } }
                }
            }
            styled = own
        } else if way == .left, let accompaniment, accompaniment.ticks == whole {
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
                let next = bass[(index + 1) % bass.count], line = way == .walking ? Self.walk(numerals[index], in: key, from: bass[index], to: next, count, under: lowest[index], then: lowest[(index + 1) % bass.count], after: index == 0 ? nil : last) : []
                for step in 0..<count {
                    let place = (change.from % whole) / beat + step, isStrong = step == 0 || (time.beats == 3 && beat != 720 ? place == 0 : place % 2 == 0)
                    let pitches = way == .walking ? [line[step]] : isStrong ? [bass[index]] : hands[index][1]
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
            let high = hands.indices.map { index in together(index) { hands[$0][0].map(\.key) }.min() ?? 128 }
            if way == .block || way == .guide || way == .chart {
                if room.isWhole {
                    for (index, own) in laid(under: high).enumerated() { hands[index][1] = [own] }
                } else {
                    let low = hands.compactMap { $0[1].first?.key }.min() ?? 0
                    for index in hands.indices where changes[index].chord.bass != nil {
                        var own = roots[index].key < high[index] ? roots[index] : Sheet.Pitch(step: roots[index].step - 7, alter: roots[index].alter)
                        while own.key < low, own.key + 12 < high[index] { own.step += 7 }
                        hands[index][1] = [own]
                    }
                }
            }
            // What the app plays under it.
            if voicing.needsBass { bass = laid(under: hands.indices.map { index in together(index) { hands[$0].joined().map(\.key) }.min() ?? 128 }) }
            // One that has the whole chord, or root and seventh, has that note at the bottom.
            if way == .left || way == .shell {
                for index in hands.indices where changes[index].chord.bass != nil { hands[index][1] = Self.over(bass[index], numerals[index], hands[index][1], in: key, isShell: way == .shell, under: lowest[index]) }
            }
            symbols = symbols.map { symbol in (symbol.0, symbol.1, changes.firstIndex { $0.from == symbol.0 }.map { voicing.shown(hands[$0], numerals[$0], in: key) } ?? "") }
            place(hands, voicing)
            add(hands, to: &sheet)
        } else {
            add(bass.map { [[], [$0]] }, to: &sheet)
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
        (self.sheet, self.symbols, self.chords, self.unders, self.positions, self.begins) = (sheet, symbols, chords, unders, positions, begins)
        self.line = way.group == .accompany ? line : []
        let isLone = [.bass, .roots].contains(way)
        basses = style == nil ? way.basses : style!.basses
        chordal = isLone ? zip(changes, numerals).map { change, chord in (change.from, symbols.last { $0.0 <= change.from }?.1 ?? "", Voicing.keys(chord, in: key)) } : []
        example = isLone ? "\(Numeral.name((bass[0].step % 7, bass[0].alter))) for \(symbols[0].1)" : nil
        drums = styled?.drums ?? []
        chart = way != .chart ? [] : own.bars.indices.map { bar in
            let here = changes.indices.filter { changes[$0].from / whole == bar }
            return (bar * whole, here.map { index in
                let own = changes[index].chord, chord = Numeral(letter: own.letter, semitones: own.semitones, type: own.type)
                return chord.number(isMinor: tune.minor) + (own.bass.map { "/" + Numeral.place($0.letter, $0.semitones, isMinor: tune.minor) } ?? "")
            }, here.map { index in symbols.first { $0.0 == changes[index].from }?.1 ?? "" }, Self.strokes(here.map { changes[$0].from % whole }, of: whole, unit: own.time[1]))
        }
        self.bass = styled?.bass ?? (way.voicing?.needsBass == true && way != .left ? zip(bass, changes).map { ($0.key, $1.from, $1.to) } : [])
    }
}
