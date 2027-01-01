import Foundation

/// A piece or passage for both hands that can be changed note by note: read from MusicXML, a picture or the keyboard, and
/// engraved line by line in any key. Times are ticks, 480 to a quarter.
struct Sheet: Codable, Equatable {
    /// Who plays a note.
    enum Instrument: String, CaseIterable, Decodable { case piano, singer, drums, bass, violin, cello, flute }
    /// One key, in seconds; of the drums by its number in General MIDI.
    /// `velocity`: nothing where it is as loud as all that the app plays.
    struct Sounding {
        let key: Int, on: Double, off: Double
        var velocity: Int?, by = Instrument.piano
        func at(_ key: Int) -> Sounding { Sounding(key: key, on: on, off: off, velocity: velocity, by: by) }
    }

    /// `step`: letters from C0, 7 to an octave. `isTied`: held into the next note. `isAcross`: on the other hand's staff.
    struct Pitch: Codable, Hashable {
        var step: Int, alter = 0, isTied = false, isAcross = false
        /// As it stands beside the note: "3", or "4-5" where the finger changes.
        var finger: String?
        /// Where the page itself puts the finger, below the note or above it; nothing for the usual place, above the right hand and below the left one.
        var isFingerBelow: Bool?
        /// A sharp, flat or natural sign that is there though the key gives it already, or a reminder that is not to be there; nothing for the usual rule.
        var sign: Bool?
        var key: Int {
            let octave = step >= 0 ? step / 7 : (step - 6) / 7
            return 12 * (octave + 1) + [0, 2, 4, 5, 7, 9, 11][step - 7 * octave] + alter
        }

        /// The key as it is written with this signature, in minor with the raised notes of its scale.
        init(key: Int, sharps: Int, isMinor: Bool = false) {
            let note = MusicKey(rawValue: sharps + (isMinor ? 22 : 7)).written(key).note
            (step, alter) = (note.step, note.alter)
        }
        init(step: Int, alter: Int, isTied: Bool = false, isAcross: Bool = false) { (self.step, self.alter, self.isTied, self.isAcross) = (step, alter, isTied, isAcross) }
    }

    /// As it is written: a 4 is a quarter, with dots, `actual` in the time of `normal`. Type 0 is a rest for the whole bar.
    struct Length: Codable, Hashable {
        var type = 4, dots = 0
        var actual = 1 { didSet { inside = nil } }
        var normal = 1 { didSet { inside = nil } }
        /// All groups around it, from the outer one, where it stands in one inside another, or in one that counts longer notes than its shortest: `actual` and
        /// `normal` are those of all of them together.
        private(set) var inside: [Group]?
        /// So many notes in the time of so many others; which notes it counts: 8 for eighths, 0 for the shortest that it has. `bracket`: with one or without, where the user wants it otherwise than usual.
        /// `over` a bar line: 1 where it goes on in the next bar, 2 where it comes from the one before, 3 for both.
        struct Group: Codable, Hashable { var actual: Int, normal: Int, unit = 0, bracket: Bool? = nil, over: Int? = nil }

        init(type: Int = 4, dots: Int = 0, actual: Int = 1, normal: Int = 1) { (self.type, self.dots, self.actual, self.normal) = (type, dots, actual, normal) }

        /// Without what makes it a triplet.
        var plain: Double { type == 0 ? 0 : 1920 / Double(type) * (2 - pow(0.5, Double(dots))) }
        var ticks: Double { plain * Double(normal) / Double(actual) }
        var isTuplet: Bool { actual != normal || inside != nil }
        var groups: [Group] {
            get { inside ?? (isTuplet ? [Group(actual: actual, normal: normal)] : []) }
            set {
                (actual, normal) = (newValue.reduce(1) { $0 * $1.actual }, newValue.reduce(1) { $0 * $1.normal })
                inside = newValue.count > 1 || newValue.contains { $0.unit > 0 || $0.bracket != nil || $0.over != nil } ? newValue : nil
            }
        }
        /// How long it is for the group at a depth, 0 for the outer one: only those inside of that one count.
        func ticks(in depth: Int) -> Double { groups.dropFirst(depth + 1).reduce(plain) { $0 * Double($1.normal) / Double($1.actual) } }
    }

