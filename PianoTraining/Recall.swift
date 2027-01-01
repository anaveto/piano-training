import Foundation

/// Playing something back in one's own way: the tune has to be recognised, its parts have to come in their order, and bass and chords have to fit.
/// Neither the rhythm nor a changed note is a mistake.
enum Recall {
    struct Stroke { let key: Int, on: Double; var off: Double? }

    /// What was heard: the tune by key and tick, where its phrases begin, and what goes under it.
    struct Want {
        var line: [(key: Int, at: Int)] = [], phrases: [Int] = []
        /// A line in the bass that is to be found note by note, too; or chords by their classes: the bass note, and those of which one has to sound.
        var low: [(key: Int, at: Int)] = [], chords: [(from: Int, to: Int, name: String, bass: Int, core: Set<Int>)] = []
        /// So long, in bars.
        var bars = 0.0, bar = 1920
    }

    struct Heard {
        /// How much of the tune was there, 0 to 1, and of the bass line; the phrases that were not, and the chords, by their numbers.
        var share = 0.0, low = 1.0, lost: [Int] = [], off: [Int] = []
        var isRight = false
    }

    /// From here on it is this tune. Measured on standards that two people wrote down each in their own way: of other tunes 1.5 of 100 get through, and with three notes of ten
    /// wrong 86 of 100 over 8 bars and all over 16 are recognised. One or two bars are too short for that: there it is nearly every note.
    static func bound(_ bars: Double) -> Double {
        let known = [(2.0, 0.8), (4, 0.76), (8, 0.72), (16, 0.66)]
        guard let next = known.firstIndex(where: { bars <= $0.0 }) else { return known.last!.1 }
        guard next > 0 else { return known[0].1 }
        let (from, to) = (known[next - 1], known[next])
        return from.1 + (to.1 - from.1) * log2(bars / from.0) / log2(to.0 / from.0)
    }

    /// Half steps between two notes, whatever the octave when they are more than half an octave apart.
    private static func distance(_ one: Int, _ other: Int) -> Int {
        let off = abs(one - other)
        return off > 6 ? min(off % 12, 12 - off % 12) : off
    }

    /// What a pair costs: by its distance; and as much as a missing note where it lies in another octave, so that no bass note stands in for one of the tune.
    private static func price(_ one: Int, _ other: Int) -> Float { min(1, Float(distance(one, other)) / 4 + (abs(one - other) > 6 ? 0.5 : 0)) }

    /// Both lines in their order, note by note: a pair costs by its distance, a note without a partner a half. The octave of the whole is free.
    static func pair(_ want: [Int], _ played: [Int]) -> (share: Double, partners: [Int?]) {
        guard !want.isEmpty, !played.isEmpty else { return (0, Array(repeating: nil, count: want.count)) }
        let octave = 12 * Int((Double(played.sorted()[played.count / 2] - want.sorted()[want.count / 2]) / 12).rounded()), want = want.map { $0 + octave }
        let width = played.count + 1
        var cost = [Float](repeating: 0, count: (want.count + 1) * width)
        for place in 0..<width { cost[place] = 0.5 * Float(place) }
        for (row, key) in want.enumerated() {
            let here = (row + 1) * width
            cost[here] = 0.5 * Float(row + 1)
            for place in 1..<width {
                let both = cost[here - width + place - 1] + price(key, played[place - 1])
                cost[here + place] = min(both, cost[here - width + place] + 0.5, cost[here + place - 1] + 0.5)
            }
        }
        var partners = [Int?](repeating: nil, count: want.count), row = want.count, place = played.count
        while row > 0, place > 0 {
            let here = cost[row * width + place]
            if here == cost[(row - 1) * width + place - 1] + price(want[row - 1], played[place - 1]) {
                // In another octave it is no note of the tune.
                (partners[row - 1], row, place) = (abs(want[row - 1] - played[place - 1]) > 6 ? nil : place - 1, row - 1, place - 1)
            } else if here == cost[(row - 1) * width + place] + 0.5 { row -= 1 } else { place -= 1 }
        }
        return (Double(1 - cost.last! / (0.5 * Float(want.count + played.count))), partners)
    }

