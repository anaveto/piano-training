import Foundation

/// What the user improvises with, from the narrowest choice to the widest.
enum SoloWay: String, Codable, CaseIterable, Identifiable {
    case tones, scale, guide, fours, motif

    var id: String { rawValue }
    var name: String { ["tones": "Chord tones", "scale": "Scale of each chord", "guide": "Guide tones", "fours": "Trading fours", "motif": "A motif"][rawValue]! }
    var details: String {
        ["tones": "only notes of the chord that sounds", "scale": "all notes of the scale that goes with each chord; a half step on the way counts, too", "guide": "each new chord begins with its third or seventh on top; then any notes of its scale",
         "fours": "the app plays four bars, then you do", "motif": "a short motif in every bar, moved so that it fits the chord"][rawValue]!
    }
    var level: Double { [.tones: 0, .scale: 1, .guide: 1.8, .fours: 2.4, .motif: 3][self]! }
    var pace: Double { [.tones: 1, .scale: 1, .guide: 0.9, .fours: 0.95, .motif: 0.85][self]! }
}

/// The settings of Improvisation.
struct Solo: Codable, Equatable {
    var progressions: Set = ["I-V-vi-IV"]
    var ways: Set = [SoloWay.tones]
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Technique.Order.fourths
    /// The notes that fit stand on the keyboard on the page.
    var shows = true
    /// Quarter notes a minute; at least so many bars in each key; what the app plays.
    var tempo = 80
    var bars = 16
    var chords = true
    var bass = true
    /// Of 100, for progressions of jazz and blues: the first of two eighths.
    var swing = 62
    /// The automatic mode, as in Progressions.
    var source = ChordSource.both
    var chosen = false
    var first = 70
    var most = 200
    var step = 5

    /// "I-V-vi-IV:tones", as they are listed.
    var groups: [String] { Progression.all.filter { progressions.contains($0.id) }.flatMap { own in SoloWay.allCases.filter(ways.contains).map { "\(own.id):\($0.rawValue)" } } }

    var list: [(progression: Progression, way: SoloWay, key: MusicKey)] {
        groups.flatMap { group in
            let (progression, way) = Self.split(group)!, open = Set(progression.keys), own = keys.intersection(open)
            return order.sorted(Array(own.isEmpty ? Set(keys.map(\.relative)) : own), minor: progression.isMinor).map { (progression, way, $0) }
        }
    }

    /// "I-V-vi-IV:tones:7", the last number the key: the frequent progressions, the narrow choices and few signs first.
    var items: [String] {
        let every = chosen && !groups.isEmpty ? Set(groups) : nil
        var all: [(level: Double, item: String)] = []
        for (rank, own) in Progression.order(source).enumerated() {
            for way in SoloWay.allCases {
                let group = "\(own.id):\(way.rawValue)"
                if let every, !every.contains(group) { continue }
                let open = own.keys.filter { !chosen || keys.contains($0) || keys.contains($0.relative) && keys.isDisjoint(with: own.keys) }
                for key in open.isEmpty ? own.keys : open { all.append((0.4 * Double(rank) + 0.1 * Double(own.chords.count) + way.level + 0.35 * Double(abs(key.sharps)), "\(group):\(key.rawValue)")) }
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }

    static func split(_ item: String) -> (progression: Progression, way: SoloWay)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count > 1, let progression = Progression.named[parts[0]], let way = SoloWay(rawValue: parts[1]) else { return nil }
        return (progression, way)
    }
    static func name(_ item: String) -> String? {
        guard let (progression, way) = split(item) else { return nil }
        return "\(progression.name ?? progression.title)\(Harmony.key(item).map { " in \($0.name)" } ?? ""), \(way.name.prefix(1).lowercased())\(way.name.dropFirst())"
    }
    static func pace(_ group: String) -> Double {
        guard let (progression, way) = split(group) else { return 1 }
        return way.pace * (progression.chords.contains { $0.beats < 4 } ? 0.75 : 1)
    }
}

/// A progression to improvise over in one key: which notes fit when, and what the app plays. All times in beats from the first bar on.
struct SoloExercise {
    struct Moment {
        let from: Double, to: Double
        let symbol: String, numeral: String
        /// Pitch classes: the chord, its third and seventh (of a triad the third alone), and its scale.
        let tones: Set<Int>, guide: Set<Int>, scale: Set<Int>
    }
    struct Note: Equatable { var key: Int, on: Double, off: Double, force: Double }
    /// A bar's rhythm, and the way it goes up and down in steps of the scale from its first note.
    struct Motif: Equatable { let beats: [Double], steps: [Int], end: Double }

