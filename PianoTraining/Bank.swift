import CoreGraphics
import Foundation

/// The exercises of one book and grade in every key, engraved in advance (tools/sight-reading/make-bank.py), with 48 ticks
/// to a quarter.
struct Bank {
    struct Entry { let exercise: Int, key: MusicKey, offset: Int, metre: String }

    let entries: [Entry]
    /// Of every line, in the units of the drawing: 180 to a staff space.
    let width: Double
    private let data: Data

    /// The file of a grade; it is not in the repository (README.md).
    static func file(_ grade: Int) -> URL? { Bundle.main.url(forResource: "Bach-\(grade)", withExtension: "bank") }

    init(_ url: URL) throws {
        data = try Data(contentsOf: url, options: .mappedIfSafe)
        func number<T: FixedWidthInteger>(_ type: T.Type, _ offset: Int, _ data: Data) -> Int {
            Int(T(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: T.self) }))
        }
        guard data.prefix(4) == Data("SRB2".utf8) else { throw CocoaError(.fileReadCorruptFile) }
        width = Double(number(UInt32.self, 8, data))
        entries = (0..<number(UInt32.self, 4, data)).map { [data] index in
            let at = 12 + 8 * index
            let offset = number(UInt32.self, at + 4, data)
            return Entry(exercise: number(UInt16.self, at, data), key: MusicKey(rawValue: number(UInt16.self, at + 2, data)), offset: offset,
                         metre: "\(number(Int16.self, offset, data))/\(number(Int16.self, offset + 2, data))")
        }
    }

    /// How many notes a quarter has on average.
    func density(_ entry: Entry) -> Double {
        data.withUnsafeBytes { bytes in
            func number(_ index: Int) -> Int { Int(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: entry.offset + 2 * index, as: Int16.self))) }
            return Double((0..<number(5)).filter { number(6 + 6 * $0) > 0 }.count * 48) / Double(number(3))
        }
    }

    func piece(_ entry: Entry) -> Piece {
        data.withUnsafeBytes { bytes in
            var at = entry.offset
            func next() -> Int {
                defer { at += 2 }
                return Int(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: at, as: Int16.self)))
            }
            func time() -> Int { next() * Piece.quarter / 48 }
            let beats = next(), unit = next(), upbeat = time(), ticks = time(), lines = next(), notes = next()
            return Piece(exercise: entry.exercise, key: entry.key, beats: beats, unit: unit, upbeat: upbeat, ticks: ticks,
                         notes: (0..<notes).map { _ in
                             Piece.Note(key: next(), start: time(), end: time(), staff: next(), voice: next(), touch: Piece.Touch(rawValue: next())!)
                         },
                         lines: (0..<lines).map { _ in
                             let start = time(), end = time(), height = next(), staves = [next(), next()]
                             let counts = (0..<4).map { _ in next() }
                             return Piece.Line(start: start, end: end, height: height, staves: staves,
                                               columns: (0..<counts[0]).map { _ in .init(tick: time(), x: next()) },
                                               glyphs: (0..<counts[1]).map { _ in .init(note: next(), code: 0xE000 + next(), x: next(), y: next()) },
                                               strokes: (0..<counts[2]).map { _ in .init(note: next(), x1: next(), y1: next(), x2: next(), y2: next(), width: next()) },
                                               shapes: (0..<counts[3]).map { _ in
                                                   .init(note: next(), curved: next() == 1, points: (0..<next()).map { _ in CGPoint(x: next(), y: next()) })
                                               })
                         })
        }
    }
}

/// The exercises of a session in random order, a number of them in one key before the key changes. Each exercise comes
/// once before any comes again, then in a key that it has not been in yet. Major and minor exercises are other ones:
/// within a key the one kind may begin its next round while the other still has some.
struct Stack {
    private struct Kind {
        let entries: [Int: [MusicKey: Bank.Entry]]
        let keys: Set<MusicKey>
        /// The last one comes next.
        var stack: [Int] = []
        var unused: [Int: Set<MusicKey>] = [:]

