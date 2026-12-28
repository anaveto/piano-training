import Foundation

/// Some bars of a tune with chord symbols that Theory asks about, or all of it (tools/make-song-passages.py).
struct SongPassage {
    let tune: Tune, bars: Range<Int>
    /// Where the form is asked for, the tune stands alone on one staff, four bars to a line from this bar on; what is before it is an upbeat.
    var first: Int?

    /// "ewld-12@8-12"
    init?(_ id: String) {
        let parts = id.split(separator: "@"), ends = parts.last?.split(separator: "-").compactMap { Int($0) } ?? []
        guard parts.count == 2, ends.count == 2, let tune = LeadBook.shared.named[String(parts[0])], let song = tune.song, ends[0] < ends[1], ends[1] <= song.count else { return nil }
        (self.tune, bars) = (tune, ends[0]..<ends[1])
    }

    static func isTune(_ id: String) -> Bool { id.contains("@") }
    var whole: Int { tune.song!.whole }
    private var own: Tune.Extract { tune.song!.extract(bars, level: tune.level) }

    /// The rests before an upbeat, which do not stand there.
    var silent: Int {
        guard first ?? 0 > 0, let bar = own.bars.first else { return 0 }
        var ticks = 0.0
        for n in bar.n {
            guard n[0] < 0 else { break }
            ticks += n[2] == 0 ? Double(whole) : Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]).ticks
        }
        return Int(ticks.rounded())
    }
    var lines: Int { first.map { (bars.count - $0 + 3) / 4 } ?? 0 }

    /// The keys of the tune, as they are written, 0 to 11 from the tonic of its key, with how long each lasts within these ticks.
    func classes(_ part: Range<Int>) -> [Int: Int] {
        let from = bars.lowerBound * whole, tonic = Together.tonic(MusicKey(rawValue: tune.song!.sharps + (tune.minor ? 22 : 7)))
        var out: [Int: Int] = [:]
        for note in tune.song!.line where note.start < from + part.upperBound && note.end > from + part.lowerBound {
            out[(note.key - tonic + 120) % 12, default: 0] += min(note.end, from + part.upperBound) - max(note.start, from + part.lowerBound)
        }
        return out
    }

    /// The drawing: tune and symbols, and under a passage the chords. `stop`: from there on without symbols.
    func piece(in key: MusicKey, until stop: Int? = nil) throws -> Piece {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let ways: [LeadWay] = first == nil ? [.left, .roots] : [.whole]
        guard let made = ways.lazy.compactMap({ LeadExercise(tune, own, $0, sharps: key.sharps, tempo: 90, swings: false) }).first else { throw Music.Unfit("no lead sheet") }
        var sheet = made.sheet
        for (tick, name, _) in made.symbols where tick < stop ?? .max {
            sheet.bars[tick / whole].signs = (sheet.bars[tick / whole].signs ?? []) + [Sheet.Sign(name: "harmony", staff: 0, tick: tick % whole, text: name)]
        }
        guard let first else { return try sheet.engraved(engraver, flows: true).piece }
        for bar in sheet.bars.indices { sheet.bars[bar].voices = Array(sheet.bars[bar].voices.prefix(1)) }
        let silent = silent
        if silent > 0 {
            sheet.bars[0].voices[0].events.removeAll { [events = sheet.bars[0].voices[0].events] own in events.prefix { $0.pitches.isEmpty }.contains { $0 == own } && own.pitches.isEmpty }
            (sheet.bars[0].ticks, sheet.bars[0].signs) = (whole - silent, sheet.bars[0].signs?.filter { $0.tick >= silent }.map { var own = $0; own.tick -= silent; return own })
        }
        return try sheet.engraved(engraver, most: 5, flows: true, stops: Set(stride(from: first + 4, to: bars.count, by: 4)), single: true).piece
    }
}