    struct Event: Codable, Equatable {
        /// None for a rest.
        var pitches: [Pitch] = []
        var length = Length()
        /// Time in which the voice is silent and nothing is written.
        var gap: Int?
        var isGrace = false
        /// Staccato, accent, tenuto, trill-mark ... by their names in MusicXML. Besides them "slash" and "long" for the two kinds of grace notes, "arpeggiate-down",
        /// "tremolo-3" with its strokes, and up to the next note "tremolo-to-3", "glissando" and "slide".
        var marks: Set<String> = []
        /// Slurs of music that the app writes itself: each ends in the voice in which it begins, the last one first.
        var slurBegins = 0, slurEnds = 0
        /// Those of a page: both ends have the slur's number, whatever lies between (SheetSigns.swift).
        var slurs: [SlurEnd]?
        /// Under one beam with the note before it, or not; nothing for the usual groups.
        var beam: Bool?
        /// Where a picture showed it.
        var spot: CGPoint?
    }
    struct SlurEnd: Codable, Equatable { var id: Int, begins: Bool }
    struct Voice: Codable, Equatable { var staff: Int, events: [Event] = [] }
    struct Clef: Codable, Equatable {
        var staff: Int, tick = 0, sign = "G", line = 2
        /// The step of the lowest line.
        var low: Int { (["G": 32, "F": 24, "C": 28][sign] ?? 32) - 2 * (line - 1) }
        static let treble = Clef(staff: 0), bass = Clef(staff: 1, sign: "F", line: 4)
    }
    struct Time: Codable, Equatable {
        var beats = 4, unit = 4
        /// How the beams group its beats: 2, 2 and 3 of 7/8.
        var groups: [Int]?
        /// How it is counted, where the page says so or the whole piece shows it.
        var counted: Metre?
        var ticks: Int { beats * 1920 / unit }
        /// What rests and triplets are counted by: a quarter, in 6/8 three eighths.
        var beat: Int { unit < 8 ? 480 : (beats % 3 == 0 ? 3 : 1) * 1920 / unit }
        /// The one that is as long and has other beats: 6/8 for 3/4, 12/8 for 6/4, and the other way round.
        var twin: Time? { [1440, 2880].contains(ticks) ? unit == 4 ? Time(beats: 2 * beats, unit: 8) : unit == 8 ? Time(beats: beats / 2, unit: 4) : nil : nil }
        var name: String { "\(beats)/\(unit)" }
        /// 4/4 that is counted in halves shows it.
        var sign: [String: String] { counted.map { $0 == Metre(beats, unit).halved && $0 != Metre(beats, unit) } == true ? ["symbol": "cut"] : [:] }
    }
    /// Dynamics by their name, a hairpin ("crescendo", "diminuendo", "stop" with its number) or the pedal ("pedal start", "pedal stop", "pedal change"; a line without a hook at
    /// its beginning or its end "pedal resume" and "pedal discontinue"); with a text
    /// "words", "tempo", "metronome", "rehearsal", "harmony", "jump" and "movement", the name of a part of the work; "segno" and "coda" (SheetSigns.swift).
    struct Sign: Codable, Equatable {
        /// A pedal that is drawn as a line: all of it, or after the "Ped." with which it begins.
        enum Line: String, Codable { case whole = "line", signed = "line after Ped." }
        var name: String, number = 1, staff: Int, tick: Int
        var text: String?, isAbove: Bool?, line: Line?
        /// "D.C.", "D.S.", "To Coda" or "Fine", where the file says so and the words do not.
        var goes: String?
        var isHairpin: Bool { ["crescendo", "diminuendo", "stop"].contains(name) }
        var isPedal: Bool { name.hasPrefix("pedal ") }
        /// Whether the pedal is up after it.
        var lifts: Bool { ["pedal stop", "pedal discontinue"].contains(name) }
    }
    /// An octave line within a bar: its notes sound so many octaves higher than they stand. `to`: nothing where it goes on to the end of the bar.
    struct Octaves: Codable, Equatable { var staff: Int, from = 0, to: Int?, up: Int }
    struct Bar: Codable, Equatable {
        var voices: [Voice] = [Voice(staff: 0, events: [Event(length: Length(type: 0))]), Voice(staff: 1, events: [Event(length: Length(type: 0))])]
        /// What changes in it.
        var clefs: [Clef] = [], time: Time?, sharps: Int?
        /// The reading of the picture did not fit into the bar, and was changed until it did.
        var isRepaired = false
        /// What was changed, in words.
        var repair: String?
        /// An upbeat, or a bar that is shorter or longer than its metre.
        var ticks: Int?
        var signs: [Sign]?
        var octaves: [Octaves]?
        /// A repeat begins with it, or ends with it and is played so many times; it belongs to the first or second ending; its bar line, by the name in MusicXML.
        var opens: Bool?, closes: Int?, ending: String?, edge: String?
        /// Its keys and their lengths, without the signs.
        var notes: [[String]] { voices.map { $0.events.map { "\($0.pitches.map(\.key).sorted()) \($0.length) \($0.isGrace) \($0.gap ?? 0)" } } }
        /// Nothing but rests stands in it.
        var isBare: Bool { voices.allSatisfy { $0.events.allSatisfy(\.pitches.isEmpty) } && [signs?.isEmpty, octaves?.isEmpty].allSatisfy { $0 != false } && opens != true && closes == nil && ending == nil && edge == nil }
        /// The page asks for swing from here on: 8 for eighths, 16 for sixteenths, 0 for straight ones.
        var swing: Int?
        /// The bars are numbered anew from here on: another movement begins, also where no name stands.
        var isFirst: Bool?
    }

    var title = "", composer = ""
    var isMinor = false
    /// Quarter notes a minute.
    var tempo = 80
    var bars: [Bar] = []
    /// Its eighths may be played even or swung, as those of a ballad: both are right.
    var either: Bool?

    struct Unfit: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    // MARK: What holds in a bar

    func sharps(at bar: Int) -> Int { bars[...bar].last { $0.sharps != nil }?.sharps ?? 0 }
    func time(at bar: Int) -> Time { bars[...bar].last { $0.time != nil }?.time ?? Time() }
    /// How each bar is counted: as the page says, else as the notes of all bars in this metre lie, and as its own do where uneven groups take turns.
    var metres: [Metre] { counts.map(\.own) }
    private var counts: [(all: Metre, own: Metre)] {
        var times: [Time] = [], notes: [[Range<Int>]] = [], own: [Int] = []
        for (number, bar) in bars.enumerated() {
            if let time = bar.time ?? (number == 0 ? Time() : nil), time != own.last.map({ times[$0] }) {
                if let old = times.firstIndex(of: time) { own.append(old) } else {
                    own.append(times.count)
                    times.append(time)
                }
            } else { own.append(own.last!) }
            notes.append([])
            // An upbeat is the end of a bar; others that are not whole say nothing.
            let whole = times[own[number]].ticks, ticks = ticks(of: number), into = whole - ticks
            guard into == 0 || number == 0 && into > 0 else { continue }
            for voice in bar.voices {
                let starts = Self.starts(voice.events, bar: ticks)
                for (index, event) in voice.events.enumerated() where !event.isGrace && starts[index] < starts[index + 1] && (!event.pitches.isEmpty || starts[index + 1] - starts[index] < whole) {
                    notes[number] += Array(repeating: into + starts[index]..<into + starts[index + 1], count: max(1, event.pitches.count))
                }
            }
        }
        var counts: [(all: Metre, own: Metre)] = own.map { _ in (Metre([4], 4), Metre([4], 4)) }
        for (kind, time) in times.enumerated() {
            let inside = own.indices.filter { own[$0] == kind }, notes = inside.map { notes[$0] }
            let all = time.counted ?? time.groups.map { Metre($0, time.unit) } ?? Metre(time.beats, time.unit, notes: notes.flatMap { $0 })
            for (bar, metre) in zip(inside, time.groups == nil ? all.each(notes) : notes.map { _ in all }) { counts[bar] = (all, metre) }
        }
        return counts
    }
    func ticks(of bar: Int) -> Int { bars[bar].ticks ?? time(at: bar).ticks }
    /// As it is shown and played: a bar with too many notes is as long as they are.
    func length(of bar: Int) -> Int {
        let whole = ticks(of: bar)
        return bars[bar].voices.reduce(whole) { max($0, Self.starts($1.events, bar: whole).last!) }
    }
    /// The tick at which each bar begins, and the end of the last one.
    var begins: [Int] { bars.indices.reduce(into: [0]) { $0.append($0.last! + length(of: $1)) } }
    /// The bar that a tick lies in: none before the first one, nor from the end of the last one on.
    func bar(at tick: Int) -> Int? { begins.last! > tick ? begins.lastIndex { $0 <= tick } : nil }
    /// At its beginning.
    func clef(_ staff: Int, at bar: Int) -> Clef {
        if let own = bars[bar].clefs.last(where: { $0.staff == staff && $0.tick == 0 }) { return own }
        for before in bars[..<bar].reversed() { if var last = before.clefs.last(where: { $0.staff == staff }) { last.tick = 0; return last } }
        return staff == 0 ? .treble : .bass
    }
    func key(at bar: Int) -> MusicKey { MusicKey(rawValue: sharps(at: bar) + 7 + (isMinor ? 15 : 0)) }

