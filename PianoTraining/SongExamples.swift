import Foundation

/// Some bars of a tune with chord symbols that Theory asks about, or all of it (tools/make-song-passages.py).
struct SongPassage {
    let tune: Tune, bars: Range<Int>
    /// Where the form is asked for, the tune stands alone on one staff, four bars to a line from this bar on; what is before it is an upbeat.
    var first: Int?
    /// The tune as it is written, with repeats, endings and jumps: its bars, by their numbers in the tune as it is played, and the signs.
    struct Page {
        let bars: [Int], signs: [(bar: Int, name: String, text: String)]

        init?(_ more: [Any]) {
            guard more.count > 4, let bars = more[3] as? [Int], let signs = more[4] as? [[Any]] else { return nil }
            self.bars = bars
            self.signs = signs.compactMap { own -> (bar: Int, name: String, text: String)? in
                guard own.count > 2, let bar = own[0] as? Int, let name = own[1] as? String else { return nil }
                return (bar, name, own[2] as? String ?? "")
            }
        }

        func mark(_ sheet: inout Sheet) {
            for (bar, name, text) in signs where sheet.bars.indices.contains(bar) {
                switch name {
                case "opens": sheet.bars[bar].opens = true
                case "closes": sheet.bars[bar].closes = 2
                case "ending": sheet.bars[bar].ending = text
                case "jump": sheet.bars[bar].signs = (sheet.bars[bar].signs ?? []) + [Sheet.Sign(name: name, staff: 0, tick: max(0, sheet.ticks(of: bar) - 480), text: text, isAbove: true)]
                default: sheet.bars[bar].signs = (sheet.bars[bar].signs ?? []) + [Sheet.Sign(name: name, staff: 0, tick: 0, isAbove: true)]
                }
            }
        }
    }
    var page: Page?

    /// "ewld-12@8-12"
    init?(_ id: String) {
        let parts = id.split(separator: "@"), ends = parts.last?.split(separator: "-").compactMap { Int($0) } ?? []
        guard parts.count == 2, ends.count == 2, ends[0] < ends[1], let tune = LeadBook.shared.named[String(parts[0])] else { return nil }
        self.init(tune, ends[0]..<ends[1])
    }
    init?(_ tune: Tune, _ bars: Range<Int>) {
        guard let song = tune.song, bars.upperBound <= song.count else { return nil }
        (self.tune, self.bars) = (tune, bars)
    }

    static func isTune(_ id: String) -> Bool { id.contains("@") }
    var whole: Int { tune.song!.whole }
    var count: Int { page?.bars.count ?? bars.count }
    private var own: Tune.Extract {
        let song = tune.song!
        return page.map { Tune.Extract(time: song.time, sharps: song.sharps, bars: $0.bars.map { song.bars[song.order[$0]] }, level: tune.level, number: nil, swing: nil) } ?? song.extract(bars, level: tune.level)
    }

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
    var lines: Int { first.map { (count - $0 + 3) / 4 } ?? 0 }

    /// The keys of the tune, as they are written, 0 to 11 from the tonic of its key, with how long each lasts within these ticks.
    func classes(_ part: Range<Int>) -> [Int: Int] {
        let from = bars.lowerBound * whole, tonic = Together.tonic(MusicKey(rawValue: tune.song!.sharps + (tune.minor ? 22 : 7)))
        var out: [Int: Int] = [:]
        for note in tune.song!.line where note.start < from + part.upperBound && note.end > from + part.lowerBound {
            out[(note.key - tonic + 120) % 12, default: 0] += min(note.end, from + part.upperBound) - max(note.start, from + part.lowerBound)
        }
        return out
    }

