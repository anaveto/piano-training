import Foundation

/// A passage of a whole piece that Theory asks about: bars of a ready score, in one part, or in two that are compared, one under the other (tools/make-piece-passages.py).
struct PiecePassage {
    let title: String, sheet: Sheet
    /// The bars that begin a line in any case: those of the second part.
    let stops: Set<Int>

    /// "Repertoire/mozart-k280-m1#0-4+88-96"
    init?(_ id: String) {
        let halves = id.split(separator: "#").map(String.init)
        guard halves.count == 2, let title = Scores.title(id), let whole = Scores.sheet(id) else { return nil }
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

extension Quiz {
    /// Questions with the same few answers for all their items: what is asked, and each answer by its name in the item, the most frequent first.
    struct Sort { let title: String, asks: String, all: [(id: String, name: String, why: String)] }

    static let sorts: [String: Sort] = [
        "chain": Sort(title: "Chain of chords", asks: "How do the roots of the coloured chords move?", all: [
            ("fifths", "Down by fifths", "Each chord leads to the next as V leads to I. It is the most frequent chain of all."),
            ("between", "To and fro between two chords", "Two chords take turns, as a pattern over which a tune can go on."),
            ("down", "Down by step", "Each root is the next note below, as in i – ♭VII – ♭VI – V."),
            ("up", "Up by step", "Each root is the next note above, as in IV – V – vi."),
            ("thirds", "Down by thirds", "Each root is a third below, as in I – vi – IV – ii: two notes stay each time.")]),
        "pattern": Sort(title: "Pattern", asks: "The coloured bars come again right after. Where?", all: [
            ("down1", "A step lower", "The same steps and leaps, each note one letter lower: a sequence."), ("up1", "A step higher", "The same steps and leaps, each note one letter higher: a sequence."),
            ("down2", "A third lower", "The same steps and leaps, two letters lower."), ("up2", "A third higher", "The same steps and leaps, two letters higher."),
            ("up3", "A fourth higher", "The same steps and leaps, three letters higher, often over the chord a fourth above."), ("down3", "A fourth lower", "The same steps and leaps, three letters lower."),
            ("up4", "A fifth higher", "The same steps and leaps, four letters higher."), ("down4", "A fifth lower", "The same steps and leaps, four letters lower.")]),
        "swap": Sort(title: "Chord with a task", asks: "What does the coloured chord do here?", all: [
            ("dominant", "Dominant of the chord after it", "A seventh chord a fifth above the next root, with a note from outside the key as its leading note."),
            ("borrowed", "Borrowed from the minor key", "The key is major, and the chord has the ♭6 of the minor key on the same tonic."),
            ("tritone", "In place of the dominant, a tritone away", "It has the same third and seventh as the dominant, turned round, and its root falls a half step."),
            ("joins", "Diminished, to join its two neighbours", "Its root lies between those of the chords around it, a half step from each."),
            ("backdoor", "Dominant on ♭7, by the back door", "♭VII7 goes up a step to I, mostly with iv before it.")]),
        "modal": Sort(title: "Scale of a passage", asks: "Which scale does the passage keep to?", all: [
            ("major", "Major", "A major third above the tonic, and a leading note below it."), ("minor", "Natural minor", "A minor third, and all notes as the signature has them: no leading note."),
            ("harmonic", "Harmonic minor", "Minor with a raised 7, which leads to the tonic."), ("mixolydian", "Mixolydian", "Major with ♭7."), ("dorian", "Dorian", "Minor with a major sixth and ♭7."),
            ("lydian", "Lydian", "Major with ♯4."), ("phrygian", "Phrygian", "Minor with ♭2.")]),
        "modern": Sort(title: "New harmony", asks: "What are the coloured notes made of?", all: [
            ("cluster", "Notes side by side, a cluster", "Three or more neighbours at once: a colour more than a chord."), ("parallel", "One chord moved in parallel", "The hand keeps its shape and moves: the chord is a thicker line, and does not lead anywhere."),
            ("pentatonic", "The pentatonic scale", "Five notes without half steps, as the black keys."), ("fourths", "Fourths on top of each other", "Stacked fourths, where older music stacks thirds: the chord has no clear root."),
            ("wholetone", "The whole-tone scale", "Only whole steps: no leading note, no fifth, and so no home.")]),
        "subject": Sort(title: "Second voice", asks: "With the coloured note a second voice brings the tune of the first one. Where does it begin?", all: [
            ("octave-down", "An octave lower", "The same notes in the other hand: so most inventions begin."), ("fifth-up", "A fifth higher", "The answer of a fugue: the subject in the key of V."), ("fourth-down", "A fourth lower", "The answer of a fugue: the subject in the key of V, below the first voice."),
            ("octave-up", "An octave higher", "The same notes, in a higher voice."), ("fifth-down", "A fifth lower", "The tune in the key of IV, or a tune that began on V."), ("fourth-up", "A fourth higher", "The tune in the key of IV, or a tune that began on V."),
            ("same", "On the same notes", "A canon at the unison: both voices sing the same.")]),
        "long:sonata": Sort(title: "Sonata", asks: "The first line is how the movement begins. What begins below it, from later on?", all: [
            ("recapitulation", "The first theme again, in its own key", "The recapitulation: from here on the first part comes once more, now without leaving the key."),
            ("development", "The development", "After the double bar: the themes in parts and in other keys, on the way back to the first one."),
            ("second", "The second theme", "A new theme, in the key of V, or in minor in that of ♭III. After the recapitulation it stands in the home key."),
            ("coda", "The coda", "What still comes when all of the first part has come again.")]),
        "long:dance": Sort(title: "Dance", asks: "The first line is how the dance begins. What begins below it, from later on?", all: [
            ("second", "Its second part", "After the first double bar: the tune goes on, mostly on V."), ("return", "Its first tune again", "The first tune comes back within the second part, in the home key."),
            ("trio", "The trio", "A second dance, often quieter. After it the first one is played again.")]),
        "long:rondo": Sort(title: "Rondo", asks: "The first line is the refrain. What begins below it, from later on?", all: [
            ("refrain", "The refrain", "It comes back again and again, in the same key."), ("signs", "An episode with another signature", "Something new between two refrains: it often goes to minor, or from minor to major.")]),
        "long:varied": Sort(title: "Variation", asks: "The first line is the theme, and below it a variation begins. What has changed most?", all: [
            ("right", "Faster notes in the right hand", "The tune is hidden in the fast notes: it often lies on the beats."), ("left", "Faster notes in the left hand", "The tune stays, and what is below it moves."),
            ("minor", "It is in minor", "The variation in minor, mostly slow, comes after the middle."), ("metre", "Another metre", "The same harmonies with other beats: often the last variation is a dance in 6/8 or 3/4.")]),
    ]

    /// The answers to which an item belongs, and its own among them: "long:sonata:coda" is "coda" of "long:sonata".
    static func sort(_ item: String) -> (sort: Sort, id: String)? {
        guard let end = item.lastIndex(of: ":"), let sort = sorts[String(item[..<end])], case let id = String(item[item.index(after: end)...]), sort.all.contains(where: { $0.id == id }) else { return nil }
        return (sort, id)
    }
}

extension Question {
    /// A question with one right answer of a few, or the notes with which a chain or a pattern goes on, on a tune or on a piece.
    mutating func ask(_ row: ExampleBook.Row) -> Bool {
        guard let example, let marked = example.marked ?? Optional(0..<0) else { return false }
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