    let progression: Progression, way: SoloWay, key: MusicKey
    let moments: [Moment]
    let bars: Int
    let backing: [Note]
    /// Of the fours: what the app plays, and in which bars.
    let phrases: [Note]
    let motif: Motif?
    let isSwung: Bool

    var beats: Double { Double(4 * bars) }
    func isUsers(_ beat: Double) -> Bool { way != .fours || Int(beat / 16) % 2 == 1 }
    func moment(at beat: Double) -> Int { moments.lastIndex { $0.from <= beat } ?? 0 }

    static let motifs = [
        Motif(beats: [0, 1, 2], steps: [0, 1, 2], end: 3.5), Motif(beats: [0, 1, 1.5, 2], steps: [0, 2, 1, 0], end: 3.5), Motif(beats: [0, 0.5, 1, 2], steps: [0, 1, 2, 0], end: 3),
        Motif(beats: [0, 1.5, 2], steps: [0, -1, 0], end: 3.5), Motif(beats: [0, 1, 1.5, 2.5], steps: [0, 2, 1, -1], end: 3.5), Motif(beats: [0.5, 1, 1.5, 2], steps: [0, 1, 2, 4], end: 3.5),
        Motif(beats: [0, 0.5, 1.5, 2, 3], steps: [0, 2, 1, 3, 2], end: 3.8), Motif(beats: [0, 1.5, 2, 2.5], steps: [4, 2, 1, 0], end: 3.8),
    ]

    /// The notes that go with a chord: those of the key where the chord belongs to it, or leads to another one of it; else by its kind.
    static func scale(_ chord: Numeral, in key: MusicKey) -> Set<Int> {
        let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, root = (home + chord.semitones) % 12
        let own = Set((key.isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]).map { (home + $0) % 12 }), kinds = chord.type.intervals.map(\.semitones), tones = Set(kinds.map { (root + $0) % 12 })
        let type = chord.type.rawValue, isDominant = kinds.contains(4) && kinds.contains(10), isMinor = kinds.contains(3) && !kinds.contains(6)
        func by(_ steps: [Int]) -> Set<Int> { tones.union(steps.map { (root + $0) % 12 }) }
        if tones.isSubset(of: own) { return own }
        if type.hasPrefix("dim") { return by([0, 2, 3, 5, 6, 8, 9, 11]) }
        if kinds.contains(6), kinds.contains(3) { return by([0, 1, 3, 5, 6, 8, 10]) }
        if own.contains(root), isDominant || kinds == [0, 4, 7], own.contains((root + 5) % 12) || own.contains((root + 7) % 12) && isDominant {
            // The key's notes, but for those next to the chord's that they stand in for.
            let third = (root + 3) % 12, seventh = (root + 11) % 12
            return tones.union(own.subtracting(isDominant ? [third, seventh] : [third]))
        }
        if isDominant { return by([0, 2, 4, 6, 7, 9, 10]) }
        if isMinor { return kinds.contains(11) ? by([0, 2, 3, 5, 7, 9, 11]) : by([0, 2, 3, 5, 7, 9, 10]) }
        return by([0, 2, 4, 6, 7, 9, 11])
    }