extension Question {
    /// A question on a tune: its chords by their places in the key, where ii–V leads, the scale of a chord, and the form of the whole.
    mutating func ask(_ row: ExampleBook.Row, _ song: SongPassage) -> Bool {
        let rest = Quiz.rest(item), parts = rest.split(separator: ":").map(String.init), more = row.more, home = MusicKey(rawValue: key.sharps + (row.isMinor ? 22 : 7)), major = MusicKey(rawValue: key.sharps + 7)
        func numeral() -> Numeral? {
            guard let letter = more[0] as? Int, let semitones = more[1] as? Int, let type = (more[2] as? String).flatMap(ChordType.init) else { return nil }
            return Numeral(letter: letter, semitones: semitones, type: type)
        }
        func chord(_ own: Numeral, from least: Int) -> [Written] {
            let root = own.root(in: major)
            var low = Written(step: root.letter, alter: root.alter)
            while low.key < least { low.step += 7 }
            return own.type.intervals.map { Self.above(low, $0.letters, $0.semitones) }
        }
        func choose(_ all: [String], _ right: Int) { (choices, answer) = (all, [[Written(key: Self.keys[right])]]) }
        switch kind {
        case .chart:
            guard let own = numeral(), let name = parts.last else { return false }
            if let bar = more.count > 4 ? more[4] as? Int : nil, bar > 0, Bool.random() {
                choose((0..<song.bars.count).map { ["First bar", "Second bar", "Third bar", "Fourth bar", "Fifth bar"][$0] }, bar - 1)
                (asks, example!.isSecret) = ("In which bar is \(name)? The key is \(key.full)", true)
            } else {
                let all = (Quiz.lookalikes(name, isMinor: key.isMinor, isExact: false) + [name]).shuffled()
                choose(all, all.firstIndex(of: name)!)
                asks = "Which chord is coloured? The key is \(key.full)"
            }
            says = "\(name) in \(key.full): \(own.symbol(in: major))"
        case .aims:
            guard let goal = numeral(), let end = more[5] as? Int, let marked = example?.marked else { return false }
            let notes = chord(goal, from: 52)
            (example!.stop, example!.end, example!.tones) = (marked.upperBound, end, notes.map { $0.key % 12 })
            (answer, may) = ([notes], [goal.type.intervals[1].semitones == 3 ? [(notes[0].key + 10) % 12] : [(notes[0].key + 10) % 12, (notes[0].key + 11) % 12]])
            (asks, says) = ("ii and V are coloured. Play the chord that they lead to", "ii–V of \(parts.last!) in \(key.full), then \(goal.symbol(in: major))")
        case .suits:
            guard let own = numeral(), let marked = example?.marked else { return false }
            let slots = Self.scale(own, in: home, over: song.classes(marked)), root = chord(own, from: 57)[0]
            answer = (slots.map { Self.above(root, $0.letters, $0.semitones) } + [Self.above(root, 7, 12)]).map { [$0] }
            for (place, slot) in slots.enumerated() where !slot.others.isEmpty { others[place] = slot.others.map { [Self.above(root, slot.letters, $0)] } }
            (isLine, example!.isFree) = (true, true)
            asks = "\(own.symbol(in: major)) is \(parts.last!) in \(key.full). Play a scale that goes with it, from \(Chord.name(root)) to \(Chord.name(root))"
            says = "Over \(own.symbol(in: major)): " + answer.map { Chord.name($0[0]) }.joined(separator: " ")
        case .returns:
            guard let first = more[1] as? Int, let size = more[2] as? Int, let start = more[3] as? Int, let form = more[4] as? String else { return false }
            // Where the first part comes yet another time, it comes back as well.
            let again = Set(form.enumerated().filter { $0.element == "A" }.map { $0.offset * size / 4 }), right = (start - first) / 4, count = song.lines
            let near = Set([1, 2, 3, 4, 5].flatMap { [right - $0, right + $0] }.filter { (1..<count).contains($0) && !(rest == "first" && again.contains($0)) }.prefix(4))
            let some = near.union([right]).sorted()
            choose(some.map { "Line \($0 + 1)" }, some.firstIndex(of: right)!)
            asks = ["first": "The coloured part is the first one. In which line does it come back?", "bridge": "The first part is coloured. In which line does the bridge begin?", "chorus": "It begins with the verse. In which line does the chorus begin?"][rest]
            says = ["first": "The first part comes back in line \(right + 1)", "bridge": "The bridge begins in line \(right + 1)", "chorus": "The chorus begins in line \(right + 1)"][rest] ?? ""
            example!.heard = [first, start].map { $0 * song.whole - song.silent..<($0 + min(4, size)) * song.whole - song.silent }
        case .built:
            guard let first = more[1] as? Int, let size = more[2] as? Int else { return false }
            let all = ([rest] + Quiz.forms.map(\.id).filter { $0 != rest }.prefix(5).shuffled().prefix(4)).shuffled()
            choose(all.map(Quiz.form), all.firstIndex(of: rest)!)
            (asks, says) = (rest == "blues" || size == 4 ? "How is this tune built?" : "How is this tune built? Each part has \(size) bars", Quiz.form(rest))
            example!.heard = (0..<(rest == "blues" ? 3 : 4)).map { (first + $0 * size) * song.whole - song.silent..<(first + $0 * size + 2) * song.whole - song.silent }
        case .section:
            guard let marked = example?.marked, let right = Quiz.sections.firstIndex(where: { $0.id == rest }) else { return false }
            choose(Quiz.sections.map(\.name), right)
            (asks, says) = ("Which part of the tune is coloured?", Quiz.sections[right].name)
            example!.heard = [marked.lowerBound..<min(marked.upperBound, marked.lowerBound + 4 * song.whole)]
        default: return false
        }
        return true
    }