    /// When each event begins, and when the last one ends. Threes and sevens may end between two ticks.
    static func starts(_ events: [Event], bar: Int) -> [Int] {
        var now = 0.0, out: [Int] = []
        for event in events {
            out.append(Int(now.rounded()))
            if !event.isGrace { now += Double(event.gap ?? 0) + (event.length.type == 0 && event.gap == nil ? Double(bar) : event.gap == nil ? event.length.ticks : 0) }
        }
        return out + [Int(now.rounded())]
    }

    /// How much too long a bar is, or too short (negative); 0 where each staff fills it. A second voice may end before.
    func excess(_ bar: Int) -> Int {
        guard bars.indices.contains(bar) else { return 0 }
        let whole = ticks(of: bar)
        let ends = (0...1).compactMap { staff in bars[bar].voices.filter { $0.staff == staff && !$0.events.isEmpty }.map { Self.starts($0.events, bar: whole).last! - whole }.max() }
        return ends.contains { $0 > 0 } ? ends.max()! : ends.min() ?? 0
    }

    /// To be shown and played: each bar has the time that its notes take.
    var fitted: Sheet {
        var out = self
        for bar in bars.indices {
            let length = length(of: bar)
            if length > ticks(of: bar) { out.bars[bar].ticks = length }
        }
        return out
    }

    // MARK: Other keys

    /// Whether all of it lies on the keyboard in the key with this signature. `range`: its own lowest and highest key.
    func fits(_ sharps: Int, _ range: ClosedRange<Int>, _ room: Room = .whole) -> Bool {
        let up = ((7 * (sharps - self.sharps(at: 0))) % 12 + 12) % 12
        return [up, up - 12].contains { range.lowerBound + $0 >= 21 && range.upperBound + $0 <= 108 } && room.fits(range.lowerBound + up, range.upperBound + up)
    }
    var range: ClosedRange<Int>? {
        let keys = bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }
        return keys.min().map { $0...keys.max()! }
    }

    /// The same music in the key with this signature, at most 7 semitones up or down: of two ways the one closer to the staves.
    func transposed(to sharps: Int) throws -> Sheet {
        let steps = sharps - self.sharps(at: 0)
        if steps == 0 { return self }
        // Lines and spaces above the lowest line, under the clef that holds there.
        var places: [Int] = [], keys: [Int] = []
        for (number, bar) in bars.enumerated() {
            let whole = ticks(of: number)
            for voice in bar.voices {
                for (event, start) in zip(voice.events, Self.starts(voice.events, bar: whole)) {
                    for pitch in event.pitches {
                        let staff = pitch.isAcross ? 1 - voice.staff : voice.staff
                        let clef = bar.clefs.last { $0.staff == staff && $0.tick <= start } ?? clef(staff, at: number)
                        places.append(pitch.step - clef.low)
                        keys.append(pitch.key)
                    }
                }
            }
        }
        guard let high = keys.max(), let low = keys.min() else { throw Unfit("no notes") }
        func outside(_ shift: Int) -> Int {
            let far = Int((Double(shift * 7) / 12).rounded(.toNearestOrEven))
            return places.map { max(0, $0 + far - 9, -1 - $0 - far) }.reduce(0, +) + (high + shift > 108 || low + shift < 21 ? 1_000_000 : 0)
        }
        let up = ((7 * steps) % 12 + 12) % 12
        var shift = [up, up - 12].filter { abs($0) <= 7 }.min { (outside($0), abs($0)) < (outside($1), abs($1)) }!
        // Only where the keyboard ends does it go farther, the other way.
        if outside(shift) >= 1_000_000, let other = [up, up - 12].first(where: { outside($0) < 1_000_000 }) { shift = other }
        if outside(shift) >= 1_000_000 { throw Unfit("off the keyboard") }
        var out = moved(by: steps, shift)
        if out.bars[0].sharps == nil { out.bars[0].sharps = sharps }
        return out
    }

    /// So many sharps more or flats fewer, and so many half steps up.
    func moved(by steps: Int, _ shift: Int) -> Sheet {
        var out = self, far = steps
        for bar in out.bars.indices {
            // Where the key changes, the new one may be nearer the other way round: with four flats for eight sharps its notes are written with flats, too.
            if let own = out.bars[bar].sharps {
                far = steps
                while own + far > 7 { far -= 12 }
                while own + far < -7 { far += 12 }
                out.bars[bar].sharps = own + far
            }
            for sign in out.bars[bar].signs?.indices ?? 0..<0 where out.bars[bar].signs![sign].name == "harmony" { out.bars[bar].signs![sign].text = out.bars[bar].signs![sign].text.map { Self.moved(harmony: $0, by: far) } }
            for voice in out.bars[bar].voices.indices {
                for event in out.bars[bar].voices[voice].events.indices {
                    let own = out.bars[bar].voices[voice].events[event]
                    if let top = own.pitches.max(by: { $0.key < $1.key }) { out.bars[bar].voices[voice].events[event].marks = Set(own.marks.map { Self.moved($0, on: top, by: far) }) }
                    out.bars[bar].voices[voice].events[event].pitches = out.bars[bar].voices[voice].events[event].pitches.map { $0.moved(by: far, shift) }
                }
            }
        }
        return out
    }

    /// "above sharp", the sign of an ornament's neighbour, in another key; all other marks stay.
    private static func moved(_ mark: String, on pitch: Pitch, by steps: Int) -> String {
        let words = mark.components(separatedBy: " ")
        guard words.count == 2, let sign = Music.marks[words[1]] else { return mark }
        return words[0] + " " + Music.signs[Music.along(Music.letters[(pitch.step + (words[0] == "below" ? 6 : 1)) % 7], sign, steps).alter]!
    }

    /// Only these bars, with what holds at their beginning. `after`: also the first beat after them, to end on.
    func excerpt(_ range: Range<Int>, after: Bool = false) -> Sheet {
        var out = self
        out.bars = Array(bars[range])
        out.bars[0].sharps = sharps(at: range.lowerBound)
        out.bars[0].time = time(at: range.lowerBound)
        for (bar, metre) in zip(out.bars.indices, counts[range].map(\.all)) {
            if let time = out.bars[bar].time, time.groups == nil, metre != Metre(time.beats, time.unit) { out.bars[bar].time!.counted = metre }
        }
        out.bars[0].swing = swing(at: range.lowerBound)
        for staff in 0...1 where !out.bars[0].clefs.contains(where: { $0.staff == staff && $0.tick == 0 }) { out.bars[0].clefs.insert(clef(staff, at: range.lowerBound), at: 0) }
        // A slur over the edge begins or ends with the passage.
        let slurs = slurs(in: range)
        if !slurs.isEmpty || out.bars.contains(where: \.hasSlurs) { out.set(slurs: slurs.map { own in Slur(from: own.from.moved(-range.lowerBound), to: own.to.moved(-range.lowerBound)) }) }
        // A pedal line over its beginning is open there.
        if let own = pedalLine(at: range.lowerBound), out.bars[0].signs?.contains(where: { $0.isPedal && $0.tick == 0 }) != true { out.bars[0].signs = [own] + (out.bars[0].signs ?? []) }
        out.dropLooseLines()
        guard after, range.upperBound < bars.count, sharps(at: range.upperBound) == sharps(at: range.upperBound - 1), time(at: range.upperBound) == time(at: range.upperBound - 1) else { return out }
        // What sounds on the first beat after it, as one chord for each hand that has a note there, in a bar of one beat.
        let metre = time(at: range.upperBound), beat = metre.unit >= 8 && metre.beats > 3 && metre.beats % 3 == 0 ? 3 * 1920 / metre.unit : 1920 / metre.unit
        var last = Bar()
        last.clefs = bars[range.upperBound].clefs.filter { $0.tick == 0 }
        var hasNotes = false
        for staff in 0...1 {
            let first = bars[range.upperBound].voices.filter { $0.staff == staff }.compactMap { $0.events.first { !$0.isGrace } }.filter { !$0.pitches.isEmpty }
            let pitches = Dictionary(first.flatMap(\.pitches).map { ($0.key, Pitch(step: $0.step, alter: $0.alter, isAcross: $0.isAcross)) }) { a, _ in a }.values.sorted { $0.key < $1.key }
            guard !pitches.isEmpty else { continue }
            hasNotes = true
            last.voices[staff].events = [Event(pitches: pitches, length: Length.filling(beat))]
        }
        last.ticks = beat
        if hasNotes { out.bars.append(last) }
        return out
    }

    /// A short bar at the beginning is an upbeat and has no number: as in print, the first full bar is bar 1.
    var hasUpbeat: Bool { bars.count > 1 && ticks(of: 0) < time(at: 0).ticks }
    func number(_ bar: Int) -> Int { bar + (hasUpbeat ? 0 : 1) }
    func name(_ bars: Range<Int>) -> String {
        let last = number(bars.upperBound - 1), first = min(last, max(1, number(bars.lowerBound)))
        return last == 0 ? "upbeat" : first == last ? "bar \(first)" : "bars \(first) to \(last)"
    }
}