    /// The highest or the lowest note of each stroke of the hand among those that lie on one side of `split`.
    private static func line(_ strokes: [Stroke], from split: Int, isHigh: Bool) -> [Int] {
        var out: [Int] = [], begin = -1.0
        for (index, stroke) in strokes.enumerated() where isHigh ? stroke.key >= split : stroke.key < split {
            if stroke.on - begin > 0.06 || out.isEmpty { (out, begin) = (out + [index], stroke.on) } else if isHigh == (stroke.key > strokes[out.last!].key) { out[out.count - 1] = index }
        }
        return out
    }

    static func listen(_ all: [Stroke], to want: Want) -> Heard {
        let strokes = all.sorted { $0.on < $1.on }, keys = want.line.map(\.key)
        var heard = Heard()
        // Where the left hand ends nobody says: where the tune comes out best, and as high as it may be. First here and there, then around the best place.
        var best: (share: Double, split: Int, line: [Int], partners: [Int?]) = (-1, 0, [], []), tried: Set<Int> = []
        let splits = Set(strokes.map(\.key)).sorted()
        func look(_ place: Int) {
            guard splits.indices.contains(place), tried.insert(place).inserted else { return }
            let line = line(strokes, from: splits[place], isHigh: true)
            // With so few notes left it cannot get better.
            guard 2 * line.count > keys.count || best.share < 0 else { return }
            let (share, partners) = pair(keys, line.map { strokes[$0].key })
            if share > best.share || share == best.share && splits[place] > best.split { best = (share, splits[place], line, partners) }
        }
        for place in stride(from: 0, to: splits.count, by: 4) { look(place) }
        while let own = splits.firstIndex(of: best.split), best.share > 0 {
            for off in [1, -1, 2, -2, 3, -3] { look(own + off) }
            if splits.firstIndex(of: best.split) == own { break }
        }
        guard best.share > 0 else {
            heard.lost = Array(want.phrases.indices)
            return heard
        }
        heard.share = best.share
        // How many of its notes each phrase has, and how many of them were there.
        let isFound = want.line.indices.map { index in best.partners[index].map { distance(keys[index], strokes[best.line[$0]].key) == 0 } ?? false }
        var parts = Array(repeating: (all: 0, found: 0), count: want.phrases.count)
        for (index, note) in want.line.enumerated() {
            let number = want.phrases.lastIndex { $0 <= note.at } ?? 0
            parts[number] = (parts[number].all + 1, parts[number].found + (isFound[index] ? 1 : 0))
        }
        heard.lost = parts.indices.filter { Double(parts[$0].found) < least * Double(parts[$0].all) }
        // No seven bars of it are missing, wherever they begin: what comes twice can be paired with either. And not many notes fewer than it has.
        var from = 0, found = 0, isWhole = 5 * best.line.count >= 4 * keys.count
        for (index, note) in want.line.enumerated() {
            if isFound[index] { found += 1 }
            while note.at - want.line[from].at >= 7 * want.bar {
                if index - from >= 5, 5 * (found - (isFound[index] ? 1 : 0)) < index - from { isWhole = false }
                if isFound[from] { found -= 1 }
                from += 1
            }
        }
        // Nor phrases in a row that last six.
        var row = 0
        for (number, begin) in want.phrases.enumerated() {
            row = heard.lost.contains(number) ? row + (number + 1 < want.phrases.count ? want.phrases[number + 1] : max(begin, want.line.last?.at ?? 0)) - begin : 0
            if row >= 6 * want.bar { isWhole = false }
        }
        // When each tick of the tune was played.
        let fixed = want.line.indices.filter { isFound[$0] }.map { (Double(want.line[$0].at), strokes[best.line[best.partners[$0]!]].on) }
        let isLed = Set(want.line.indices.filter { isFound[$0] }.map { best.line[best.partners[$0]!] })
        func time(_ tick: Int) -> Double {
            guard let first = fixed.first, let last = fixed.last, last.0 > first.0 else { return fixed.first?.1 ?? 0 }
            let tick = Double(tick), pace = (last.1 - first.1) / (last.0 - first.0)
            guard let next = fixed.firstIndex(where: { $0.0 >= tick }) else { return last.1 + (tick - last.0) * pace }
            guard next > 0 else { return first.1 - (first.0 - tick) * pace }
            let (from, to) = (fixed[next - 1], fixed[next])
            return to.0 == from.0 ? to.1 : from.1 + (to.1 - from.1) * (tick - from.0) / (to.0 - from.0)
        }
        if !want.low.isEmpty { heard.low = pair(want.low.map(\.key), line(strokes, from: best.split, isHigh: false).map { strokes[$0].key }).share }
        // The tune may bring the note that makes a chord, but not everywhere.
        var bare = 0
        for (number, chord) in want.chords.enumerated() {
            // Before the first note of the tune and after its last there is nothing that says when.
            let begin = fixed.first.map { Double(chord.from) < $0.0 } ?? true ? -Double.infinity : time(chord.from), end = fixed.last.map { Double(chord.to) > $0.0 } ?? true ? Double.infinity : time(chord.to)
            let early = min(0.25, 0.2 * (end - begin))
            // What is struck while it goes, and what is held into most of it.
            let own = strokes.indices.filter { index in
                let own = strokes[index]
                return own.on >= begin - early && own.on < max(begin + 0.1, end - early) || own.on < begin - early && own.off ?? .infinity > (end.isFinite ? (begin + end) / 2 : begin + 0.5)
            }
            // The hand below: what is no note of the tune.
            let hand = own.filter { !isLed.contains($0) }.map { strokes[$0].key }
            let isLow = begin.isFinite && end.isFinite ? hand.first.map { $0 % 12 == chord.bass } ?? false || hand.min().map { $0 % 12 == chord.bass } ?? false : hand.contains { $0 % 12 == chord.bass }
            if !isLow || !chord.core.isEmpty && !own.contains(where: { chord.core.contains(strokes[$0].key % 12) }) { heard.off.append(number) }
            if !chord.core.isEmpty, !hand.contains(where: { chord.core.contains($0 % 12) }) { bare += 1 }
        }
        let isTune = heard.share >= bound(want.bars) && isWhole
        heard.isRight = isTune && heard.low >= bound(want.bars) - 0.05 && 4 * heard.off.count <= max(want.chords.count, want.chords.count > 1 ? 4 : 0) && 2 * bare <= want.chords.count
        // Something has to be worked on: the phrase of which least was there.
        if !isTune, heard.lost.isEmpty, let worst = parts.indices.min(by: { parts[$0].found * parts[$1].all < parts[$1].found * parts[$0].all }) { heard.lost = [worst] }
        return heard
    }
    /// So much of its very notes a part has at least.
    private static let least = 0.35
}

