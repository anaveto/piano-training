import Foundation

/// Four bars of a tune without its chords: at each place where they change, a chord that fits the tune's notes has to be found.
struct Harmonising {
    /// A chord that fits, by its pitch classes; a seventh chord also without its fifth, or with a ninth.
    struct Fit { let numeral: Numeral, classes: Set<Int> }
    struct Found: Equatable { let name: String, notes: [Written], numeral: Numeral }
    /// Four bars of a tune: which tune of the book, which of its extracts, and the first bar.
    typealias Place = (tune: Int, extract: Int, bar: Int)

    let title: String, key: MusicKey, place: Place
    let places: [(from: Int, to: Int)]
    let fits: [[Fit]]
    /// The chords that the tune has itself.
    let own: [Numeral]
    let line: [(key: Int, start: Int, end: Int)]
    private let tune: Sheet, whole: Int

    static let levels = 5

    /// Which four bars, by how many chords they have, how many of them lie outside the key, and how hard they are to read.
    private static let read: [[Place]] = {
        var all: [(level: Double, tune: Int, extract: Int, bar: Int)] = []
        for (number, tune) in LeadBook.shared.tunes.enumerated() {
            for (index, extract) in tune.extracts.enumerated() {
                let whole = 1920 * extract.time[0] / extract.time[1], changes = LeadExercise.changes(extract, whole), sung = extract.bars.map { $0.n.filter { $0[0] >= 0 }.count }
                for bar in stride(from: 0, through: extract.bars.count - 4, by: 4) {
                    let part = merged(changes, bar * whole..<(bar + 4) * whole)
                    guard (2...8).contains(part.count), Set(part.map { "\($0.chord.semitones) \($0.chord.type.rawValue)" }).count > 1, sung[bar..<bar + 4].reduce(0, +) >= 4 else { continue }
                    let usual = Set(names(tune.minor).prefix(tune.minor ? 17 : 14).map { "\(Quiz.chord($0).semitones) \(Quiz.chord($0).type.intervals[1].semitones)" })
                    let far = part.filter { !usual.contains("\($0.chord.semitones) \($0.chord.type.intervals[1].semitones)") }.count
                    all.append((Double(part.count) + 2 * Double(far) + 0.3 * extract.level, number, index, bar))
                }
            }
        }
        guard all.count >= 20 * levels else { return [] }
        let sorted = all.sorted { ($0.level, $0.tune, $0.extract, $0.bar) < ($1.level, $1.tune, $1.extract, $1.bar) }.map { ($0.tune, $0.extract, $0.bar) }
        return (0..<levels).map { Array(sorted[sorted.count * $0 / levels..<sorted.count * ($0 + 1) / levels]) }
    }()

    static func count(_ level: Int) -> Int { read.isEmpty ? 0 : read[level - 1].count }

    /// A chord that stays over a bar line is one place.
    private static func merged(_ changes: [(from: Int, to: Int, chord: Tune.Change)], _ part: Range<Int>) -> [(from: Int, to: Int, chord: Tune.Change)] {
        var out: [(from: Int, to: Int, chord: Tune.Change)] = []
        for change in changes where part.contains(change.from) {
            if let last = out.last, last.chord.semitones == change.chord.semitones, last.chord.type == change.chord.type { out[out.count - 1].to = change.to } else { out.append(change) }
        }
        return out
    }

    /// The chords of a key: its own first, then the dominants of others, and those of the parallel key.
    private static func names(_ minor: Bool) -> [String] {
        (minor ? "i ii° ♭III iv v V ♭VI ♭VII vii° i7 iiø7 ♭IIImaj7 iv7 V7 ♭VImaj7 ♭VII7 vii°7 V7/iv V7/V V7/♭VI ♭II I IV"
            : "I ii iii IV V vi vii° Imaj7 ii7 iii7 IVmaj7 V7 vi7 viiø7 V/ii V/iii V/V V/vi V7/ii V7/iii V7/IV V7/V V7/vi vii°7/ii vii°7/V vii°7/vi iv iv7 ♭VI ♭VImaj7 ♭III ♭VII ♭VII7 ♭II i").split(separator: " ").map(String.init)
    }