        init(_ all: [Bank.Entry]) {
            entries = Dictionary(grouping: all, by: \.exercise).mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.key, $0) }) }
            keys = Set(all.map(\.key))
        }

        /// The keys that an exercise has not been in; all of its keys once it was in each.
        func fresh(_ exercise: Int) -> Set<MusicKey> { unused[exercise].flatMap { $0.isEmpty ? nil : $0 } ?? entries[exercise].map { Set($0.keys) } ?? [] }

        /// `metre`: one of this metre, if there is one left.
        mutating func pop(_ key: MusicKey, after last: Int?, metre: String? = nil) -> Bank.Entry {
            // On few keys an exercise does not lie in each key.
            func isIn(_ exercise: Int) -> Bool { entries[exercise]?[key] != nil }
            if !stack.contains(where: isIn) { stack = entries.keys.shuffled() }
            let index = metre.flatMap { metre in stack.lastIndex { $0 != last && fresh($0).contains(key) && entries[$0]?[key]?.metre == metre } } ?? stack.lastIndex { $0 != last && fresh($0).contains(key) }
                ?? stack.lastIndex { $0 != last && isIn($0) } ?? stack.lastIndex(where: isIn)!
            let exercise = stack.remove(at: index)
            unused[exercise] = fresh(exercise).subtracting([key])
            return entries[exercise]![key]!
        }
    }

    private var kinds: [Kind]
    private let perKey: Int
    /// The kind and the key now, and how many are still to come in it.
    private var now: (kind: Int, key: MusicKey)?
    private var left = 0
    private var last: Int?, metre: String?

    /// `lies`: the keyboard has the keys for it. The pile begins anew for ever: what does not lie on them is never in it.
    init(_ bank: Bank, keys: Set<MusicKey>, perKey: Int, lies: (Bank.Entry) -> Bool = { _ in true }) {
        let all = bank.entries.filter { keys.contains($0.key) && lies($0) }
        kinds = [false, true].map { minor in all.filter { $0.key.isMinor == minor } }
            .filter { !$0.isEmpty }.map(Kind.init)
        self.perKey = perKey
    }

    mutating func pop() -> Bank.Entry? {
        guard !kinds.isEmpty else { return nil }
        if left == 0 {
            now = change()
            left = perKey
        }
        // Those in a row have one metre, so that they can be played through.
        let entry = kinds[now!.kind].pop(now!.key, after: last, metre: left < perKey ? metre : nil)
        left -= 1
        (last, metre) = (entry.exercise, entry.metre)
        return entry
    }

    /// The next exercise in this key; only one of this metre, if it is given.
    mutating func pop(in key: MusicKey, metre: String? = nil) -> Bank.Entry? {
        guard let kind = kinds.firstIndex(where: { $0.keys.contains(key) }) else { return nil }
        if let metre {
            guard kinds[kind].stack.contains(where: { $0 != last && kinds[kind].fresh($0).contains(key) && kinds[kind].entries[$0]?[key]?.metre == metre }) else { return nil }
            let entry = kinds[kind].pop(key, after: last, metre: metre)
            last = entry.exercise
            return entry
        }
        let entry = kinds[kind].pop(key, after: last)
        last = entry.exercise
        return entry
    }

    /// Another key, of a kind that still has exercises; the same key only where no other is left.
    private mutating func change() -> (kind: Int, key: MusicKey) {
        if kinds.allSatisfy(\.stack.isEmpty) { for index in kinds.indices { kinds[index].stack = kinds[index].entries.keys.shuffled() } }
        let open = kinds.indices.filter { !kinds[$0].stack.isEmpty }, others = open.filter { kinds[$0].keys != now.map { [$0.key] } }
        // As likely as the exercises that each still has.
        let kind = (others.isEmpty ? open : others).flatMap { Array(repeating: $0, count: kinds[$0].stack.count) }.randomElement()!
        let next = kinds[kind].stack.last { $0 != last } ?? kinds[kind].stack.last!
        func other(_ keys: Set<MusicKey>) -> MusicKey? { keys.filter { $0 != now?.key }.randomElement() }
        return (kind, other(kinds[kind].fresh(next)) ?? other(kinds[kind].keys) ?? kinds[kind].keys.first!)
    }
}