    /// `turn`: which motif, or how the app's phrases go.
    init(_ progression: Progression, _ way: SoloWay, in key: MusicKey, bars least: Int = 16, turn: Int = 0, chords plays: Bool = true, bass low: Bool = true) {
        let rounds = max(1, Int((Double(way == .fours ? max(16, least) : least) / Double(progression.bars)).rounded(.up)))
        let all = Array(repeating: progression.chords, count: rounds).flatMap { $0 }
        (self.progression, self.way, self.key) = (progression, way, key)
        // Eight bars, or two turns of the fours, at least.
        bars = progression.bars * rounds
        var moments: [Moment] = [], at = 0.0
        for chord in all {
            let root = chord.root(in: key), low = Sheet.Pitch(step: 28 + root.letter, alter: root.alter).key, kinds = chord.type.intervals.map(\.semitones)
            func classes(_ steps: [Int]) -> Set<Int> { Set(steps.map { ($0 + low) % 12 }) }
            let third = kinds.first { (3...5).contains($0) } ?? kinds[1], seventh = kinds.first { (9...11).contains($0) }
            var scale = Self.scale(chord, in: key)
            // In a blues the notes of its scale fit over the three main chords, but for one that rubs against the chord's seventh.
            if progression.group == .blues, [0, 5, 7].contains(chord.semitones) {
                let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12
                if kinds == [0, 4, 7, 10], !key.isMinor { scale = classes([0, 2, 4, 5, 7, 9, 10]) }
                scale.formUnion([0, 3, 5, 6, 7, 10].map { (home + $0) % 12 }.filter { $0 != (low + 11) % 12 })
            }
            moments.append(Moment(from: at, to: at + Double(chord.beats), symbol: chord.symbol(in: key), numeral: chord.text, tones: classes(kinds), guide: classes([third] + (seventh.map { [$0] } ?? [])), scale: scale))
            at += Double(chord.beats)
        }
        self.moments = moments
        let isJazz = [.jazz, .jazzMinor, .blues].contains(progression.group)
        isSwung = isJazz
        motif = way == .motif ? Self.motifs[turn % Self.motifs.count] : nil
        var backing: [Note] = []
        if plays, let voicing = [Voicing.rootless, .left, .close].first(where: { $0.suits(progression) }), let hands = voicing.voiced(progression.chords, in: key, start: 0) {
            for (index, moment) in moments.enumerated() {
                let keys = hands[index % progression.chords.count].flatMap { $0 }.map(\.key)
                for start in stride(from: moment.from, to: moment.to, by: 4) {
                    let end = min(moment.to, start + 4)
                    // Held in songs; on one and on the second half of two in jazz.
                    let strokes = !isJazz ? [(start, end - 0.1)] : end - start > 2 ? [(start, start + 1.3), (start + 1.5, start + 1.9)] : [(start, start + 0.9)]
                    for (on, off) in strokes { backing += keys.map { Note(key: $0, on: on, off: off, force: 0.8) } }
                }
            }
        }
        if low {
            let roots = all.map { chord -> Int in let root = chord.root(in: key), low = 36 + (Sheet.Pitch(step: root.letter, alter: root.alter).key + 8) % 12 - 8; return low < 33 ? low + 12 : low }
            for (index, moment) in moments.enumerated() {
                let kinds = all[index].type.intervals.map(\.semitones), root = roots[index], next = roots[(index + 1) % roots.count], beats = Int(moment.to - moment.from)
                let fifth = kinds.first { (6...8).contains($0) } ?? 7, third = kinds.first { (3...5).contains($0) } ?? 4
                for beat in 0..<beats {
                    let on = moment.from + Double(beat), isLast = beat == beats - 1
                    if isJazz {
                        // A walking bass: the chord's notes, and a half step to the next root.
                        backing.append(Note(key: isLast && beats > 1 ? next + (next > root ? -1 : 1) : root + [0, third, fifth, third, 0, fifth, 12, fifth][beat % 8], on: on, off: on + 0.92, force: 1))
                    } else if beat % 2 == 0 {
                        backing.append(Note(key: beat % 4 == 0 ? root : root + (root + fifth > 50 ? fifth - 12 : fifth), on: on, off: on + 1.9, force: 1))
                    }
                }
            }
        }
        self.backing = backing
        phrases = way == .fours ? Self.phrases(moments, bars, turn) : []
    }