    /// `number`: which one of the level; otherwise any.
    init?(_ level: Int, in key: MusicKey, number: Int? = nil) {
        guard (1...Self.levels).contains(level), !Self.read.isEmpty else { return nil }
        let some = Self.read[level - 1].filter { LeadBook.shared.tunes[$0.tune].minor == key.isMinor }
        guard let place = number.map({ some[$0 % max(1, some.count)] }) ?? some.randomElement() else { return nil }
        self.init(place, in: key)
    }

    init?(_ place: Place, in key: MusicKey) {
        let source = LeadBook.shared.tunes[place.tune], extract = source.extracts[place.extract], whole = 1920 * extract.time[0] / extract.time[1], part = place.bar * whole..<(place.bar + 4) * whole
        guard let exercise = LeadExercise(source, place.extract, .roots, sharps: key.sharps, tempo: 90) else { return nil }
        let line = LeadExercise.line(exercise.sheet, whole).filter { $0.start < part.upperBound && $0.end > part.lowerBound }
            .map { (key: $0.key, start: max($0.start, part.lowerBound) - part.lowerBound, end: min($0.end, part.upperBound) - part.lowerBound) }
        let changes = Self.merged(LeadExercise.changes(extract, whole), part), home = Numeral(letter: 0, semitones: 0, type: .major).root(in: key)
        var sheet = Sheet()
        (sheet.tempo, sheet.isMinor, sheet.bars) = (90, key.isMinor, Array(exercise.sheet.bars[place.bar..<place.bar + 4]))
        for bar in sheet.bars.indices { sheet.bars[bar].voices = Array(sheet.bars[bar].voices.prefix(1)) }
        (sheet.bars[0].time, sheet.bars[0].sharps) = (Sheet.Time(beats: extract.time[0], unit: extract.time[1]), key.sharps)
        // A tie over the end leads nowhere.
        if let last = sheet.bars[3].voices[0].events.indices.last { for index in sheet.bars[3].voices[0].events[last].pitches.indices { sheet.bars[3].voices[0].events[last].pitches[index].isTied = false } }
        (title, self.key, self.place, tune, self.whole, self.line) = ("“\(source.title)”", key, place, sheet, whole, line)
        places = changes.map { ($0.from - part.lowerBound, $0.to - part.lowerBound) }
        own = changes.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type) }
        let tonic = Written(step: home.letter + 28, alter: home.alter).key, usual = Self.names(key.isMinor).map(Quiz.chord), beat = 1920 / extract.time[1]
        func variants(_ numeral: Numeral, isOwn: Bool, _ notes: [(pitch: Int, weight: Double)]) -> [Fit] {
            let root = tonic + numeral.semitones, tones = numeral.type.intervals.map { (root + $0.semitones) % 12 }, classes = Set(tones)
            guard isOwn || notes.isEmpty || classes.contains(notes.max { $0.weight < $1.weight }!.pitch % 12) && notes.filter({ classes.contains($0.pitch % 12) }).map(\.weight).reduce(0, +) >= 0.6 * notes.map(\.weight).reduce(0, +) else { return [] }
            var all = [Fit(numeral: numeral, classes: classes)]
            if tones.count == 4 { all += [Fit(numeral: numeral, classes: classes.subtracting([tones[2]])), Fit(numeral: numeral, classes: classes.union([(root + 2) % 12])),
                                         Fit(numeral: numeral, classes: classes.subtracting([tones[2]]).union([(root + 2) % 12]))] }
            // The chords of rest take a sixth.
            if [0, 5].contains(numeral.semitones), ["", "maj7", "m"].contains(numeral.type.rawValue) { all.append(Fit(numeral: numeral, classes: Set(tones.prefix(3) + [(root + 9) % 12]))) }
            // Of a longer chord the triad and the seventh are enough.
            if isOwn, tones.count > 3 { all += [Fit(numeral: numeral, classes: Set(tones.prefix(3))), Fit(numeral: numeral, classes: Set(tones.prefix(4)))] }
            return all
        }
        fits = zip(places, own).map { place, chord in
            // What sounds longer counts more, and what begins on a beat twice.
            let notes = line.filter { $0.start < place.to && $0.end > place.from }.map { note in
                (pitch: note.key, weight: Double(min(note.end, place.to) - max(note.start, place.from)) * (note.start <= place.from || note.start % beat == 0 ? 2 : 1))
            }
            return variants(chord, isOwn: true, notes) + usual.flatMap { variants($0, isOwn: false, notes) }
        }
    }

    /// The keys that were played, written as notes of the chord, low enough for the left hand.
    func found(_ fit: Fit, _ keys: Set<Int>) -> Found {
        let root = fit.numeral.root(in: key), low = Written(step: root.letter, alter: root.alter)
        let tones = (fit.numeral.type.intervals.map { ($0.letters, $0.semitones) } + [(1, 2), (5, 9)]).map { Question.above(low, $0.0, $0.1) }
        let notes = keys.sorted().compactMap { key -> Written? in
            guard fit.classes.contains(key % 12), var note = tones.first(where: { $0.key % 12 == key % 12 }) else { return nil }
            while note.key < key { note.step += 7 }
            while note.key > key { note.step -= 7 }
            return note
        }
        return Found(name: fit.numeral.symbol(in: key), notes: Self.lowered(notes), numeral: fit.numeral)
    }

    private static func lowered(_ notes: [Written]) -> [Written] {
        let down = max(0, ((notes.map(\.key).min() ?? 0) - 48) / 12)
        return notes.map { Written(step: $0.step - 7 * down, alter: $0.alter) }
    }

    /// Any keys in the place of a chord, written alike whether they fit or not.
    func written(_ keys: Set<Int>) -> [Written] { Self.lowered(keys.sorted().map { key.written($0).note }) }

    func bar(of place: Int) -> Int { places[place].from / whole }

    /// The tune with the chords that were found; rests where the others belong.
    func sheet(_ found: [[Written]]) -> Sheet {
        var sheet = tune
        for bar in sheet.bars.indices { sheet.bars[bar].voices.append(Sheet.Voice(staff: 1)) }
        for (index, place) in places.enumerated() {
            let notes = index < found.count ? found[index].map { Sheet.Pitch(step: $0.step, alter: $0.alter) } : []
            var at = place.from
            while at < place.to {
                let length = Sheet.Length.filling(min(place.to, (at / whole + 1) * whole) - at), next = at + Int(length.plain)
                sheet.bars[at / whole].voices[1].events.append(Sheet.Event(pitches: notes.map { var pitch = $0; pitch.isTied = next < place.to; return pitch }, length: length))
                at = next
            }
        }
        return sheet
    }

    /// What sounds: the tune, and under it the chords that are there.
    func sounds(_ found: [[Written]], tempo: Int) -> [Sheet.Sounding] {
        let tick = 60 / Double(tempo) / 480
        return line.map { Sheet.Sounding(key: $0.key, on: Double($0.start) * tick, off: Double($0.end) * tick) }
            + zip(places, found).flatMap { place, notes in notes.map { Sheet.Sounding(key: $0.key, on: Double(place.from) * tick, off: Double(place.to) * tick) } }
    }
}