extension Sheet.Pitch {
    /// Along the line of fifths, which keeps letter and sign right, and by semitones. Its finger is one of the own key alone.
    func moved(by steps: Int, _ shift: Int) -> Sheet.Pitch {
        let new = Music.along(Music.letters[step % 7], alter, steps), letter = Music.letters.firstIndex(of: new.step)!
        let octave = (key + shift - new.alter - [0, 2, 4, 5, 7, 9, 11][letter]) / 12 - 1
        return Sheet.Pitch(step: letter + 7 * octave, alter: new.alter, isTied: isTied, isAcross: isAcross)
    }
}

extension Sheet.Length {
    /// The longest one that is written with one note and is not longer.
    static func filling(_ ticks: Int) -> Sheet.Length {
        for type in [1, 2, 4, 8, 16, 32, 64] {
            for dots in [1, 0] where Int(Sheet.Length(type: type, dots: dots).plain) <= ticks { return Sheet.Length(type: type, dots: dots) }
        }
        return Sheet.Length(type: 64)
    }
}

// MARK: - From MusicXML

extension Sheet {
    /// A voice of a bar as it is read. `end`: how far it is by the times of the file. `written`: by the lengths of its notes; the file, which rounds them, is
    /// beside it by up to a tick for each note of a group.
    private struct Lane {
        var staff: [Int: Int] = [:], events: [Event] = [], end = 0.0, written = 0.0
        var last: (from: Double, written: Double, length: Double, rest: Int?) = (0, 0, 0, nil)

        /// Silence as far as this, but not where only the rounding is made good.
        mutating func wait(until time: Double) {
            let gap = Int((time - written).rounded())
            guard gap > (events.last?.gap == nil ? 5 : 0) else { return }
            events.append(Event(gap: gap))
            written += Double(gap)
        }
    }

    static let types = ["breve": 1, "whole": 1, "half": 2, "quarter": 4, "eighth": 8, "16th": 16, "32nd": 32, "64th": 64, "128th": 128]

    /// A file as it is, or packed (.mxl).
    init(file data: Data) throws {
        var text = data
        if data.prefix(2) == Data("PK".utf8) {
            let files = try Zip.files(data)
            let name = files.first { $0.key == "META-INF/container.xml" }.flatMap { try? $0.value() }.flatMap(Node.read)?.every("rootfile").first?.attributes["full-path"]
            guard let file = name.flatMap({ files[$0] }) ?? files.first(where: { ($0.key.hasSuffix(".xml") || $0.key.hasSuffix(".musicxml")) && !$0.key.hasPrefix("META-INF") })?.value else { throw Unfit("no music in the file") }
            text = try file()
        }
        guard let root = Node.read(text) else { throw Unfit("not a MusicXML file") }
        try self.init(root)
    }