/// An exercise in one key. Times are ticks, 480 to a quarter note.
struct Piece {
    static let quarter = 480

    /// Legato: under a slur, with a note of the slur after it. Of grace notes it counts whether one was played; of an ornament the beginning,
    /// the keys, and whether it was played, of a rolled chord only the beginning. Portato: dots under a slur, or a dot with a line.
    enum Touch: Int { case plain, legato, staccato, grace, ornament, rolled, tenuto, portato }
    /// What else the page says of a note.
    struct Marks: OptionSet { let rawValue: Int; static let accent = Marks(rawValue: 1), fermata = Marks(rawValue: 2) }
    /// `key` is 0 for a rest. A note tied to the one before has no length of its own.
    /// `staff`: 0 for the right hand, 1 for the left one. `row`: the staff on which it stands, where there are more than two.
    struct Note {
        let key: Int, start: Int, end: Int, staff: Int, voice: Int, touch: Touch
        var row: Int?
        /// Where each of the notes begins that are tied to it, and the last one.
        var ties: [Int] = []
        var last: Int? { ties.last }
        var marks: Marks = []
        var ornament: Ornament?
        /// So many ticks later a long grace note before it puts it: there it is as right as on its beat.
        var leans: Int?
        var place: Int { row ?? staff }
    }
    /// The keys above and below its note that an ornament goes to. How many strokes, how fast, and whether it begins with the note or the key beside it, is free
    /// (C. P. E. Bach, "Versuch", chapter 2; J. S. Bach's table for Wilhelm Friedemann).
    struct Ornament: Equatable {
        /// Which of the two comes first; `ending`: the key below only at the end, after the one above, as a trill closes.
        enum Order { case free, above, below, ending }
        var above: Set<Int> = [], below: Set<Int> = [], order = Order.free, isKnown = true
        /// Half steps to the key beside a note, by the signs that its letter may have there, first the one that is played. `natural`: to the letter without a sign; `way`: so many steps up or down, each a half or a whole one.
        static func steps(_ signs: [Int], natural: Int, way: Int) -> [Int] {
            let side = way.signum(), all = signs.map { natural + $0 }.filter { (1...2 * abs(way)).contains($0 * side) }
            return all.isEmpty ? [side * min(2, max(1, (natural + signs[0]) * side))] : all
        }
        /// Of a sign that the app does not know: these keys may be played, and none has to be.
        static func any(_ key: Int) -> Ornament { Ornament(above: [key + 1, key + 2], below: [key - 1, key - 2], isKnown: false) }
    }
    struct Column { let tick: Int, x: Int }
    /// `upright`: added to the code of a sign that is turned to stand on its left end, as the wave of a rolled chord.
    struct Glyph { let note: Int, code: Int, x: Int, y: Int; static let upright = 0x40000 }
    struct Stroke { let note: Int, x1: Int, y1: Int, x2: Int, y2: Int, width: Int }
    struct Shape { let note: Int, curved: Bool, points: [CGPoint] }
    /// Text beside the notes, in parts of one style each; a part in the music font has its signs. `anchor`: 0 where it begins at x, 0.5 where its middle is there.
    struct Word {
        struct Part { var text: String, size: Double, isMusic = false, isBold = false, isItalic = false }
        var x: Int, y: Int, anchor = 0.0, parts: [Part]
        func moved(_ down: Int) -> Word { var own = self; own.y += down; return own }
    }
    struct Line {
        let start: Int, end: Int, height: Int
        /// The top line of each staff.
        let staves: [Int]
        let columns: [Column]
        let glyphs: [Glyph]
        let strokes: [Stroke]
        let shapes: [Shape]
        var words: [Word] = []

        /// Where a time stands: between the notes before and after it.
        func x(_ tick: Double) -> Double {
            guard let next = columns.firstIndex(where: { Double($0.tick) > tick }) else { return Double(columns.last!.x) }
            guard next > 0 else { return Double(columns[0].x) }
            let a = columns[next - 1], b = columns[next]
            return Double(a.x) + Double(b.x - a.x) * (tick - Double(a.tick)) / Double(b.tick - a.tick)
        }