/// Four bars of a tune with the chords that the player found for them: Transposing at sight asks for them in another key.
struct Harmonised: Codable, Equatable {
    /// Letter and half steps above the tonic, the type, and the notes that were played, as step and sign.
    struct Chord: Codable, Equatable { let letter: Int, semitones: Int, type: String, notes: [[Int]] }

    /// The tune, its extract as `LeadBook.id` numbers it, the first bar, and the key in which the chords were found.
    let tune: String, extract: Int, bar: Int, key: Int
    let chords: [Chord]
    var id: String { "\(tune)/\(extract)@\(bar)" }

    private static let name = "harmonised"
    nonisolated(unsafe) private static var read: (data: Data, all: [Harmonised], there: [(own: Harmonised, place: Harmonising.Place)])?

    private static var kept: (all: [Harmonised], there: [(own: Harmonised, place: Harmonising.Place)]) {
        guard let data = UserDefaults.standard.data(forKey: name) else { return ([], []) }
        if let read, read.data == data { return (read.all, read.there) }
        let all = Kept.defaults([Harmonised].self, name, "the tunes that you harmonised") ?? [], book = LeadBook.shared, tunes = Dictionary(book.tunes.enumerated().map { ($1.id, $0) }) { first, _ in first }
        let there = all.compactMap { own -> (own: Harmonised, place: Harmonising.Place)? in
            guard let tune = tunes[own.tune], let extract = book.tunes[tune].extracts.indices.first(where: { book.tunes[tune].extracts[$0].number ?? $0 + 1 == own.extract }), own.bar + 4 <= book.tunes[tune].extracts[extract].bars.count else { return nil }
            return (own, (tune, extract, own.bar))
        }
        read = (data, all, there)
        return (all, there)
    }
    /// Those whose tune the app still has.
    static var there: [(own: Harmonised, place: Harmonising.Place)] { kept.there }