/// A whole tune that is learned by ear, in one key: phrase by phrase, then in a row, then all of it from memory.
struct WholeTune {
    let tune: Tune, key: MusicKey
    /// From this phrase on it goes on in another key.
    let turn: (phrase: Int, key: MusicKey)?
    /// Ticks of a bar.
    let bar: Int
    let line: [(note: Written, start: Int, end: Int)]
    /// The ticks of each phrase, and the chords that begin in them.
    let parts: [Range<Int>]
    let chords: [(from: Int, to: Int, chord: Numeral, bass: Written, name: String, key: MusicKey)]
    private let swings: [Piece.Swing]

    /// The app plays, and nothing is asked; the line of one phrase, its bass notes or its chords one after the other; or all of it in one's own way.
    enum Form { case listen, line, bass, chords, free }
    struct Step { let form: Form, phrases: Range<Int> }

    /// `song`: a part of the tune in place of all of it. `isNumbered`: the chords are named by their place in the key.
    /// `swings`: whether it is swung, where the user says it.
    init?(_ tune: Tune, _ song: Song? = nil, in key: MusicKey, turn: (phrase: Int, key: MusicKey)? = nil, isNumbered: Bool = false, swings: Bool? = nil) {
        guard let song = song ?? tune.song, key.isMinor == tune.minor else { return nil }
        let written = MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), parts = song.parts
        (self.tune, self.key, self.turn, bar, self.parts, self.swings) = (tune, key, turn, song.whole, parts, (swings.map { $0 ? [[0, 8]] : [] } ?? song.swing ?? []).map { Piece.Swing(tick: $0[0], unit: $0[1]) })
        let place = turn.map { parts[$0.phrase].lowerBound } ?? .max
        let old = Question.tonic(written, from: 60), notes = song.written, middle = notes.map { $0.note.key - old.key }.reduce(0, +) / max(1, notes.count)
        var tonic = Question.tonic(key, from: 48)
        // It lies around the middle of the right hand.
        tonic.step += 7 * Int((Double(69 - tonic.key - middle) / 12).rounded())
        let other = turn.map { Question.tonic($0.key, from: tonic.key) } ?? tonic
        line = notes.map { (Question.above($0.start < place ? tonic : other, $0.note.step - old.step, $0.note.key - old.key), $0.start, $0.end) }
        chords = song.changes.map { change in
            let key = change.from < place ? key : turn!.key
            let chord = Numeral(letter: change.chord.letter, semitones: change.chord.semitones, type: change.chord.type)
            let low = change.chord.bass.map { chord.low($0.letter, $0.semitones, in: key) } ?? chord.root(in: key)
            var bass = Written(step: low.letter + 14, alter: low.alter)
            while bass.key < 40 { bass.step += 7 }
            return (change.from, change.to, chord, bass, isNumbered ? Shift.number(chord) : chord.symbol(in: key) + (change.chord.bass == nil ? "" : "/" + Numeral.name(low)), key)
        }
        guard line.allSatisfy({ (21...108).contains($0.note.key) }), !chords.isEmpty, !parts.isEmpty else { return nil }
    }

    private func ticks(_ phrases: Range<Int>) -> Range<Int> { (phrases.lowerBound == 0 ? 0 : parts[phrases.lowerBound].lowerBound)..<parts[phrases.upperBound - 1].upperBound }
    private func notes(_ phrases: Range<Int>) -> [(note: Written, start: Int, end: Int)] {
        let own = ticks(phrases)
        return line.filter { own.contains($0.start) }
    }
    /// The chords that begin in these phrases; the one that goes on where none does.
    private func changes(_ phrases: Range<Int>) -> [(from: Int, to: Int, chord: Numeral, bass: Written, name: String, key: MusicKey)] {
        let own = ticks(phrases), here = chords.filter { own.contains($0.from) }
        return here.isEmpty ? chords.last { $0.from < own.lowerBound }.map { [(own.lowerBound, own.upperBound, $0.chord, $0.bass, $0.name, $0.key)] } ?? [] : here
    }

    /// What two phrases have in common when they are the same to the ear.
    private func trace(_ phrases: Range<Int>, hasChords: Bool) -> String {
        let begin = parts[phrases.lowerBound].lowerBound
        return notes(phrases).map { "\($0.note.key),\($0.start - begin)" }.joined(separator: " ") + (hasChords ? changes(phrases).map { "|\($0.from - begin),\($0.name)" }.joined() : "")
    }

    /// Each phrase that is new, two in a row, four, eight, and at the end the whole. What sounds like something before is not asked again.
    func walk(_ kind: Quiz.Kind) -> [Step] {
        // In another key the tune under which the bass goes is a new one.
        let isTune = kind == .bassed || kind == .song, kind = kind.base
        var steps = kind == .whole || isTune ? [Step(form: .listen, phrases: 0..<parts.count)] : [], met: Set<String> = []
        for number in parts.indices {
            let own = number..<number + 1
            if met.insert(trace(own, hasChords: kind != .whole)).inserted {
                if isTune, notes(own).count <= 12 { steps.append(Step(form: .line, phrases: own)) }
                switch kind {
                // Before the first chord of the tune there is no bass to find.
                case .roots, .backed: steps += (changes(own).isEmpty ? [] : [Step(form: kind == .roots ? .bass : .chords, phrases: own)]) + [Step(form: .free, phrases: own)]
                // More notes than that nobody keeps in mind one by one.
                default: steps.append(Step(form: notes(own).count > 12 ? .free : .line, phrases: own))
                }
            }
            var size = 2
            while (number + 1) % size == 0 {
                let own = number + 1 - size..<number + 1
                if own.count < parts.count, met.insert(trace(own, hasChords: kind != .whole)).inserted { steps.append(Step(form: .free, phrases: own)) }
                size *= 2
            }
        }
        if parts.count > 1 || kind == .whole { steps.append(Step(form: .free, phrases: 0..<parts.count)) }
        return steps
    }

    /// One phrase that was lost, by itself.
    func again(_ kind: Quiz.Kind, _ number: Int, isChord: Bool) -> Step {
        let own = number..<number + 1
        return Step(form: isChord ? kind.base == .roots ? .bass : .chords : notes(own).count > 12 ? .free : .line, phrases: own)
    }
    /// The phrase in which a chord begins.
    func phrase(of chord: Int, in phrases: Range<Int>) -> Int? {
        let own = changes(phrases)
        return own.indices.contains(chord) ? phrases.last { ticks($0..<$0 + 1).lowerBound <= own[chord].from } : nil
    }

    /// `asks`: what stands on the page of it.
    func question(_ item: String, _ step: Step, tempo: Int, given isGiven: Bool, upper: Int, low: Int, fromMemory: Bool = false) -> Question? {
        guard let named = Quiz.kind(item) else { return nil }
        var question = Question(item: item, kind: named, key: key)
        let kind = named.base, own = ticks(step.phrases), notes = notes(step.phrases), changes = changes(step.phrases)
        guard !notes.isEmpty else { return nil }
        // It begins with what sounds first.
        let begin = min(notes[0].start, step.form == .line ? .max : changes.map(\.from).filter { $0 >= parts[step.phrases.lowerBound].lowerBound || step.phrases.lowerBound == 0 }.min() ?? .max), beat = 60 / Double(tempo)
        let swung = Swung(swings, upbeat: 0, pace: beat / 480, times: notes.flatMap { [$0.start, $0.end] })
        func second(_ tick: Int) -> Double { max(0, swung.sounds(Double(tick)) - swung.sounds(Double(begin))) / 480 * beat }
        let isAccompanied = kind != .whole || step.form == .listen, asksChords = step.form == .bass || step.form == .chords
        question.sounds = notes.map { Sheet.Sounding(key: $0.note.key, on: second($0.start), off: second($0.end) - 0.03 * beat, velocity: asksChords ? upper : nil) }
        question.upper = notes.count
        let first = changes.prefix { $0.key == changes[0].key }, hands = [Array(first), Array(changes.dropFirst(first.count))].flatMap { own in own.first.flatMap { Voicing.close.voiced(own.map(\.chord), in: $0.key) } ?? [] }
        if isAccompanied {
            for (number, change) in changes.enumerated() {
                let end = second(min(change.to, own.upperBound)) - 0.05 * beat
                question.sounds.append(Sheet.Sounding(key: change.bass.key, on: second(change.from), off: end, velocity: step.form == .bass ? low : max(upper, 48)))
                guard kind != .roots, hands.indices.contains(number) else { continue }
                // Under the tune, where the left hand has it.
                let lowest = line.filter { $0.start < change.to && $0.end > change.from }.map(\.note.key).min() ?? 72, tones = hands[number][0].map(\.key)
                let off = tones.max().map { max(0, ($0 - lowest + 12) / 12) } ?? 0
                question.sounds += tones.map { $0 - 12 * off }.filter { $0 > change.bass.key }.map { Sheet.Sounding(key: $0, on: second(change.from), off: end, velocity: asksChords ? max(upper, 56) : upper) }
            }
        }
        switch step.form {
        case .bass:
            question.answer = changes.map { [$0.bass] }
            question.names = changes.map(\.name)
            question.isLine = true
        case .chords:
            guard !hands.isEmpty else { return nil }
            question.answer = hands.map { $0[0].map { Written(step: $0.step, alter: $0.alter) } }
            question.may = changes.map { Voicing.tensions($0.chord, in: $0.key) }
            question.names = changes.map(\.name)
        default:
            question.answer = notes.map { [$0.note] }
            question.isLine = true
        }
        question.given = isGiven ? [question.answer[0]] : []
        question.part = .init(title: tune.title, form: step.form, phrases: step.phrases, count: parts.count, isFromMemory: fromMemory)
        guard step.form == .free else { return question }
        var want = Recall.Want()
        want.line = notes.map { ($0.note.key, $0.start) }
        want.phrases = step.phrases.map { parts[$0].lowerBound }
        (want.bar, want.bars) = (bar, Double(own.upperBound - parts[step.phrases.lowerBound].lowerBound) / Double(bar))
        if kind != .whole {
            want.chords = changes.map { change in
                let tones = Voicing.tones(change.chord, in: change.key), classes = { (degrees: [Int]) in Set(tones.filter { degrees.contains($0.degree) }.map { (Sheet.Pitch(step: $0.letter, alter: $0.alter).key % 12 + 12) % 12 }) }
                // Third or seventh; of a suspended chord what stands for the third.
                return (change.from, min(change.to, own.upperBound), change.name, change.bass.key % 12, kind == .backed ? classes([2, 6]).isEmpty ? classes([1, 3]) : classes([2, 6]) : [])
            }
        }
        question.want = want
        return question
    }
}