        /// The bar lines without the first one: they belong to no note and cross the whole upper staff, as the stem of a chord may, which has a number below -1; two close together are one.
        var edges: [Double] {
            let through = strokes.filter { $0.note == -1 && $0.x1 == $0.x2 && min($0.y1, $0.y2) <= staves[0] && max($0.y1, $0.y2) >= staves[0] + 4 * Engraver.space }.map { Double($0.x1) }.sorted()
            return through.dropFirst().reduce(into: []) { out, x in if x - (out.last ?? through[0]) > Double(Engraver.space) { out.append(x) } else if !out.isEmpty { out[out.count - 1] = x } }
        }

        /// The line as it stands where the music goes on in the next exercise: the book's double bar line at the end becomes a plain one.
        var goingOn: Line {
            let isBar = { (stroke: Stroke) in stroke.note == -1 && stroke.x1 == stroke.x2 }
            guard let thick = strokes.last(where: { isBar($0) && $0.width > Engraver.space / 3 && Double($0.x1) == edges.last }) else { return self }
            let plain = strokes.compactMap { stroke -> Stroke? in
                guard isBar(stroke), abs(stroke.x1 - thick.x1) < Engraver.space else { return stroke }
                return stroke.width == thick.width ? nil : Stroke(note: stroke.note, x1: thick.x1, y1: stroke.y1, x2: thick.x1, y2: stroke.y2, width: stroke.width)
            }
            return Line(start: start, end: end, height: height, staves: staves, columns: columns, glyphs: glyphs, strokes: plain, shapes: shapes, words: words)
        }

        /// Where the cursor stands at a moment, from the left end: on the beat or the bar that has begun, or between them, but never beyond the
        /// bar line before the next bar begins; note by note on each beat, too, through rests and held notes. `bars`: where they begin.
        /// `beat`: where the beat began that sounds now.
        func cursor(_ now: Double, _ kind: Cursor, beat: Int, bars: [Int], edges: [Double]) -> Double {
            let begun = columns.dropLast().last { Double($0.tick) <= now } ?? columns[0]
            guard let bar = bars.last(where: { Double($0) <= now }) else { return Double(begun.x) }
            let end = bars.first { $0 > bar } ?? self.end
            func place(_ tick: Double) -> Double {
                guard let last = columns.last(where: { Double($0.tick) <= tick }), let next = columns.first(where: { Double($0.tick) > tick }) else { return x(tick) }
                guard next.tick >= end, let edge = edges.first(where: { $0 > Double(last.x) }) else { return x(tick) }
                let room = max(0, min(Double(next.x), edge - 1.7 * Double(Engraver.space)) - Double(last.x))
                return Double(last.x) + room * (tick - Double(last.tick)) / Double(next.tick - last.tick)
            }
            let last = Double(max(start, bar, beat))
            switch kind {
            case .notes: return Double(begun.tick) >= last ? Double(begun.x) : place(last)
            case .bars: return place(Double(max(start, bar)))
            case .beats: return place(last)
            case .smooth: return place(now)
            }
        }
    }

    let exercise: Int
    let key: MusicKey
    /// The metre: 4 and 4, or 3 and 2.
    let beats: Int, unit: Int
    /// Before the first bar line; 0 when the exercise begins with a whole bar.
    let upbeat: Int
    let ticks: Int
    let notes: [Note]
    let lines: [Line]
    /// Dynamics from 0 (ppp) to 7 (fff), hairpins, and the right pedal down and up, in the order of time.
    struct Sign: Equatable {
        enum Kind: Equatable { case level(Double), louder, softer, down, up }
        let kind: Kind, staff: Int, start: Int, end: Int