    /// The last chords that were found for a tune take the place of those before.
    static func keep(_ tune: Harmonising, _ found: [Harmonising.Found]) {
        guard found.count == tune.places.count else { return }
        let source = LeadBook.shared.tunes[tune.place.tune]
        let new = Harmonised(tune: source.id, extract: source.extracts[tune.place.extract].number ?? tune.place.extract + 1, bar: tune.place.bar, key: tune.key.rawValue,
                             chords: found.map { Chord(letter: $0.numeral.letter, semitones: $0.numeral.semitones, type: $0.numeral.type.rawValue, notes: $0.notes.map { [$0.step, $0.alter] }) })
        Kept.set(kept.all.filter { $0.id != new.id } + [new], name)
    }

    /// The tune over its chords in the key with this signature, and the symbols above it. The chords lie as they were played, in the reach of one hand and below the tune.
    func page(_ place: Harmonising.Place, sharps: Int) -> (sheet: Sheet, symbols: [(tick: Int, name: String)])? {
        let own = MusicKey(rawValue: key), there = MusicKey(rawValue: sharps + (own.isMinor ? 22 : 7))
        guard let tune = Harmonising(place, in: own), tune.places.count == chords.count else { return nil }
        let notes = zip(chords, tune.places).map { chord, place in
            Self.inHand(chord.notes.map { Written(step: $0[0], alter: $0[1]) }, under: tune.line.filter { $0.start < place.to && $0.end > place.from }.map(\.key).min())
        }
        guard let sheet = try? tune.sheet(notes).transposed(to: sharps) else { return nil }
        return (sheet, zip(chords, tune.places).compactMap { chord, place in ChordType(rawValue: chord.type).map { (place.from, Numeral(letter: chord.letter, semitones: chord.semitones, type: $0).symbol(in: there)) } })
    }

    /// What is wider than an octave, or has more notes than fingers, is closed over its lowest note.
    private static func inHand(_ chord: [Written], under top: Int?) -> [Written] {
        var notes = chord.sorted { $0.key < $1.key }
        guard let low = notes.first else { return [] }
        if notes.last!.key - low.key > 12 || notes.count > 5 {
            notes = notes.reduce(into: []) { out, note in
                guard !out.contains(where: { ($0.key - note.key) % 12 == 0 }) else { return }
                out.append(Written(step: note.step - 7 * ((note.key - low.key) / 12), alter: note.alter))
            }.sorted { $0.key < $1.key }
        }
        while let top, notes.last!.key >= top, notes[0].key >= 48 { notes = notes.map { Written(step: $0.step - 7, alter: $0.alter) } }
        return notes
    }
}
