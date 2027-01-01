import Foundation

/// A passage of a whole piece that Theory asks about: bars of a ready score, in one part, or in two that are compared, one under the other (tools/make-piece-passages.py).
struct PiecePassage {
    let title: String, sheet: Sheet
    /// The bars that begin a line in any case: those of the second part.
    let stops: Set<Int>

    /// "Repertoire/mozart-k280-m1#0-4+88-96"
    init?(_ id: String) {
        let halves = id.split(separator: "#").map(String.init)
        guard halves.count == 2, let title = ReadyScores.title(id), let whole = ReadyScores.sheet(id) else { return nil }
        let parts: [Range<Int>] = halves[1].split(separator: "+").compactMap { part in
            let ends = part.split(separator: "-").compactMap { Int($0) }
            return ends.count == 2 && ends[0] < ends[1] && ends[1] <= whole.bars.count ? ends[0]..<ends[1] : nil
        }
        guard let first = parts.first else { return nil }
        var sheet = whole.excerpt(first), stops: Set<Int> = []
        for (number, part) in parts.enumerated().dropFirst() {
            stops.insert(sheet.bars.count)
            sheet.bars += whole.excerpt(part).numbered(from: 1000 * number).bars
        }
        for bar in sheet.bars.indices {
            // What leads to another place of the piece has no goal here, and a heading names what is asked for.
            (sheet.bars[bar].opens, sheet.bars[bar].closes, sheet.bars[bar].ending) = (nil, nil, nil)
            sheet.bars[bar].signs?.removeAll { ["jump", "segno", "coda", "movement", "rehearsal"].contains($0.name) || parts.count > 1 && ["words", "tempo", "metronome"].contains($0.name) }
        }
        (self.title, self.sheet, self.stops) = (title, sheet, stops)
    }
}

private extension Sheet {
    /// With other numbers for its slurs, beside those of other bars.
    func numbered(from first: Int) -> Sheet {
        var out = self
        for bar in out.bars.indices {
            for voice in out.bars[bar].voices.indices {
                for event in out.bars[bar].voices[voice].events.indices {
                    out.bars[bar].voices[voice].events[event].slurs = out.bars[bar].voices[voice].events[event].slurs?.map { SlurEnd(id: $0.id + first, begins: $0.begins) }
                }
            }
        }
        return out
    }
}

extension ExampleBook.Row {
    /// A chain of chords goes on with a root that the signature has: who goes on "in the key of the signature" finds no other one.
    var goesOnInKey: Bool {
        guard more.count > 1, let last = (more[1] as? [[Any]])?.last, last.count > 1, let letter = last[0] as? Int, let semitones = last[1] as? Int else { return true }
        return [0, 2, 4, 5, 7, 9, 11][letter] == semitones
    }
}

extension Question {
    /// A question with one right answer of a few, or the notes with which a chain or a pattern goes on, on a tune or on a piece.
    mutating func ask(_ row: ExampleBook.Row) -> Bool {
        guard let example else { return false }
        let marked = example.marked ?? 0..<0
        func small(_ text: String) -> String { text.prefix(1).lowercased() + text.dropFirst() }
        let more = row.more, major = MusicKey(rawValue: example.key.sharps + 7)
        /// A chord as letters and half steps from the tonic, and its kind.
        func numeral(_ own: [Any]) -> Numeral? {
            guard own.count > 2, let letter = own[0] as? Int, let semitones = own[1] as? Int, let type = (own[2] as? String).flatMap(ChordType.init) else { return nil }
            return Numeral(letter: letter, semitones: semitones, type: type)
        }
        func root(_ own: Numeral) -> Written {
            let root = own.root(in: major)
            var low = Written(step: root.letter, alter: root.alter)
            while low.key < 48 { low.step += 7 }
            return low
        }
        let chords = kind == .chain || kind == .carry && more.count > 1 ? (more[1] as? [[Any]] ?? []).compactMap(numeral) : []
        if kind == .carry {
            guard let own = Quiz.sorts["chain"]!.all.first(where: { $0.id == Quiz.rest(item) }) ?? Quiz.sorts["pattern"]!.all.first(where: { $0.id == Quiz.rest(item) }) else { return false }
            let way = small(own.name)
            if let last = chords.last {
                guard let rows = more[1] as? [[Any]], chords.count == rows.count, chords.count > 3, let stop = rows.last?.last as? Int, stop > marked.lowerBound else { return false }
                self.example = example.moved(to: marked.lowerBound..<stop)
                (self.example!.stop, self.example!.end) = (stop, marked.upperBound)
                (self.example!.tones, answer) = (last.type.intervals.map { (root(last).key + $0.semitones) % 12 }, [[root(last)]])
                asks = "The roots of the coloured chords move \(way), in the key of the signature. Play the root of the next chord"
                says = chords.map { $0.symbol(in: major) }.joined(separator: " – ")
                return true
            }
            guard let places = more[1] as? [Int], places.count > 2, let sheet = try? example.sheet ?? example.song?.sheet(in: example.key) else { return false }
            let line = places.compactMap { sheet.struck(at: $0, staff: 0).last?.pitch }.map { Written(step: $0.step, alter: $0.alter) }
            guard line.count == places.count else { return false }
            (self.example!.stop, self.example!.end, self.example!.tones) = (places[0], marked.upperBound + marked.count, [line[0].key % 12])
            (answer, isLine) = (line.map { [$0] }, true)
            asks = "The coloured bars come again \(way). Go on: play the next \(["three", "four"][line.count - 3]) notes at the top"
            says = line.map(Chord.name).joined(separator: " ")
            return true
        }
        guard let (sort, id) = Quiz.sort(item), let own = sort.all.first(where: { $0.id == id }) else { return false }
        let near = Set(sort.all.map(\.id).filter { $0 != id }.shuffled().prefix(4)), some = sort.all.filter { $0.id == id || near.contains($0.id) }
        (choices, answer) = (some.map(\.name), [[Written(key: Self.keys[some.firstIndex { $0.id == id }!])]])
        (asks, says) = (sort.asks, own.name)
        switch kind {
        case .chain: says = chords.map { $0.symbol(in: major) }.joined(separator: " – ") + ": " + small(own.name)
        case .swap:
            guard more.count > 2, let chord = numeral(more[1] as? [Any] ?? []), let next = numeral(more[2] as? [Any] ?? []) else { return false }
            says = "\(chord.symbol(in: major)) before \(next.symbol(in: major)): \(small(own.name))"
        case .modal:
            guard more.count > 2, let letter = more[1] as? Int, let semitones = more[2] as? Int else { return false }
            let home = Chord.name(root(Numeral(letter: letter, semitones: semitones, type: .major)))
            (asks, says) = ("Which scale does the passage keep to? Its tonic is \(home)", "\(home) \(small(own.name))")
        case .subject:
            guard let sheet = example.sheet, more.count > 2, let staff = more[1] as? Int, let rank = more[2] as? Int, case let notes = sheet.struck(at: marked.lowerBound, staff: staff), notes.indices.contains(rank) else { return false }
            self.example!.only = (staff, [notes[rank].pitch.key])
        case .long:
            guard more.count > 2, let bar = more[1] as? Int, let count = more[2] as? Int else { return false }
            says += ", from bar \(bar + 1) of \(count)"
        default: break
        }
        return true
    }
}