    init(_ root: Node) throws {
        guard root.name == "score-partwise" else { throw Unfit(root.name == "score-timewise" ? "MusicXML by bars, not by parts" : "not a MusicXML file") }
        title = root.text("work/work-title") ?? root.text("movement-title") ?? ""
        composer = root.all("identification/creator").first { $0.attributes["type"] == "composer" }?.text ?? ""
        // The piano: the first part on two staves, or the first two parts.
        let all = root.all("part"), piano = all.first { $0.every("staves").contains { Int($0.text) == 2 } }
        let parts = piano.map { [$0] } ?? Array(all.prefix(2))
        guard !parts.isEmpty else { throw Unfit("no part") }
        parts.forEach(Self.partGroups)
        let count = parts.map { $0.all("measure").count }.max()!
        bars = (0..<count).map { _ in Bar(voices: []) }
        var spans: [(up: Int, staff: Int, bar: Int, tick: Int, last: Int, end: Int)] = [], slurs = SlurReader(), tuplets = TupletReader()
        let isOwn = root.all("identification/encoding/software").contains { $0.text == Self.program }
        // Lengths that cannot be: the file is damaged.
        var mode: String?, marked = false, isBroken = false, endings: [(bars: ClosedRange<Int>, name: String)] = [], ending: (bar: Int, name: String)?
        var left: [String: Int] = parts.count < all.count ? ["parts": all.count - parts.count] : [:]
        for (number, part) in parts.enumerated() {
            var divisions = 1.0, time = Time()
            // For a transposing instrument: how far it sounds from what is written, along the line of fifths and in half steps.
            var turn = 0, sounds = 0, shifts: [(staff: Int, bar: Int, tick: Int, up: Int)] = []
            // One staff alone is the hand that its clef belongs to.
            let alone = all.count == 1 && piano == nil && part.every("clef").first?.text("sign") == "F" ? 1 : 0
            var count = 0
            for (index, measure) in part.all("measure").enumerated() {
                // After a final bar line or a repeat the numbers begin anew where another movement does.
                let own = Int(measure.attributes["number"] ?? "")
                if number == 0, index > 0, let own, own < 2, count > 1, isOwn || bars[index - 1].edge == "light-heavy" || bars[index - 1].closes != nil { bars[index].isFirst = true }
                count = own ?? 0
                var now = 0.0, last = 0.0, longest = 0.0, voices: [String: Lane] = [:], order: [String] = [], lane = "", place = 0, isUnder = false
                // The times of the file, and those that the lengths of the notes add up to.
                var times: [Int: Int] = [:]
                let signsBefore = bars[index].signs?.count ?? 0
                func staff(_ e: Node) -> Int { piano == nil ? (parts.count == 1 ? alone : number) : min(1, max(0, (e.number("staff") ?? 1) - 1)) }
                func ticks(_ e: Node) -> Double {
                    let own = (Double(e.text("duration") ?? "") ?? 0) * 480 / divisions
                    if own.isFinite, (0...100_000).contains(own) { return own }
                    isBroken = true
                    return 0
                }
                for e in measure.children {
                    switch e.name {
                    case "attributes":
                        divisions = e.divisions ?? divisions
                        if let own = e.first("transpose") {
                            sounds = (own.number("chromatic") ?? 0) + 12 * (own.number("octave-change") ?? 0)
                            turn = ((7 * sounds) % 12 + 17) % 12 - 5
                        }
                        if turn != 0, let own = e.number("key/fifths") {
                            while own + turn > 7 { turn -= 12 }
                            while own + turn < -7 { turn += 12 }
                        }
                        if number == 0, let own = e.number("key/fifths").map({ $0 + turn }) {
                            if index == 0 || own != sharps(at: index) { bars[index].sharps = max(-7, min(7, own)) }
                            if mode == nil { mode = e.text("key/mode") }
                        }
                        if let beats = e.text("time/beats"), let unit = e.number("time/beat-type") {
                            // "0/4" is no metre: each bar is as long as what stands in it.
                            let groups = beats.split(separator: "+").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 < 1000 }, sum = groups.reduce(0, +)
                            if (1...1000).contains(sum), [1, 2, 4, 8, 16, 32, 64].contains(unit) {
                                time = Time(beats: sum, unit: unit, groups: groups.count > 1 && groups.allSatisfy((2...4).contains) ? groups : nil)
                                if e.first("time")?.attributes["symbol"] == "cut", Metre(sum, unit).halved != Metre(sum, unit) { time.counted = Metre(sum, unit).halved }
                            } else { left["metres", default: 0] += 1 }
                            if number == 0, index == 0 || time != self.time(at: index) { bars[index].time = time }
                        }
                        for clef in e.all("clef") {
                            guard let sign = clef.text("sign"), ["G", "F", "C"].contains(sign) else {
                                left["clefs", default: 0] += 1
                                continue
                            }
                            let own = piano == nil ? (parts.count == 1 ? alone : number) : min(1, (Int(clef.attributes["number"] ?? "1") ?? 1) - 1)
                            let at = Int(max(0, now).rounded())
                            bars[index].clefs.removeAll { $0.staff == own && $0.tick == at }
                            bars[index].clefs.append(Clef(staff: own, tick: at, sign: sign, line: clef.number("line") ?? (sign == "G" ? 2 : sign == "F" ? 4 : 3)))
                        }
                    case "backup": now -= ticks(e)
                    case "forward": now += ticks(e)
                    case "direction", "sound":
                        if !marked, let own = (e.name == "sound" ? e : e.first("sound"))?.attributes["tempo"].flatMap(Double.init), (10..<1000).contains(own) { (tempo, marked) = (Int(own.rounded()), true) }
                        // A tempo mark names the beat; a quarter note does not, as programs write it by themselves.
                        if number == 0, let own = bars[index].time, let mark = e.first("direction-type/metronome"), mark.first("per-minute") != nil, mark.first("beat-unit-dot") == nil {
                            let metre = Metre(own.beats, own.unit), unit = mark.text("beat-unit")
                            if unit == "half", metre.halved != metre { bars[index].time!.counted = metre.halved }
                            if unit == "eighth", own.unit == 8, own.beats % 3 == 0 { bars[index].time!.counted = Metre(own.beats == 3 ? [1, 1, 1] : [own.beats], 8) }
                        }
                        let at = max(0, Int(now.rounded())), new = Sign.read(e, staff: staff(e), tick: at)
                        if !new.isEmpty { bars[index].signs = (bars[index].signs ?? []) + new }
                        for line in e.all("direction-type/octave-shift") {
                            guard let way = ["down": 1, "up": -1, "stop": 0][line.attributes["type"] ?? ""] else { continue }
                            shifts.append((staff(e), index, at, way * ((Int(line.attributes["size"] ?? "") ?? 8) / 7)))
                        }
                    case "harmony":
                        if let text = Self.harmony(e) { bars[index].signs = (bars[index].signs ?? []) + [Sign(name: "harmony", staff: staff(e), tick: max(0, Int(now.rounded())), text: turn == 0 ? text : Self.moved(harmony: text, by: turn))] }
                    case "barline" where number == 0:
                        let isLeft = e.attributes["location"] == "left", style = e.text("bar-style")
                        if let own = e.first("repeat") { if own.attributes["direction"] == "forward" { bars[index].opens = true } else { bars[index].closes = max(2, Int(own.attributes["times"] ?? "") ?? 2) } }
                        if let style, style != "regular", e.first("repeat") == nil, !isLeft || index > 0 { bars[isLeft ? index - 1 : index].edge = style }
                        if let own = e.first("ending") {
                            if own.attributes["type"] == "start" {
                                if let ending { endings.append((ending.bar...ending.bar, ending.name)) }
                                ending = (index, Self.ending(own.attributes["number"] ?? "1", own.text))
                            } else if let begun = ending { endings.append((begun.bar...index, begun.name)); ending = nil }
                        }
                    case "note":
                        let voice = e.text("voice") ?? "1", length = ticks(e), isGrace = e.first("grace") != nil, isHidden = e.attributes["print-object"] == "no"
                        var isChord = e.first("chord") != nil
                        // What is not printed, such as the played notes of an ornament, is silence. Another note of its chord that is printed stands in its place.
                        if isHidden, isChord { break }
                        if isChord, isUnder { (now, isChord) = (isGrace ? now : last, false) }
                        if !isChord { isUnder = isHidden }
                        if isHidden, isGrace { break }
                        let hand = staff(e), pitch = isHidden ? nil : Self.pitch(e, hand).map { sounds == 0 ? $0 : $0.moved(by: turn, sounds) }
                        if pitch == nil, !isHidden, e.first("rest") == nil { left["notes without a pitch", default: 0] += 1 }
                        // Nothing stands before its bar.
                        let begin = max(0, now)
                        /// Lies beside what this voice has there, by more than a rounding; into a rest a note may reach by less.
                        func isBeside(_ own: Lane) -> Bool {
                            own.end - begin > 5 && (own.last.rest != nil || pitch == nil || own.end - begin >= 0.5 * min(own.last.length, isGrace ? .infinity : length))
                        }
                        if isChord { if lane.trimmingCharacters(in: ["'"]) != voice { lane = voice } } else {
                            // A voice can go back over itself. A rest beside its notes, as one for the whole bar, is none; notes beside notes are one more voice.
                            lane = voice
                            while let own = voices[lane], isBeside(own), pitch == nil && !isGrace || own.last.rest == nil || begin < own.last.from - 0.5 { lane += "'" }
                            if pitch == nil, !isGrace, lane != voice, voices[lane] == nil {
                                let own = voices[voice]!.events.count - 1
                                slurs.read(e, voice: "\(number) \(voice)", staff: hand, at: Double(index) * 100_000 + now, into: &voices[voice]!.events[own])
                                (last, now) = (now, now + length)
                                break
                            }
                        }
                        if voices[lane] == nil {
                            voices[lane] = Lane()
                            order.append(lane)
                        }
                        var own = voices[lane]!
                        if isChord, var event = own.events.popLast() {
                            if let pitch { event.pitches.append(pitch) }
                            event.marks.formUnion(Self.marks(e))
                            slurs.read(e, voice: "\(number) \(voice)", staff: hand, at: Double(index) * 100_000 + last, into: &event)
                            own.events.append(event)
                        } else {
                            if let rest = own.last.rest, isBeside(own) {
                                own.end = max(begin, own.last.from)
                                own.events.remove(at: rest)
                                own.written = own.last.written
                                own.last.rest = nil
                                own.wait(until: own.end)
                            }
                            // A rest for the whole bar that something follows has a length.
                            if let rest = own.last.rest, own.events[rest].length.type == 0, own.events[rest].gap == nil {
                                own.events[rest].length = Length.filling(Int(own.last.length.rounded()))
                                own.written = own.last.written + own.events[rest].length.ticks
                                own.end = own.last.from + own.events[rest].length.ticks
                            }
                            if begin - own.end > 0.5 {
                                own.wait(until: begin)
                                own.end = begin
                            }
                            var event = Event(pitches: pitch.map { [$0] } ?? [], isGrace: isGrace, marks: Self.marks(e))
                            let isWhole = e.first("rest")?.attributes["measure"] == "yes" || event.pitches.isEmpty && e.first("type") == nil
                            event.length = isWhole ? Length(type: 0) : Length(type: Self.types[e.text("type") ?? ""] ?? Length.filling(Int(length)).type, dots: e.first("type") == nil ? Length.filling(Int(length)).dots : e.all("dot").count,
                                                                             actual: e.number("time-modification/actual-notes") ?? 1, normal: e.number("time-modification/normal-notes") ?? 1)
                            // Groups in groups by mistake, 6561 in the time of 256: Verovio does not count with such numbers.
                            if event.length.actual > 1000, length > 0, !isOwn { (event.length.actual, event.length.normal) = (max(1, Int((event.length.plain / length).rounded())), 1) }
                            // Two chords in tremolo are each written as long as both together, also within a triplet: 6 in the time of 2 are then 3 in the time of 2.
                            let isTurned = e.all("notations/ornaments/tremolo").contains { ["start", "stop"].contains($0.attributes["type"]) }
                            if event.length.type > 0, event.length.actual == 2 * event.length.normal && (isTurned || !isOwn) || isTurned && event.length.actual > 2 * event.length.normal {
                                func common(_ a: Int, _ b: Int) -> Int { b == 0 ? a : common(b, a % b) }
                                let actual = event.length.actual, normal = 2 * event.length.normal, own = common(actual, normal)
                                event.length = Length(type: 2 * event.length.type, dots: event.length.dots, actual: actual / own, normal: normal / own)
                            }
                            // The time that the file gives it counts, where the way of writing says another.
                            if !isGrace, !isWhole, abs(event.length.ticks - length) > 1.5 {
                                event.length = Self.length(for: length, like: event.length)
                                left["lengths as they were written", default: 0] += 1
                            }
                            tuplets.read(e, voice: "\(number) \(index) \(voice)", isOwn: isOwn, into: &event.length)
                            if isHidden { event = Event(gap: max(0, Int((begin + length - own.written).rounded()))) }
                            slurs.read(e, voice: "\(number) \(voice)", staff: hand, at: Double(index) * 100_000 + now, into: &event)
                            if isOwn { event.beam = ["continue", "end"].contains(e.all("beam").first { $0.attributes["number"] ?? "1" == "1" }?.text) }
                            let at = (e.attributes["comment"] ?? "").components(separatedBy: "imgpos:").dropFirst().first?.split(whereSeparator: { !"-0123456789".contains($0) }).prefix(2).compactMap { Int($0) } ?? []
                            if at.count == 2 { event.spot = CGPoint(x: at[0], y: at[1]) }
                            own.events.append(event)
                            if !isGrace {
                                (last, now) = (now, now + length)
                                own.last = (own.end, own.written, length, pitch == nil ? own.events.count - 1 : nil)
                                let tick = Int(begin.rounded())
                                if times[tick] != tick { times[tick] = Int(own.written.rounded()) }
                                own.end = begin + length
                                own.written += event.gap.map(Double.init) ?? (event.length.type == 0 ? length : event.length.ticks)
                            }
                        }
                        if !isGrace || own.staff.isEmpty { own.staff[hand, default: 0] += 1 }
                        voices[lane] = own
                    default: break
                    }
                    longest = max(longest, now)
                }
                _ = last
                place = 0
                for name in order {
                    var own = voices[name]!
                    let staff = own.staff.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 0
                    // A note's staff was written down as its own; here it becomes "the other one".
                    for i in own.events.indices { own.events[i].pitches = own.events[i].pitches.map { var own = $0; own.isAcross = own.isAcross != (staff == 1); if own.isFingerBelow == (staff == 1) { own.isFingerBelow = nil }; return own }.sorted { $0.key < $1.key } }
                    if own.events.contains(where: { $0.gap == nil || $0.slurs != nil }) { bars[index].voices.append(Voice(staff: staff, events: own.events)) }
                    place += 1
                }
                // Times that a file rounds: a clef, the end of an octave line or a sign that is meant for a note has the note's time.
                let begins = Set(bars[index].voices.suffix(place).flatMap { voice in zip(voice.events, Self.starts(voice.events, bar: Int(longest))).filter { $0.0.gap == nil }.map(\.1) })
                func near(_ tick: Int) -> Int { times[tick] ?? (tick == 0 || begins.contains(tick) ? tick : begins.filter { abs($0 - tick) <= 5 }.min { abs($0 - tick) < abs($1 - tick) } ?? tick) }
                for own in bars[index].clefs.indices { bars[index].clefs[own].tick = near(bars[index].clefs[own].tick) }
                for own in shifts.indices where shifts[own].bar == index { shifts[own].tick = near(shifts[own].tick) }
                for own in signsBefore..<(bars[index].signs?.count ?? signsBefore) { bars[index].signs![own].tick = times[bars[index].signs![own].tick] ?? bars[index].signs![own].tick }
                if abs(longest - Double(time.ticks)) > 1, longest > 0, piano != nil || number == 0 { bars[index].ticks = Int(longest.rounded()) }
            }
            // A file goes voice by voice: the end of a line can stand in it before its beginning. A line that never ends reaches to the end of its bar.
            var lines: [Int: (up: Int, bar: Int, tick: Int)] = [:]
            for own in shifts.sorted(by: { ($0.bar, $0.tick, abs($0.up)) < ($1.bar, $1.tick, abs($1.up)) }) {
                if let begun = lines.removeValue(forKey: own.staff) {
                    let ends = own.up == 0 || own.bar == begun.bar
                    spans.append((begun.up, own.staff, begun.bar, begun.tick, ends ? own.bar : begun.bar + 1, ends ? own.tick : 0))
                }
                if own.up != 0 { lines[own.staff] = (own.up, own.bar, own.tick) }
            }
            for (staff, own) in lines { spans.append((own.up, staff, own.bar, own.tick, own.bar + 1, 0)) }
        }
        if let ending { endings.append((ending.bar...ending.bar, ending.name)) }
        for own in endings { for bar in own.bars { bars[bar].ending = own.name } }
        for own in spans.sorted(by: { ($0.bar, $0.tick) < ($1.bar, $1.tick) }) {
            for bar in own.bar...min(own.last, bars.count - 1) {
                let from = bar == own.bar ? own.tick : 0, whole = ticks(of: bar), to = bar == own.last && own.end < whole ? own.end : nil
                if from < to ?? whole { bars[bar].octaves = (bars[bar].octaves ?? []) + [Octaves(staff: own.staff, from: from, to: to, up: own.up)] }
            }
        }
        slursToNotes()
        for index in bars.indices {
            // A voice in silence, of which only the end of a slur was needed.
            bars[index].voices.removeAll { $0.events.allSatisfy { $0.gap != nil } }
            for staff in 0...1 where !bars[index].voices.contains(where: { $0.staff == staff }) { bars[index].voices.append(Voice(staff: staff, events: [Event(length: Length(type: 0))])) }
            // Something has to stand at the beginning.
            if bars[index].voices.allSatisfy({ $0.events[0].gap != nil }) {
                let gap = bars[index].voices[0].events[0].gap!, rest = Self.length(for: Double(gap), like: Length.filling(gap))
                bars[index].voices[0].events[0] = Event(length: rest)
                if gap - Int(rest.ticks) > 0 { bars[index].voices[0].events.insert(Event(gap: gap - Int(rest.ticks)), at: 1) }
            }
            // A clef at the end of a bar is one for the next.
            for clef in bars[index].clefs where clef.tick >= ticks(of: index) && clef.tick > 0 {
                bars[index].clefs.removeAll { $0 == clef }
                if index + 1 < bars.count, !bars[index + 1].clefs.contains(where: { $0.staff == clef.staff && $0.tick == 0 }) { bars[index + 1].clefs.insert(Clef(staff: clef.staff, sign: clef.sign, line: clef.line), at: 0) }
            }
            bars[index].sortSigns()
            bars[index].voices = bars[index].voices.enumerated().sorted { ($0.element.staff, $0.offset) < ($1.element.staff, $1.offset) }.map(\.element)
        }
        numberHairpins()
        while let last = bars.last, bars.count > 1, last.isBare { bars.removeLast() }
        if isOwn { usualBeams() }
        if isBroken { throw Unfit("a damaged file: some of its notes have no length that can be") }
        guard bars.contains(where: { $0.voices.contains { $0.events.contains { !$0.pitches.isEmpty } } }) else { throw Unfit("no notes") }
        if bars[0].sharps == nil { bars[0].sharps = 0 }
        // The words stand in any part.
        for part in all {
            for (index, measure) in part.all("measure").prefix(bars.count).enumerated() where bars[index].swing == nil { bars[index].swing = measure.all("direction").compactMap(Self.swing).last }
        }
        if Music.isEither(root) { either = true }
        for own in Music.swings(root) { if let bar = begins.dropLast().firstIndex(of: own.tick) { bars[bar].swing = own.unit } }
        isMinor = mode == "minor" || mode != "major" && looksMinor
        let of = "\(title), \(bars.count) bars"
        if !left.isEmpty { log.notice("not taken from the score \(of, privacy: .public): \(left.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", "), privacy: .public)") }
    }

    /// On its staff, which `isAcross` holds until the voice's own staff is known.
    private static func pitch(_ e: Node, _ staff: Int) -> Pitch? {
        guard let step = e.text("pitch/step").flatMap({ Music.letters.firstIndex(of: $0) }), let octave = e.number("pitch/octave"), (-1...10).contains(octave) else { return nil }
        var own = Pitch(step: step + 7 * octave, alter: max(-3, min(3, e.number("pitch/alter") ?? 0)), isTied: e.all("tie").contains { $0.attributes["type"] == "start" }, isAcross: staff == 1)
        own.finger = finger(e)
        own.isFingerBelow = e.all("notations/technical/fingering").compactMap { $0.attributes["placement"] }.first.map { $0 == "below" }
        if e.first("accidental")?.attributes["cautionary"] == "yes" { own.sign = true }
        return own
    }

    /// For a sheet that was read before the app told silence from rounding, and kept the notes of a file that it does not print: without the silences that only make
    /// good what the file had cut off its notes, and without the played notes of an ornament.
    mutating func mend() {
        for bar in bars.indices {
            let whole = ticks(of: bar), all = bars[bar].voices
            bars[bar].voices.removeAll { Self.plays($0, all, bar: whole) }
            var times: [Int: Int] = [:]
            for own in bars[bar].voices.indices {
                let events = bars[bar].voices[own].events
                guard events.contains(where: { $0.gap != nil }), events.contains(where: { $0.gap == nil && $0.length.isTuplet }) else { continue }
                var lane = Lane(), now = 0.0, moved: [Int: Int] = [:]
                for event in events {
                    if let gap = event.gap {
                        now += Double(gap)
                        // One that is a whole length as it stands, and would be none without the rounding, is a silence of the music: this file cut nothing off.
                        if gap >= 120, gap % 30 == 0, Int((now - lane.written).rounded()) % 30 != 0 { lane.events.append(Event(gap: gap)); lane.written += Double(gap) } else { lane.wait(until: now) }
                        continue
                    }
                    let tick = Int(now.rounded())
                    if moved[tick] != tick { moved[tick] = Int(lane.written.rounded()) }
                    lane.events.append(event)
                    if event.isGrace { continue }
                    let length = event.length.type == 0 ? Double(whole) : event.length.ticks
                    lane.written += length
                    // As the file has it.
                    now += length.rounded(.down)
                }
                // One that fills its bar with all its silences has lost nothing.
                func fills(_ events: [Event]) -> Bool { abs(Self.starts(events, bar: whole).last! - whole) <= 1 }
                if fills(events), !fills(lane.events) { continue }
                bars[bar].voices[own].events = lane.events
                times.merge(moved) { $1 }
            }
            for own in bars[bar].signs?.indices ?? 0..<0 { bars[bar].signs![own].tick = times[bars[bar].signs![own].tick] ?? bars[bar].signs![own].tick }
        }
    }

    /// A voice of nothing but a few quick notes beside a note with the sign of an ornament, next to it and as long together, is how a program plays the ornament.
    private static func plays(_ voice: Voice, _ all: [Voice], bar: Int) -> Bool {
        let notes = zip(voice.events, starts(voice.events, bar: bar)).filter { $0.0.gap == nil }
        guard let first = notes.first, notes.count > 1, notes.allSatisfy({ !$0.0.pitches.isEmpty && $0.0.length.type >= 32 }) else { return false }
        let steps = notes.flatMap { $0.0.pitches.map(\.step) }, long = notes.reduce(0) { $0 + $1.0.length.ticks }
        return all.contains { other in
            other.staff == voice.staff && other != voice && zip(other.events, starts(other.events, bar: bar)).contains { event, start in
                !event.isGrace && abs(start - first.1) <= 5 && !event.marks.isDisjoint(with: ornaments) && abs(event.length.ticks - long) <= 5
                    && event.pitches.contains { main in steps.allSatisfy { abs($0 - main.step) <= 1 } }
            }
        }
    }

    /// The way to write a length in ticks.
    private static func length(for ticks: Double, like written: Length) -> Length {
        // One that is nearly right adds up over many notes: only where there is no better one. A 256th is a 128th in a group twice as dense.
        for bound in [0.2, 1] {
            for (actual, normal) in [(1, 1), (written.actual, written.normal), (3, 2), (6, 4), (5, 4), (7, 4), (7, 8), (9, 8), (2, 3), (4, 3), (2 * written.actual, written.normal), (4 * written.actual, written.normal)] {
                for type in [1, 2, 4, 8, 16, 32, 64, 128] {
                    for dots in 0...2 {
                        let own = Length(type: type, dots: dots, actual: actual, normal: normal)
                        if abs(own.ticks - ticks) < bound { return own }
                    }
                }
            }
        }
        return written
    }

    /// Without a word on it: by the bass at the end and the raised seventh.
    var looksMinor: Bool {
        let sharps = sharps(at: bars.count - 1), tonic = ((7 * sharps + 9) % 12 + 12) % 12
        let last = bars.last!.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } }.min() ?? 0
        let keys = bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map { $0.key % 12 } } } }
        let raised = keys.filter { $0 == (tonic + 11) % 12 }.count, plain = keys.filter { $0 == (tonic + 10) % 12 }.count
        return last % 12 == tonic || last % 12 != (tonic + 3) % 12 && raised > plain
    }
}