        /// What letters of loudness ask for: of the note at which they stand, a level or an accent, and where they end with p, `after` it. "fp denotes a forte followed immediately by piano", and "pf
        /// abbreviates poco forte" (Wikipedia, "Dynamics (music)"); "sfp. sforzato or sforzando immediately dropping to piano" (Dolmetsch, "musictheory21"). From three p or f on they are as soft or as loud as it goes.
        struct Letters: Equatable { var level: Double?, after: Double?, isAccent = false }
        static func letters(_ name: String) -> Letters? {
            if name == "pf" { return Letters(level: 4.5) }
            let soft = name.reversed().prefix { $0 == "p" }.count, head = String(name.dropLast(soft)), after = soft == 0 ? nil : Double(max(0, 3 - soft))
            if head.isEmpty { return after.map { Letters(level: $0) } }
            if head == "m" { return soft == 1 ? Letters(level: 3) : nil }
            if head == "mf" { return Letters(level: 4, after: after) }
            if head.allSatisfy({ $0 == "f" }) { return Letters(level: Double(min(7, 4 + head.count)), after: after) }
            return head.contains("f") && head.contains { "srz".contains($0) } && head.allSatisfy { "fsrz".contains($0) } ? Letters(after: after, isAccent: true) : nil
        }
        /// The same as signs: what comes after the note holds from the next tick on.
        static func read(_ name: String, staff: Int, at tick: Int) -> [Sign] {
            guard let own = letters(name) else { return [] }
            return [(own.level, tick), (own.after, tick + 1)].compactMap { level, at in level.map { Sign(kind: .level($0), staff: staff, start: at, end: at) } }
        }
    }
    var signs: [Sign] = []
    /// What a singer has above it: played by the app, not printed.
    var sung: [(key: Int, start: Int, end: Int)] = []
    /// Where the page asks for swing, in the order of time.
    var swings: [Swing] = []
    /// The page is even, and swung eighths are as right: a ballad is played both ways.
    var isEither = false
    /// Keys that a sign asks for besides the notes, from tick to tick (Signs.swift).
    struct Extra: Equatable { let keys: Set<Int>, start: Int, end: Int }
    var extras: [Extra] = []
    /// Where each bar begins and how it is counted; empty where all are as the metre says.
    var counted: [(start: Int, metre: Metre)] = []
    var metre: Metre { counted.first?.metre ?? Metre(beats, unit) }

    /// Where its bars begin, and its end.
    var begins: [Int] { counted.isEmpty ? [0] + stride(from: upbeat > 0 ? upbeat : bar, to: ticks, by: bar) + [ticks] : counted.map(\.start) + [ticks] }
    /// What the metre counts, and a bar.
    var beat: Int { 4 * Self.quarter / unit }
    var bar: Int { beats * beat }
    /// In 3/8, 6/8, 9/8 and 12/8 three of these are a beat.
    var isCompound: Bool { Self.isCompound(beats, unit) }
    static func isCompound(_ beats: Int, _ unit: Int) -> Bool { unit >= 8 && beats % 3 == 0 }

    /// How many quarter notes a beat of such a metre has.
    static func quarters(_ beats: Int, _ unit: Int) -> Double { isCompound(beats, unit) ? 12 / Double(unit) : 1 }
    /// In quarter notes where its bars have beats of several lengths.
    func tempo(_ quarters: Int) -> String { countedAs.tempo(quarters) }
    var countedAs: Metre { Set(counted.map(\.metre.quarters)).count > 1 ? Metre([4], 4) : metre }
    /// The bar in which a tick lies, from 0, and how that one is counted.
    func bar(at tick: Int) -> (number: Int, metre: Metre) {
        let number = max(0, min(begins.count - 2, begins.lastIndex { $0 <= tick } ?? 0))
        return (number, counted.isEmpty ? Metre(beats, unit) : counted[number].metre)
    }
}

/// A major or minor key by its signature, from seven flats to seven sharps.
struct MusicKey: Hashable, Codable, RawRepresentable {
    let rawValue: Int
    static let major = Set((0..<15).map(MusicKey.init))
    static let minor = Set((15..<30).map(MusicKey.init))

    init(rawValue: Int) { self.rawValue = rawValue }

