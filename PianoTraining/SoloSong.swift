import Foundation

/// The whole songs as Improvisation takes them up, in their order (tools/sight-reading/order-songs.py): read without opening all tunes.
enum Songs {
    struct Entry {
        let id: String, title: String, key: MusicKey
        /// From the first chord on; how hard the tune is, 1 to 10, and whether its beginning has enough notes to be varied.
        let bars: Int, level: Double, varies: Bool
        /// Twelve bars, with the chords of a blues where they belong.
        let isBlues: Bool
        /// How often its chords and progressions come, for its length: in songs, in jazz, in both.
        let ranks: [Double]
        /// "7:m7"; "I-V-vi-IV:7", the number the tonic.
        let chords: [String], progressions: [String]

        /// In its own key where none is given.
        func item(_ way: SoloWay, in other: MusicKey? = nil) -> String { "\(id):\(way.rawValue):\((other ?? key).rawValue)" }
    }

    /// The checks set another file.
    nonisolated(unsafe) static var file = Bundle.main.url(forResource: "Whole", withExtension: "songs")
    static let all: [Entry] = {
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 10, let key = Int(parts[2]), let bars = Int(parts[3]), let level = Double(parts[4]) else { return nil }
            return Entry(id: parts[0], title: parts[1], key: MusicKey(rawValue: key), bars: bars, level: level, varies: parts[5] == "1", isBlues: parts[9] == "1", ranks: parts[6].split(separator: " ").compactMap { Double($0) },
                         chords: parts[7].split(separator: " ").map(String.init), progressions: parts[8].split(separator: " ").map(String.init))
        }
    }()
    static let named = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }

    /// A tune is varied from the easiest on; over a song one plays from that on whose chords and progressions come most, but the easiest
    /// blues of twelve bars is the first.
    static func order(_ way: SoloWay, _ source: ChordSource) -> [Entry] {
        let place = source == .songs ? 0 : source == .jazz ? 1 : 2
        if way == .chorus {
            var own = all.sorted { ($1.ranks[place], $0.id) < ($0.ranks[place], $1.id) }
            if let blues = own.indices.filter({ own[$0].isBlues }).min(by: { own[$0].level < own[$1].level }) { own.insert(own.remove(at: blues), at: 0) }
            return own
        }
        return all.filter(\.varies).sorted { ($0.level, $1.ranks[place], $0.id) < ($1.level, $0.ranks[place], $1.id) }
    }

    /// "ewld-12:chorus:7", the last number the key.
    static func split(_ item: String) -> (song: Entry, way: SoloWay)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count > 1, let way = SoloWay(rawValue: parts[1]), way.isOnSongs, let song = named[parts[0]] else { return nil }
        return (song, way)
    }

    /// Written down where a tune was played: here, in Lead sheets and in Playing by ear.
    static func mark(_ id: String) -> String { "tune:\(id)" }
    private static let titles = Dictionary(all.map { ("“\($0.title)”", $0.id) }) { first, _ in first }
    static func mark(title: String) -> String? { titles[title].map(mark) }
}