    /// One note of a scale from its root: letters and half steps, and what is as good there.
    struct Slot { let letters: Int, semitones: Int, others: [Int] }

    /// The scale of a chord that the tune's own notes over it agree with. A ninth, a fourth or a sixth that the tune leaves open may be another one.
    static func scale(_ chord: Numeral, in key: MusicKey, over tune: [Int: Int]) -> [Slot] {
        let own = Numeral(letter: chord.letter, semitones: (chord.semitones - (key.isMinor ? 9 : 0) + 12) % 12, type: chord.type), root = (Together.tonic(key) + own.semitones) % 12
        let steps = SoloExercise.scale(own, in: key).map { ($0 - root + 12) % 12 }.sorted(), tones = Set(chord.type.intervals.map { $0.semitones % 12 }), heard = Set(tune.filter { $0.value >= 240 }.keys.map { ($0 - own.semitones + 12) % 12 })
        guard steps.count == 7 else { return zip(steps, [0, 1, 2, 3, 4, 5, 5, 6]).map { Slot(letters: $1, semitones: $0, others: []) } }
        return steps.enumerated().map { letters, step in
            let pair: [Int] = if tones.contains(step) { [] } else if letters == 1 { tones.isSuperset(of: [4, 10]) || tones.contains(6) ? [1, 2] : [2] } else if letters == 3 { tones.contains(4) ? [5, 6] : [5] }
                else if letters == 5 { tones.contains(4) && !tones.contains(10) ? [9] : tones.contains(6) ? [8] : [8, 9] } else if letters == 6 { [10, 11] } else { [] }
            let all = Set(pair + [step]).subtracting(tones.subtracting([step])), there = all.intersection(heard), first = there.isEmpty || there.contains(step) ? step : there.min()!
            return Slot(letters: letters, semitones: first, others: (there.isEmpty ? all : there).filter { $0 != first }.sorted())
        }
    }

    /// Whether the scale has every note that the tune holds over the chord for a beat.
    static func suits(_ row: ExampleBook.Row, in key: MusicKey) -> Bool {
        guard let song = SongPassage(row.id), let letter = row.more[0] as? Int, let semitones = row.more[1] as? Int, let type = (row.more[2] as? String).flatMap(ChordType.init) else { return false }
        let tune = song.classes(row.from..<row.to), from = (semitones - (row.isMinor ? 9 : 0) + 12) % 12
        let slots = scale(Numeral(letter: letter, semitones: semitones, type: type), in: MusicKey(rawValue: key.sharps + (row.isMinor ? 22 : 7)), over: tune), all = Set(slots.flatMap { [$0.semitones] + $0.others })
        return tune.allSatisfy { $0.value < 480 || all.contains(($0.key - from + 12) % 12) }
    }
}