    var isMinor: Bool { rawValue >= 15 }
    /// Negative for flats.
    var sharps: Int { rawValue % 15 - 7 }
    /// Of the other mode with the same signature.
    var relative: MusicKey { MusicKey(rawValue: (rawValue + 15) % 30) }
    /// The key so many half steps above, from five flats to six sharps; an octave away it is the same one.
    func moved(by shift: Int) -> MusicKey { shift % 12 == 0 ? self : MusicKey(rawValue: ((sharps + 7 * shift + 5) % 12 + 12) % 12 + 2 + (isMinor ? 15 : 0)) }

    var name: String {
        let place = sharps + (isMinor ? 4 : 1)
        let letter = Array("FCGDAEB")[(place + 7) % 7]
        return "\(letter)\(place < 0 ? "♭" : place > 6 ? "♯" : "")\(isMinor ? "m" : "")"
    }

    /// A key of the keyboard as a note: with the sign of the signature where that fits; in minor the raised seventh and sixth on their own letters, as the harmonic and the melodic
    /// minor scale have them, C♯ in D minor and F𝄪 in G♯ minor; else a sharp (a flat in flat keys).
    func written(_ key: Int) -> (note: Written, sign: Bool) {
        let order = [3, 0, 4, 1, 5, 2, 6]    // F C G D A E B, as letters from C
        let changed = Set(sharps > 0 ? order.prefix(sharps) : order.suffix(-min(sharps, 0)))
        let alter = sharps.signum()
        for step in (key / 12 - 1) * 7 - 1...(key / 12) * 7 {
            let note = Written(step: step, alter: changed.contains((step + 7) % 7) ? alter : 0)
            if step >= 0, note.key == key { return (note, false) }
        }
        for up in isMinor ? [6, 5] : [] {
            let letter = (order[(sharps + 11) % 7] + up) % 7
            if let note = Written(key: key, letter: letter), note.alter == (changed.contains(letter) ? alter : 0) + 1 { return (note, true) }
        }
        let natural = Written(key: key)
        if natural.alter == 0 { return (natural, true) }
        return (sharps < 0 ? Written(step: natural.step + 1, alter: -1) : natural, true)
    }
}

extension Piece.Line {
    /// The strokes that are ledger lines: at whole spaces from a staff, at most eight, and short. The widest is 3.8 spaces, under two notes side by side.
    func isLedger(_ stroke: Piece.Stroke) -> Bool {
        stroke.note == -1 && stroke.y1 == stroke.y2 && abs(stroke.x2 - stroke.x1) < 4 * 180 && staves.contains { top in
            let below = stroke.y1 - top
            return below % 180 == 0 && (-8 * 180..<0 ~= below || 5 * 180...12 * 180 ~= below)
        }
    }

    /// The heads of its notes.
    var heads: [Piece.Glyph] { glyphs.filter { $0.note >= 0 && (0xE0A0...0xE0AF).contains($0.code & 0xFFFF % 0x2000 | 0xE000) } }
}

extension Piece {
    /// This share of the notes, chord by chord: always the same ones of a piece, and more of them to the end. The first chord stays the longest.
    /// Rests go with the last of them.
    func secret(_ share: Double, _ hand: Int?, rests: Bool) -> Set<Int> {
        let own = notes.indices.filter { (notes[$0].key > 0 || rests && share >= 1) && ![.grace, .ornament].contains(notes[$0].touch) && (hand == nil || notes[$0].staff == hand) }
        let moments = Dictionary(grouping: own) { Self.order(notes[$0].start, notes[$0].staff) }.sorted { $0.key < $1.key }
        return Set(moments.prefix(Int((share * Double(moments.count)).rounded())).flatMap(\.value))
    }
    /// The same share of the chord symbols that stand at these ticks, one mostly with the note under it.
    static func secret(_ share: Double, of ticks: [Int]) -> Set<Int> {
        Set(ticks.sorted { order($0, 0) < order($1, 0) }.prefix(Int((share * Double(ticks.count)).rounded())))
    }
    private static func order(_ start: Int, _ staff: Int) -> UInt64 {
        (start == 0 ? UInt64(1) << 63 : 0) | (UInt64(start / 10 * 2 + staff + 1) &* 0x9E37_79B9_7F4A_7C15) >> 1
    }