    /// The note with which a bar begins, in another key.
    func note(first bar: Int, in key: MusicKey) -> Written? {
        let song = tune.song!, from = Question.tonic(MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), from: 60), to = Question.tonic(key, from: 60)
        return song.bars[song.order[bar]].n.first { $0[0] >= 0 }.map { Written(step: $0[0], alter: $0[1]) }.map { Question.above(to, $0.step - from.step, $0.key - from.key) }
    }

    /// The drawing: tune and symbols, and under a passage the chords. `stop`: from there on without symbols.
    func piece(in key: MusicKey, until stop: Int? = nil) throws -> Piece {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let sheet = try sheet(in: key, until: stop)
        return try first.map { try sheet.engraved(engraver, most: 5, flows: true, stops: Set(stride(from: $0 + 4, to: count, by: 4)), single: true).piece } ?? sheet.engraved(engraver, flows: true).piece
    }

    func sheet(in key: MusicKey, until stop: Int? = nil) throws -> Sheet {
        let ways: [LeadWay] = first == nil ? [.left, .roots] : [.whole]
        guard let made = ways.lazy.compactMap({ LeadExercise(tune, own, $0, sharps: key.sharps, tempo: 90, swings: false) }).first else { throw Music.Unfit("no lead sheet") }
        var sheet = made.sheet
        for (tick, name, _) in made.symbols where tick < stop ?? .max {
            sheet.bars[tick / whole].signs = (sheet.bars[tick / whole].signs ?? []) + [Sheet.Sign(name: "harmony", staff: 0, tick: tick % whole, text: name)]
        }
        guard first != nil else { return sheet }
        for bar in sheet.bars.indices { sheet.bars[bar].voices = Array(sheet.bars[bar].voices.prefix(1)) }
        let silent = silent
        if silent > 0 {
            sheet.bars[0].voices[0].events.removeAll { [events = sheet.bars[0].voices[0].events] own in events.prefix { $0.pitches.isEmpty }.contains { $0 == own } && own.pitches.isEmpty }
            (sheet.bars[0].ticks, sheet.bars[0].signs) = (whole - silent, sheet.bars[0].signs?.filter { $0.tick >= silent }.map { var own = $0; own.tick -= silent; return own })
        }
        page?.mark(&sheet)
        return sheet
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
            lead(to: notes)
            (asks, says) = ("ii and V are coloured. Play the chord that they lead to", "ii–V of \(parts.last!) in \(key.full), then \(goal.symbol(in: major))")
        case .suits:
            guard let own = numeral(), let marked = example?.marked else { return false }
            let slots = Self.scale(own, in: home, over: song.classes(marked)), root = chord(own, from: 57)[0]
            answer = (slots.map { Self.above(root, $0.letters, $0.semitones) } + [Self.above(root, 7, 12)]).map { [$0] }
            for (place, slot) in slots.enumerated() where !slot.others.isEmpty { others[place] = slot.others.map { Other(notes: [Self.above(root, slot.letters, $0)], lacks: [], name: "", says: "") } }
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
        case .onward, .between:
            guard let end = more[1] as? Int, let rows = more[2] as? [[Any]], let marked = example?.marked else { return false }
            let chords = rows.compactMap { own -> (numeral: Numeral, name: String)? in
                guard own.count > 3, let letter = own[0] as? Int, let semitones = own[1] as? Int, let type = (own[2] as? String).flatMap(ChordType.init), let name = own[3] as? String else { return nil }
                return (Numeral(letter: letter, semitones: semitones, type: type), name)
            }
            guard chords.count == rows.count, chords.count > 1 else { return false }
            (answer, names) = (chords.map { chord($0.numeral, from: 52) }, chords.map(\.name))
            // The fifth of a chord with a seventh may be missing.
            may = zip(chords, answer).map { own, notes in Set(Self.added(to: own.numeral.type, own.name).map { (notes[0].key + $0) % 12 }) }
            lacks = answer.map { $0.count == 4 && $0[2].key - $0[0].key == 7 ? [$0[2].key % 12] : [] }
            says = chords.map { $0.numeral.symbol(in: major) }.joined(separator: " – ")
            if kind == .onward {
                (example!.stop, example!.end, example!.tones) = (marked.upperBound, end, answer[0].map { $0.key % 12 })
                asks = "The tune stops after the coloured chord. Go on with \(names.joined(separator: " – ")) in \(key.full)"
            } else {
                let half = marked.lowerBound + marked.count / 2
                example!.under = zip([marked.lowerBound..<half, half..<marked.upperBound, marked.upperBound..<end], answer).map { ($0, [$1[0].key - 12] + $1.map(\.key)) }
                example!.heard = [marked.lowerBound..<end]
                asks = "Play the coloured chord, the dominant of the chord after it, and that chord"
            }
        case .repeats:
            guard let marked = example?.marked, let time = more[1] as? Int, let next = more[2] as? Int, let page = song.page, page.bars.indices.contains(next), let note = song.note(first: page.bars[next], in: example!.key) else { return false }
            answer = [[note]]
            asks = "The coloured bar is played for the \(["first", "second", "third"][min(time, 3) - 1]) time. Play the note with which the next bar begins"
            says = ["back": "Back to where the repeat begins", "ending": "Over the first ending to the second one", "capo": "Back to the beginning", "segno": "Back to the sign", "coda": "From here to the coda"][rest]! + ": \(Chord.name(note))"
            example!.heard = [marked, next * song.whole..<min(page.bars.count, next + 2) * song.whole]
        default: return false
        }
        return true
    }

    /// A chord that something leads to is right with its seventh and without: one of both where the tune has none, and its own where it has one.
    mutating func lead(to goal: [Written]) {
        let root = goal[0].key
        (answer, may) = ([goal], [goal.count > 3 ? [] : goal[1].key - root == 3 ? [(root + 10) % 12] : [(root + 10) % 12, (root + 11) % 12]])
        if goal.count > 3 { others[0] = [Other(notes: Array(goal.prefix(3)), lacks: [], name: "", says: "")] }
    }

    /// What may be there besides the notes of a chord, in half steps over its root: a ninth, in a major chord a sixth, over V ♭9 too, and the seventh where it has none.
    static func added(to type: ChordType, _ name: String) -> Set<Int> {
        let isMinor = type.intervals[1].semitones == 3, isDominant = name.hasPrefix("V")
        return Set([2] + (isMinor ? [] : [9]) + (isDominant ? [1] : []) + (type.intervals.count > 3 ? [] : [isMinor || isDominant ? 10 : 11]))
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
    static func suits(_ row: ExampleBook.Row, _ song: SongPassage, in key: MusicKey) -> Bool {
        guard let letter = row.more[0] as? Int, let semitones = row.more[1] as? Int, let type = (row.more[2] as? String).flatMap(ChordType.init) else { return false }
        let tune = song.classes(row.from..<row.to), from = (semitones - (row.isMinor ? 9 : 0) + 12) % 12
        let slots = scale(Numeral(letter: letter, semitones: semitones, type: type), in: MusicKey(rawValue: key.sharps + (row.isMinor ? 22 : 7)), over: tune), all = Set(slots.flatMap { [$0.semitones] + $0.others })
        return tune.allSatisfy { $0.value < 480 || all.contains(($0.key - from + 12) % 12) }
    }
}