/// The whole tunes of the app, the easy ones first.
enum WholeTunes {
    /// `phrase`: the level of Melodies that has phrases as hard as the one in the middle of its own.
    static let all: [(id: String, phrase: Int)] = LeadBook.shared.tunes.compactMap { tune -> (id: String, phrase: Int, level: Double)? in
        guard let song = tune.song else { return nil }
        let tonic = Question.tonic(MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), from: 60), notes = song.written
        var met: Set<[Phrase.Note]> = [], levels: [Double] = []
        for part in song.parts {
            let own = notes.filter { part.contains($0.start) }
            guard let first = own.first else { continue }
            let phrase = Phrase(title: "", isMinor: tune.minor, notes: own.map { Phrase.Note(letters: $0.note.step - tonic.step, semitones: $0.note.key - tonic.key, start: $0.start - first.start, length: $0.end - $0.start) })
            if met.insert(phrase.notes).inserted { levels.append(phrase.level) }
        }
        guard !levels.isEmpty else { return nil }
        // All that has to be kept in mind; what comes again costs little.
        return (tune.id, Phrase.step(levels.sorted()[levels.count / 2]), levels.reduce(0, +) + 0.5 * Double(song.parts.count))
    }.sorted { ($0.level, $0.id) < ($1.level, $1.id) }.map { ($0.id, $0.phrase) }

    static let phrases = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.phrase) })
}