extension SoloExercise {
    /// A tune that is varied, or a chorus over the whole song. `bars`: so many of the tune, from its first chord on; 0 for all of them. `other`: another key than its own.
    /// `count`: the time to count off, in quarter notes; for none a bar, or two of short ones.
    init?(_ tune: Tune, _ way: SoloWay, in other: MusicKey? = nil, bars wanted: Int = 8, chords plays: Bool = true, bass low: Bool = true, plan: Plan = Plan(), count time: Double = 0) {
        guard let song = tune.song, way.isOnSongs, let first = song.changes.first else { return nil }
        let whole = song.whole, bar = Double(whole) / 480, begin = first.from / whole, all = song.count - begin
        // Of less than four bars that would be left the whole is played.
        let once = way == .chorus || wanted == 0 || all - wanted < 4 ? all : wanted, rounds = way == .chorus ? max(1, plan.frees) : 1, round = bar * Double(once)
        guard way == .chorus || once >= 8 else { return nil }
        let key = other ?? MusicKey(rawValue: song.sharps + (tune.minor ? 22 : 7)), pulse = song.time[1] == 8 && song.time[0] % 3 == 0 ? 1.5 : 1

        // The chords, one that comes again as one; the first one from the beginning of its bar on.
        var changes: [(from: Double, to: Double, chord: Tune.Change)] = []
        for own in song.changes where own.to > begin * whole && own.from < (begin + once) * whole {
            let to = Double(min(own.to, (begin + once) * whole) - begin * whole) / 480
            if let last = changes.last?.chord, last.semitones == own.chord.semitones, last.type == own.chord.type, last.bass?.semitones == own.chord.bass?.semitones { changes[changes.count - 1].to = to } else {
                changes.append((changes.isEmpty ? 0 : Double(own.from - begin * whole) / 480, to, own.chord))
            }
        }
        let numerals = changes.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type) }
        func isDominant(_ own: Numeral) -> Bool { own.type.intervals.map(\.semitones).starts(with: [0, 4, 7, 10]) }
        let isBlues = !tune.minor && [0, 5].allSatisfy { place in numerals.contains { $0.semitones == place && isDominant($0) } }
        let isJazz = pulse == 1 && !Set(tune.styles).isDisjoint(with: ["Jazz", "Jazz standards"])
        let lows = zip(changes, numerals).map { own, chord in own.chord.bass.map { chord.low($0.letter, $0.semitones, in: key) } ?? chord.root(in: key) }
        let moments = (0..<rounds).flatMap { number in
            changes.indices.map { index -> Moment in
                let chord = numerals[index], at = Double(number) * round, symbol = chord.symbol(in: key) + (changes[index].chord.bass == nil ? "" : "/" + Numeral.name(lows[index]))
                return Self.moment(index, of: numerals, in: key, from: at + changes[index].from, to: at + changes[index].to, symbol: symbol, isBlues: isBlues)
            }
        }

        // The tune as it is written; in another key it moves up or down, to where it stands closer to the staff.
        var sheet = Sheet()
        sheet.isMinor = tune.minor
        sheet.bars = (0..<once).map { number in
            var events = song.bars[song.order[begin + number]].n.map { n in
                Sheet.Event(pitches: n[0] < 0 ? [] : [Sheet.Pitch(step: n[0], alter: n[1], isTied: n[6] == 1)], length: Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]))
            }
            if number == once - 1, let last = events.indices.last, !events[last].pitches.isEmpty { events[last].pitches[0].isTied = false }
            return Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: events), Sheet.Voice(staff: 1, events: [Sheet.Event(length: Sheet.Length(type: 0))])],
                             time: number == 0 ? Sheet.Time(beats: song.time[0], unit: song.time[1]) : nil, sharps: number == 0 ? song.sharps : nil)
        }
        var shift = 0
        if key.sharps != song.sharps {
            guard let moved = try? sheet.transposed(to: key.sharps), let old = sheet.range, let new = moved.range else { return nil }
            (sheet, shift) = (moved, new.lowerBound - old.lowerBound)
        }

        // The tune, from its first bar with a chord on; the notes before it lead in.
        let line = song.line.map { Note(key: $0.key + shift, on: Double($0.start - begin * whole) / 480, off: Double($0.end - begin * whole) / 480, force: 1.25) }.filter { $0.on < round }
            .map { Note(key: $0.key, on: $0.on, off: min($0.off, round), force: $0.force) }
        // The tune sounds, or its chords alone while it stands on the staff; then the beats are counted.
        let count = time > 0 ? Self.counted(time, pulse) : Int((bar / pulse < 3 ? 2 * bar : bar) / pulse), counted = Double(count) * pulse, heard = way == .chorus ? 0 : plan.listens ? max(1, plan.tunes) : plan.writes ? 1 : 0
        // Four bars, or eight where these have hardly a note.
        let begins = [4, 8].first { count in count <= once && line.filter { $0.on >= 0 && $0.on < bar * Double(count) }.count >= 4 } ?? 0, loops = way == .chorus ? plan.listens && once >= 8 && begins > 0 ? 1 : 0 : heard
        // Its first bars are heard and played back before a chorus; and a tune once as it is, before all of it is changed. A long one was played before.
        let model = way == .chorus ? bar * Double(begins * loops) : way == .varied && plan.listens && once <= 16 ? round : 0, long = way == .chorus ? model : round, before = Double(loops) * long
        // The notes that lead into the tune sound before its first bar, from a beat on.
        let upbeat = plan.listens && loops > 0 ? line.map(\.on).filter { $0 >= -counted }.min().map { max(0, (-$0 / pulse).rounded(.up) * pulse) } ?? 0 : 0, ends = -model - counted
        var backing: [Note] = []
        if plays, let hands = (isJazz && low ? Voicing.rootless : .left).voiced(numerals, in: key, start: 0, mixed: true) {
            backing += Self.chords(moments, Self.fitting(moments, hands.map { $0.flatMap { $0 }.map(\.key) }, numerals, way), isJazz: isJazz, bar: bar)
        }
        if low { backing += Self.bass(moments, (0..<rounds).flatMap { _ in zip(numerals, lows).map { ($0, $1) } }, changes.map { $0.chord.bass != nil }, isJazz: isJazz, bar: bar, pulse: pulse) }
        func moved(_ notes: [Note], _ beats: Double) -> [Note] { notes.map { Note(key: $0.key, on: $0.on + beats, off: $0.off + beats, force: $0.force) } }

        (progression, self.way, self.key) = (Progression(id: tune.id, name: tune.title, group: tune.minor ? .minor : .major, chords: numerals, songs: 0, jazz: 0), way, key)
        (self.moments, bars, self.bar, self.pulse, motif, isSwung) = (moments, once * rounds, bar, pulse, nil, isJazz)
        self.backing = (0..<loops).flatMap { moved(backing.filter { $0.on < long }, ends - Double($0 + 1) * long) } + moved(backing.filter { $0.on < model }, -model) + backing
        phrases = plan.listens ? (0..<loops).flatMap { moved(line.filter { $0.on >= -counted && $0.on < long }.map { Note(key: $0.key, on: $0.on, off: min($0.off, long), force: $0.force) }, ends - Double($0 + 1) * long) } : []
        (self.count, self.tune, self.line, self.round, rest, listened, modelled, lead) = (count, tune, line.filter { $0.on >= 0 }, round, Double(plan.rest), upbeat + before, model, upbeat + before + counted + model)
        // The first half is of whole fours.
        if way == .half { half = bar * Double(max(4, once / 2 / 4 * 4)) }
        if way != .chorus { score = sheet }
    }

    // MARK: What is said of it

    /// So long before a beat a note belongs to it already: less where the line has a note just before it.
    func edge(_ beat: Double) -> Double { line.last { $0.on < beat }.map { min(0.3, max(0.05, (beat - $0.on) / 2)) } ?? 0.3 }

    /// The same before the first beat; after the bars that were played back it is the last of them.
    var early: Double { modelled > 0 ? edge(modelled) : 0.55 }

    /// More of the tune's notes than this, and a part is a copy: one slip in ten changes nothing, two notes in ten are a change.
    static let copy = 0.8

    /// What was played without a left hand that goes along; and its line, of notes struck together the highest.
    func upper(_ hits: [Hit], under: Int = 0) -> (all: [Hit], line: [Hit]) {
        let low = min(middle, line.map(\.key).min() ?? middle) - under, upper = hits.filter { $0.key >= low }, all = (2 * upper.count >= hits.count ? upper : hits).sorted { $0.beat < $1.beat }
        var out: [Hit] = []
        for hit in all {
            if let last = out.last, hit.beat - last.beat < 0.12 { if hit.key > last.key { out[out.count - 1] = hit } } else { out.append(hit) }
        }
        return (all, out)
    }

    /// The rests of the line that are longer than a beat, up to its end.
    var silent: [Hit] {
        var out: [Hit] = [], sounds = 0.0
        for note in line {
            if note.on - sounds > 1 { out.append(Hit(key: 0, beat: sounds, end: note.on)) }
            sounds = max(sounds, note.off)
        }
        return out
    }

    /// A note of the tune at its place, in any octave.
    func isTune(_ key: Int, at beat: Double) -> Bool {
        let place = beat < 0 ? beat : beat.truncatingRemainder(dividingBy: round)
        return line.contains { abs($0.on - place) <= 0.7 && ($0.key - key) % 12 == 0 }
    }

    /// Of a part of the tune and of what was played there, so much is the same: the note, in any octave, and its beat. Nothing where hardly a note was played.
    func copied(_ played: [Hit], _ part: Range<Double>) -> Double? {
        var left = line.filter { part.contains($0.on) }
        let own = played.filter { $0.beat >= part.lowerBound - edge(part.lowerBound) && $0.beat < part.upperBound - edge(part.upperBound) }, all = own.count + left.count
        let same = own.filter { hit in
            guard let index = left.indices.filter({ (left[$0].key - hit.key) % 12 == 0 && abs(left[$0].on - hit.beat) <= 0.35 }).min(by: { abs(left[$0].on - hit.beat) < abs(left[$1].on - hit.beat) }) else { return false }
            left.remove(at: index)
            return true
        }
        return 2 * Double(own.count) < (part.upperBound - part.lowerBound) / bar ? nil : 2 * Double(same.count) / Double(all)
    }

    /// Whether it went on to the end, without a gap; whether the tune was changed where it should be, and stood where it should stand; how many notes fit.
    func judged(song hits: [Hit]) -> Result {
        let early = self.early, model = modelled == 0 ? nil : matched(hits.filter { $0.beat > -0.55 - modelled && $0.beat <= -early }, [-modelled], until: modelled)
        let hits = hits.filter { $0.beat > -early && $0.beat < beats }
        guard !hits.isEmpty else { return Result(fits: [], right: 0, count: 1, text: "nothing was played", wrong: moments.map(\.from)) }
        // The tune's own notes are never wrong.
        let fits = zip(hits, judged(own: hits, from: 0).fits).map { isTune($0.key, at: $0.beat) ? 1 : $1 }, free = hits.indices.filter { hits[$0].beat >= half - edge(half) }.map { fits[$0] }
        // Who comes to rest on the last chord, or in the last bar, has played to the end.
        let end = max(beats - 2 * bar, min(beats - bar, moments.last!.from)), last = hits.map { max($0.beat, $0.end ?? $0.beat) }.max()!
        // Where the tune is silent the player may be.
        let gaps = gaps(hits + (way == .chorus ? [] : silent), from: 0, to: end)
        // Each takes its part of the whole: notes at random, of which three of five fit, are not right because they came without a gap.
        var share = (1 - gaps.beats / beats) * (free.isEmpty ? 0 : free.reduce(0, +) / Double(free.count)), words: [String] = []
        if let model, model.asked > 0 {
            if model.met < 0.6 * Double(model.asked) { share *= 0.75 }
            words.append("\(way == .chorus ? "its first bars" : "the tune"): \(Int(model.met.rounded(.down))) of \(model.asked) notes")
        }
        if way == .chorus {
            // The form is kept: chords and bars run on, and the player ends with the song.
            let isDone = last >= end - 0.2, bar = Int(last / bar)
            if !isDone { share *= 0.75 }
            words.append(isDone ? "to the end of the song" : "until bar \(bar % (bars / max(1, Int(beats / round))) + 1), then no more")
        } else {
            func notes(_ own: [Hit]) -> [SameTune.Note] { SameTune.onGrid(own.map { SameTune.Note(beat: $0.beat, key: $0.key, length: max(0.25, ($0.end ?? $0.beat + 0.5) - $0.beat)) }) }
            let tune = self.line.map { SameTune.Note(beat: $0.on, key: $0.key, length: $0.off - $0.on) }
            // Two notes at once are a chord, or a slip: the tune may stand there with the lower one or without it.
            let own = upper(hits), line = own.line, bars = Int((way == .half ? half : round) / bar)
            let known = zip(SameTune.recognised(notes(line), tune, bars: bars, beats: bar), SameTune.recognised(notes(own.all), tune, bars: bars, beats: bar)).map { $0 || $1 }, kept = Double(known.filter { $0 }.count) / Double(max(1, known.count))
            // Without a half that stays both have to change.
            let middle = way == .half ? half : bar * Double(max(4, bars / 2 / 4 * 4)), shares = (way == .half ? [middle..<round] : [0..<middle, middle..<round]).map { copied(line, $0) }, new = shares.map { $0 ?? 1 <= Self.copy }, changed = Double(new.filter { $0 }.count) / Double(new.count)
            share *= 0.5 + 0.5 * changed
            if way == .half {
                share *= 0.5 + 0.5 * kept
                words.append(kept == 1 ? "the first half is the tune" : kept == 0 ? "the first half is not the tune" : "the first half is the tune only in part")
                words.append(changed == 1 ? "the second is changed" : shares[0] == nil ? "the second is missing" : "the second is the tune as it was")
            } else {
                words.append(changed == 1 ? "the tune is changed" : shares.contains { $0 == nil } ? "half of it is missing" : changed == 0 ? "it is the tune as it was" : new[0] ? "its second half is the tune as it was" : "its first half is the tune as it was")
                // Said, not counted.
                if changed == 1, kept > 0.5 { words.append("it can still be heard") }
            }
        }
        words.append(gaps.count == 0 ? "without a gap" : "\(gaps.count) gap\(gaps.count == 1 ? "" : "s")")
        words.append("\(Int(free.reduce(0, +))) of \(free.count) notes fit")
        return Result(fits: fits, right: share * Double(hits.count), count: hits.count, text: words.joined(separator: " · "), wrong: gaps.at + zip(hits, fits).filter { $0.beat >= half - 0.3 && $1 == 0 }.map { max(0, $0.0.beat) })
    }
}