    /// The first hidden one of the notes that a beam, slur or tie is over, unless it joins others that are seen: it comes up with that one. It would tell of notes that are only heard.
    func hidden(at shape: Shape, in line: Line, _ heads: [Glyph], _ secret: Set<Int>) -> Int? {
        let xs = shape.points.map(\.x), y = shape.points.map(\.y).reduce(0, +) / Double(max(1, shape.points.count))
        guard let low = xs.min(), let high = xs.max(), high - low < 0.9 * Double(line.columns.last!.x), let staff = line.staves.indices.min(by: { abs(Double(line.staves[$0]) + 360 - y) < abs(Double(line.staves[$1]) + 360 - y) }) else { return nil }
        // The curve begins behind the head, and that of a whole note is wide.
        let own = heads.filter { notes[$0.note].place == staff && Double($0.x) + 420 >= low && Double($0.x) <= high }
        let hidden = own.filter { secret.contains($0.note) }
        return Set(own.filter { !secret.contains($0.note) }.map { notes[$0.note].start }).count < 2 ? hidden.min { abs(Double($0.x) + 180 - low) < abs(Double($1.x) + 180 - low) }?.note : nil
    }

    /// Of each note the staff on which it stands and its ledger lines there, below the staff less than 0: as drawn, under the clef and the octave line that hold.
    var drawn: [(staff: Int, ledgers: Int)?] {
        var out = [(staff: Int, ledgers: Int)?](repeating: nil, count: notes.count)
        for line in lines {
            for head in line.glyphs where notes.indices.contains(head.note) && out[head.note] == nil && (0xE0A0...0xE0A4).contains(head.code) {
                let staff = notes[head.note].place, top = line.staves[staff]
                out[head.note] = (staff, max(0, top - head.y) / 180 - max(0, head.y - top - 4 * 180) / 180)
            }
        }
        return out
    }

    /// The line of each clef, as a step: G4, F3 and C4, and these an octave or two away.
    static let clefSteps = [0xE050: 32, 0xE07A: 32, 0xE062: 24, 0xE07C: 24, 0xE05C: 28, 0xE07B: 28,
                            0xE051: 18, 0xE052: 25, 0xE053: 39, 0xE054: 46, 0xE05D: 21, 0xE063: 10, 0xE064: 17, 0xE065: 31, 0xE066: 38]

    /// Each note as the page writes it: on the letter of its place under the clef that holds there, whatever octave line stands over it.
    var written: [Written?] {
        var out = [Written?](repeating: nil, count: notes.count)
        for line in lines {
            let clefs = line.glyphs.filter { $0.note < 0 && Self.clefSteps[$0.code] != nil }.sorted { $0.x < $1.x }
            func staff(_ y: Int) -> Int { line.staves.indices.min { abs(y - line.staves[$0] - 360) < abs(y - line.staves[$1] - 360) }! }
            let held = Dictionary(grouping: clefs) { staff($0.y) }
            for head in line.heads where notes.indices.contains(head.note) && notes[head.note].key > 0 && out[head.note] == nil {
                guard let clef = held[notes[head.note].place]?.last(where: { $0.x < head.x }) else { continue }
                let step = Self.clefSteps[clef.code]! + (clef.y - head.y) / 90
                out[head.note] = Written(key: notes[head.note].key, letter: (step % 7 + 7) % 7)
            }
        }
        return out
    }

    /// The hidden note that a ledger line is there for, if none that is seen needs it: the line stands between the staff and the note.
    func hidden(under stroke: Stroke, in line: Line, _ heads: [Glyph], _ secret: Set<Int>) -> Int? {
        guard line.isLedger(stroke) else { return nil }
        let own = heads.filter { head in
            let isAbove = stroke.y1 < line.staves[notes[head.note].place], slack = 45
            return head.x + 180 > min(stroke.x1, stroke.x2) && head.x < max(stroke.x1, stroke.x2) && (isAbove ? head.y <= stroke.y1 + slack : head.y >= stroke.y1 - slack)
        }
        return own.allSatisfy { secret.contains($0.note) } ? own.last?.note : nil
    }
}