extension Question {
    /// Some bars of a real piece for both hands, harder and longer from level to level. Its upper line and its bass are to be played back.
    static func hands(_ item: String, in key: MusicKey, tempo: Int, given isGiven: Bool, on room: Room = .whole, _ library: Library = .shared) -> Question? {
        guard let level = Int(Quiz.rest(item)), level >= 1 else { return nil }
        return hands(item, bars: level <= 4 ? 1 : level <= 8 ? 2 : 4, middle: 1 + 0.7 * Double(level - 1), most: 5 + 2 * level, in: key, tempo: tempo, given: isGiven, on: room, library)
    }

    /// `middle`: about as hard to read. `most`: moments in it.
    static func hands(_ item: String, bars: Int, middle: Double, most: Int, in key: MusicKey, tempo: Int, given isGiven: Bool, on room: Room, _ library: Library) -> Question? {
        func lies(_ index: Int) -> Bool { room.isWhole || library.reach(index).fits(room, sharps: key.sharps) }
        let all = library.extracts.indices.filter { index in
            let own = library.extracts[index]
            guard own.layout == .two, !own.changes, !own.isFree, own.reach <= library.reach, library.work(index).style != Reading.unknown else { return false }
            return own.isMinor == key.isMinor && own.bars >= bars && (!library.isMeasured || lies(index))
        }.map { (index: $0, off: abs(library.level($0, sharps: key.sharps) - middle)) }
        let near = all.filter { $0.off <= 0.5 }.shuffled().prefix(12)
        // In a key with many signs there may be none: then those that come nearest.
        for (index, _) in near + (near.count < 12 ? all.filter { $0.off > 0.5 }.sorted { $0.off < $1.off }.prefix(12 - near.count).shuffled() : []) {
            guard lies(index) else { continue }
            var question = Question(item: item, kind: .hands, key: key), example = Example(id: library.id(index), extract: index, key: key, marked: nil, isNote: false)
            guard (try? example.engrave(tempo: tempo)) != nil, let piece = example.piece else { continue }
            let end = piece.upbeat + bars * piece.bar, all = piece.notes.filter { $0.key > 0 && $0.touch != .grace && $0.start < end }
            /// The highest or the lowest note of each moment.
            func line(_ staff: Int) -> [(key: Int, at: Int)] {
                Dictionary(grouping: all.filter { $0.staff == staff }, by: \.start).map { at, own in (staff == 0 ? own.map(\.key).max()! : own.map(\.key).min()!, at) }.sorted { $0.at < $1.at }
            }
            let (high, low) = (line(0), line(1))
            guard high.count > 2, low.count > (bars > 1 ? 2 : 0), Set(all.map(\.start)).count <= most else { continue }
            // Of a longer extract only the beginning.
            example = Example(id: example.id, extract: index, key: key, marked: end < piece.ticks ? 0..<end : nil, isNote: false, end: end)
            guard let sounds = try? example.engrave(tempo: tempo) else { continue }
            (question.example, question.sounds, question.says) = (example, sounds, example.title)
            let first = min(high[0].at, low[0].at), begin = [low, high].filter { $0[0].at == first }.map { Question.written($0[0].key, in: key) }
            (question.answer, question.given) = ([begin], isGiven ? [begin] : [])
            let want = Recall.Want(line: high, phrases: [high[0].at], low: low, bars: Double(bars), bar: piece.bar)
            // Where the hands cross, the two lines are not told apart, however well they are played.
            guard Recall.listen((high + low).map { .init(key: $0.key, on: Double($0.at) / 960) }, to: want).isRight else { continue }
            question.want = want
            return question
        }
        return nil
    }

    /// A key of the keyboard as it is written in this key: a note of its scale, else the sharp or the flat that the signature leans to.
    static func written(_ note: Int, in key: MusicKey) -> Written {
        let own = [-1, 0, 1].compactMap { alter -> Written? in
            let plain = Written(key: note - alter)
            return plain.alter == 0 ? Written(step: plain.step, alter: alter) : nil
        }
        let signs = { (note: Written) -> Int in
            let letter = note.step % 7, order = [3, 0, 4, 1, 5, 2, 6], place = order.firstIndex(of: letter)!
            let usual = key.sharps > place ? 1 : -key.sharps > 6 - place ? -1 : 0
            return abs(note.alter - usual) * 4 + abs(note.alter - (key.sharps >= 0 ? 1 : -1))
        }
        return own.min { signs($0) < signs($1) } ?? Written(key: note)
    }
}