/// The files of a zip archive, unpacked when asked for.
enum Zip {
    static func files(_ data: Data) throws -> [String: () throws -> Data] {
        let bytes = [UInt8](data)
        func number(_ at: Int, _ size: Int) -> Int { at + size <= bytes.count ? (0..<size).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) } : 0 }
        guard bytes.count >= 22, let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 65_557), by: -1).first(where: { number($0, 4) == 0x0605_4b50 }) else { throw CocoaError(.fileReadCorruptFile) }
        var out: [String: () throws -> Data] = [:], at = number(end + 16, 4)
        for _ in 0..<number(end + 10, 2) {
            guard number(at, 4) == 0x0201_4b50, at + 46 + number(at + 28, 2) <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            let method = number(at + 10, 2), packed = number(at + 20, 4), size = number(at + 24, 4), name = number(at + 28, 2), head = number(at + 42, 4)
            out[String(decoding: bytes[at + 46..<at + 46 + name], as: UTF8.self)] = {
                let first = head + 30 + number(head + 26, 2) + number(head + 28, 2)
                // A score is small; anything else is refused.
                guard first + packed <= bytes.count, size < 100_000_000, method == 0 || method == 8 else { throw CocoaError(.fileReadCorruptFile) }
                let part = Data(bytes[first..<first + packed])
                return method == 0 ? part : try (part as NSData).decompressed(using: .zlib) as Data
            }
            at += 46 + name + number(at + 30, 2) + number(at + 32, 2)
        }
        return out
    }
}