    /// Eighths and quarters in the scale of each chord, with a note of the chord on each strong beat, by steps where they can be.
    private static func phrases(_ moments: [Moment], _ bars: Int, _ seed: Int) -> [Note] {
        var state = UInt64(seed &* 7919 &+ 17), out: [Note] = [], last = 72
        func random(_ count: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(count))
        }
        let rhythms: [[Double]] = [[0, 1, 1.5, 2, 3], [0, 0.5, 1, 2, 2.5, 3], [0, 1, 2, 2.5, 3, 3.5], [0, 0.5, 1, 1.5, 2], [0, 1.5, 2, 3], [0.5, 1, 1.5, 2, 3]]
        for part in stride(from: 0, to: bars, by: 8) {
            for bar in part..<min(bars, part + 4) {
                let isEnd = bar == part + 3, rhythm = isEnd ? [0, 1, 2] : rhythms[random(rhythms.count)]
                for (index, beat) in rhythm.enumerated() {
                    let on = Double(4 * bar) + beat, moment = moments[moments.lastIndex { $0.from <= on } ?? 0], isStrong = beat.truncatingRemainder(dividingBy: 2) == 0
                    let open = (60...84).filter { (isStrong ? moment.tones : moment.scale).contains($0 % 12) && $0 != last }
                    let near = open.sorted { (abs($0 - last), $0) < (abs($1 - last), $1) }
                    // Mostly the nearest ones, back to the middle from the edges.
                    let key = last > 80 ? near.first { $0 < last }! : last < 63 ? near.first { $0 > last }! : near[random(index == 0 ? 4 : 2)]
                    let next = index + 1 < rhythm.count ? Double(4 * bar) + rhythm[index + 1] : Double(4 * bar) + (isEnd ? 3.5 : 4)
                    out.append(Note(key: key, on: on, off: next - 0.05, force: 1.25))
                    last = key
                }
            }
        }
        return out
    }

    /// A beat as it sounds: the second eighth of a beat later in swing.
    static func swung(_ beat: Double, _ swing: Int) -> Double {
        let whole = beat.rounded(.down), part = beat - whole, share = Double(swing) / 100
        return whole + (part < 0.5 ? part * 2 * share : share + (part - 0.5) * 2 * (1 - share))
    }
    /// The other way round.
    static func straight(_ beat: Double, _ swing: Int) -> Double {
        let whole = beat.rounded(.down), part = beat - whole, share = Double(swing) / 100
        return whole + (part < share ? part / (2 * share) : 0.5 + (part - share) / (2 * (1 - share)))
    }

    // MARK: What fits

    struct Hit: Equatable { let key: Int, beat: Double }
    /// `fits`: of each note that was played, 1, or 0. `right` and `count`: what the way asks for.
    struct Result { var fits: [Double], right = 0.0, count = 0, text = "" }

    /// A note just before a new chord may belong to it already, and one just after it to the one before.
    private func near(_ beat: Double) -> [Moment] {
        let at = moment(at: beat), own = moments[at]
        return [own] + (at + 1 < moments.count && own.to - beat <= 0.55 ? [moments[at + 1]] : []) + (at > 0 && beat - own.from <= 0.15 ? [moments[at - 1]] : [])
    }

    func fits(_ key: Int, at beat: Double) -> Bool { near(beat).contains { (way == .tones ? $0.tones : $0.scale).contains(key % 12) } }

    /// What is said at the end. `beat` of a hit without swing.
    func judged(_ hits: [Hit]) -> Result {
        let hits = hits.filter { $0.beat > -0.55 && $0.beat < beats && isUsers(max(0, $0.beat)) }
        var fits = hits.map { self.fits($0.key, at: max(0, $0.beat)) ? 1.0 : 0 }
        // A half step on the way to a note that fits.
        if way != .tones {
            for index in fits.indices.dropLast() where fits[index] == 0 && fits[index + 1] == 1 && abs(hits[index].key - hits[index + 1].key) == 1 && hits[index + 1].beat - hits[index].beat <= 1.05 { fits[index] = 1 }
        }
        /// The line between two beats: with both hands that of the right one, and of notes struck together the highest.
        func line(_ from: Double, _ to: Double) -> [(hit: Hit, fit: Double)] {
            let own = zip(hits, fits).filter { $0.0.beat >= from && $0.0.beat < to }, upper = own.filter { $0.0.key >= 60 }
            var line: [(hit: Hit, fit: Double)] = []
            for (hit, fit) in upper.isEmpty ? own : upper {
                if let last = line.last, hit.beat - last.hit.beat < 0.12 { if hit.key > last.hit.key { line[line.count - 1] = (hit, fit) } } else { line.append((hit, fit)) }
            }
            return line
        }
        var result = Result(fits: fits, right: fits.reduce(0, +), count: fits.count)
        let share = result.count == 0 ? "no notes" : "\(Int(result.right)) of \(result.count) notes fit"
        switch way {
        case .tones, .scale, .fours: result.text = share
        case .guide:
            // The first note of each chord counts, and every note that does not fit.
            var met = 0
            for (index, own) in moments.enumerated() {
                let begin = index == 0 ? -0.55 : own.from - 0.55
                if let first = line(begin, min(own.to, own.from + 1.5)).first(where: { own.guide.contains($0.hit.key % 12) || $0.hit.beat >= own.from - 0.15 }), own.guide.contains(first.hit.key % 12) { met += 1 }
            }
            let wrong = fits.filter { $0 == 0 }.count
            (result.right, result.count) = (Double(met), moments.count + wrong)
            result.text = "\(met) of \(moments.count) chords begin with a third or seventh · \(share)"
        case .motif:
            guard let motif else { break }
            var points = 0.0, there = 0
            for bar in 0..<bars {
                let from = Double(4 * bar), line = line(from - 0.3, from + 3.7)
                guard line.count == motif.beats.count else { continue }
                let isOnTime = zip(line, motif.beats).allSatisfy { abs($0.0.hit.beat - from - $0.1) <= 0.3 }
                let turns = zip(line, line.dropFirst()).map { ($1.hit.key - $0.hit.key).signum() }, wanted = zip(motif.steps, motif.steps.dropFirst()).map { ($1 - $0).signum() }
                guard isOnTime else { continue }
                there += 1
                points += (turns == wanted ? 1 : 0.5) * (line.allSatisfy { $0.fit == 1 } ? 1 : 0.5)
            }
            (result.right, result.count) = (points, bars)
            result.text = "the motif in \(there) of \(bars) bars · \(share)"
        }
        return result
    }

    /// Enough was played to say something: a note for every two bars, at least.
    func isPlayed(_ hits: [Hit]) -> Bool { 2 * hits.filter { $0.beat > -0.55 && isUsers(max(0, $0.beat)) }.count >= (way == .fours ? bars / 2 : bars) }

    /// The motif on the first chord, one bar, for the staff.
    var written: Sheet? {
        guard let motif, let first = moments.first else { return nil }
        let scale = (60...96).filter { first.scale.contains($0 % 12) }
        guard let begin = scale.firstIndex(where: { first.tones.contains($0 % 12) && $0 >= (motif.steps.min()! < 0 ? 64 : 60) }) else { return nil }
        var sheet = Sheet(), voice = Sheet.Voice(staff: 0), at = 0
        sheet.isMinor = key.isMinor
        func fill(_ ticks: Int, _ pitches: [Sheet.Pitch]) {
            var left = ticks
            while left > 0 {
                let length = Sheet.Length.filling(left)
                left -= Int(length.plain)
                voice.events.append(Sheet.Event(pitches: pitches.map { var own = $0; own.isTied = left > 0; return own }, length: length))
                if pitches.isEmpty == false, left > 0, left < 60 { break }
            }
        }
        for (index, beat) in motif.beats.enumerated() {
            let on = Int(beat * 480), end = Int((index + 1 < motif.beats.count ? motif.beats[index + 1] : min(4, motif.end.rounded())) * 480)
            if on > at { fill(on - at, []) }
            let number = scale[min(scale.count - 1, max(0, begin + motif.steps[index]))]
            fill(end - on, [Self.pitch(number, in: key, progression.chords[0])])
            at = end
        }
        if at < 1920 { fill(1920 - at, []) }
        sheet.bars = [Sheet.Bar(voices: [voice, Sheet.Voice(staff: 1, events: [Sheet.Event(length: Sheet.Length(type: 0))])], time: Sheet.Time(), sharps: key.sharps)]
        return sheet
    }

    /// A key written as a note of the key, or of the chord.
    static func pitch(_ number: Int, in key: MusicKey, _ chord: Numeral) -> Sheet.Pitch {
        let order = [3, 0, 4, 1, 5, 2, 6], changed = key.sharps > 0 ? order.prefix(key.sharps) : order.suffix(-key.sharps), root = chord.root(in: key)
        let own = (0..<7).map { ($0, changed.contains($0) ? key.sharps.signum() : 0) }, low = Sheet.Pitch(step: 28 + root.letter, alter: root.alter)
        let chords = chord.type.intervals.map { interval -> (Int, Int) in
            let step = low.step + interval.letters, plain = Sheet.Pitch(step: step, alter: 0)
            return (step % 7, low.key + interval.semitones - plain.key)
        }
        for (letter, alter) in chords + own + (0..<7).map({ ($0, key.sharps < 0 ? -1 : 1) }) + (0..<7).map({ ($0, 0) }) {
            for octave in 3...8 { let pitch = Sheet.Pitch(step: 7 * octave + letter, alter: alter); if pitch.key == number { return pitch } }
        }
        return Sheet.Pitch(step: 28, alter: 0)
    }
}
