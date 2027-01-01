import Foundation

/// A key as it was struck, in seconds from the beginning.
struct Stroke: Equatable { var key: Int, on: Double, off: Double, velocity: Int }

extension [Stroke] {
    /// What lies between two rests of three seconds in which no key is struck, half a minute at least.
    var pieces: [Range<Int>] {
        let cuts = [0] + indices.dropFirst().filter { self[$0].on - self[$0 - 1].on >= 3 } + [count]
        return zip(cuts, cuts.dropFirst()).filter { $0 < $1 && self[$1 - 1].on - self[$0].on > 30 }.map { $0..<$1 }
    }
}

/// A free playing laid on the notes of a sheet, whatever its speed, with wrong notes, stops and repeated passages; it finds by itself which bars were played.
struct Laid {
    /// The notes of the sheet and the strokes that belong together.
    let pairs: [(note: Int, stroke: Int)]
    /// Of the notes between the first and the last one played, the share that was.
    let share: Double
    /// The place in the sheet, in quarter notes, and the second it was played at, each once and in order.
    let places: [(at: Double, time: Double)]

    /// `notes`: those of the sheet, `on` and `off` in quarter notes, by `on`; `strokes` by `on`.
    init?(_ strokes: [Stroke], on notes: [Sheet.Sounding]) {
        var best = Laid(strokes, on: notes, rolled: 0)
        // Where little is found, chords may be rolled: keys that follow each other closely are one.
        if (best?.share ?? 0) < 0.7 {
            for rolled in [0.1, 0.17] { if let other = Laid(strokes, on: notes, rolled: rolled), other.pairs.count > best?.pairs.count ?? 0 { best = other } }
        }
        guard let best else { return nil }
        self = best
    }

    private init?(_ strokes: [Stroke], on notes: [Sheet.Sounding], rolled: Double) {
        let a = Self.chords(notes.map { ($0.on, $0.key) }, within: 0.01), b = Self.chords(strokes.map { ($0.on, $0.key) }, within: 0.045, rolled: rolled)
        guard !a.isEmpty, !b.isEmpty else { return nil }
        // A long concert is searched in stretches that overlap by half: 200 MB at a time.
        let room = max(2 * a.count, 200_000_000 / a.count)
        let found = stride(from: 0, to: max(1, b.count - room / 2), by: room / 2).map { from in Self.lay(a, Array(b[from..<min(b.count, from + room)])).map { ($0.0, $0.1 + from) } }.max { $0.count < $1.count }!
        guard found.count > 3 else { return nil }
        var pairs: [(note: Int, stroke: Int)] = [], used = Set<Int>(), done = Set<Int>()
        for (i, j) in found {
            for note in a[i].notes {
                if let stroke = b[j].notes.first(where: { strokes[$0].key == notes[note].key && !used.contains($0) }) {
                    pairs.append((note, stroke)); used.insert(stroke); done.insert(note)
                }
            }
        }
        // Notes of rolled chords and ornaments: the same key near the time that its neighbours give it.
        let places = Self.places(pairs, notes, strokes)
        guard let first = places.first?.at, let last = places.last?.at, last > first else { return nil }
        var byKey: [Int: [Int]] = [:]
        for index in strokes.indices where !used.contains(index) { byKey[strokes[index].key, default: []].append(index) }
        for note in notes.indices where !done.contains(note) && notes[note].on >= first && notes[note].on <= last {
            let time = Self.time(places, notes[note].on)
            guard let stroke = byKey[notes[note].key]?.filter({ !used.contains($0) }).min(by: { abs(strokes[$0].on - time) < abs(strokes[$1].on - time) }), abs(strokes[stroke].on - time) < 0.25 else { continue }
            pairs.append((note, stroke)); used.insert(stroke); done.insert(note)
        }
        self.pairs = pairs.sorted { $0.note < $1.note }
        self.places = Self.places(pairs, notes, strokes)
        share = Double(done.count) / Double(max(1, notes.count { $0.on >= first && $0.on <= last }))
    }

    /// Laid on the notes of one hand, which stand at these places among those of both: told by their places there.
    func among(_ hand: [Int]) -> Laid { Laid(pairs: pairs.map { (hand[$0.note], $0.stroke) }, share: share, places: places) }
    private init(pairs: [(note: Int, stroke: Int)], share: Double, places: [(at: Double, time: Double)]) { (self.pairs, self.share, self.places) = (pairs, share, places) }

    /// The piece out of a longer recording: the strokes that were found, and those on both sides until nobody strikes a key for three seconds.
    func cut(_ strokes: [Stroke]) -> [Stroke] {
        let own = pairs.map(\.stroke)
        var (from, to) = (own.min()!, own.max()!)
        while from > 0, strokes[from].on - strokes[from - 1].on < 3 { from -= 1 }
        while to < strokes.count - 1, strokes[to + 1].on - strokes[to].on < 3 { to += 1 }
        return Array(strokes[from...to])
    }

    var range: ClosedRange<Double> { places.first!.at...places.last!.at }
    /// The second at which a place of the sheet was played.
    func time(at place: Double) -> Double { Self.time(places, place) }

    /// The place in the sheet, in quarter notes, that sounds at a second.
    func place(at time: Double) -> Double {
        guard let next = places.firstIndex(where: { $0.time > time }) else { return range.upperBound }
        guard next > 0 else { return range.lowerBound }
        let (a, b) = (places[next - 1], places[next])
        return b.time > a.time ? a.at + (time - a.time) / (b.time - a.time) * (b.at - a.at) : a.at
    }

    private struct Chord { var low: UInt64 = 0, high: UInt64 = 0, notes: [Int] = []; var count: Int { low.nonzeroBitCount + high.nonzeroBitCount } }
    private static func chords(_ notes: [(on: Double, key: Int)], within gap: Double, rolled: Double = 0) -> [Chord] {
        var out: [Chord] = [], begun = -Double.infinity, before = begun
        for (index, note) in notes.enumerated() {
            if note.on - begun > gap && note.on - before > rolled || out.isEmpty { out.append(Chord()); begun = note.on }
            before = note.on
            if note.key < 64 { out[out.count - 1].low |= 1 << UInt64(max(0, note.key)) } else { out[out.count - 1].high |= 1 << UInt64(min(63, note.key - 64)) }
            out[out.count - 1].notes.append(index)
        }
        return out
    }

    /// Needleman and Wunsch over chords; at both ends either one may have more than the other.
    private static func lay(_ a: [Chord], _ b: [Chord]) -> [(Int, Int)] {
        let n = a.count, m = b.count, gap: Float = 0.5
        var before = [Float](repeating: 0, count: m + 1), row = before
        var way = [UInt8](repeating: 0, count: (n + 1) * (m + 1)), best: Float = 0, end = (0, 0)
        let counts = b.map(\.count)
        b.withUnsafeBufferPointer { b in counts.withUnsafeBufferPointer { counts in way.withUnsafeMutableBufferPointer { way in
            for i in 1...n {
                let chord = a[i - 1], own = chord.count
                row[0] = 0
                for j in 1...m {
                    let same = (chord.low & b[j - 1].low).nonzeroBitCount + (chord.high & b[j - 1].high).nonzeroBitCount
                    let both = before[j - 1] + (same > 0 ? 4 * Float(same) / Float(own + counts[j - 1]) - 1 : -1), up = before[j] - gap, left = row[j - 1] - gap
                    if both >= up && both >= left { row[j] = both; way[i * (m + 1) + j] = same > 0 ? 1 : 4 } else if up >= left { row[j] = up; way[i * (m + 1) + j] = 2 } else { row[j] = left; way[i * (m + 1) + j] = 3 }
                }
                if row[m] > best { (best, end) = (row[m], (i, m)) }
                swap(&before, &row)
            }
        } } }
        for j in 0...m where before[j] > best { (best, end) = (before[j], (n, j)) }
        var out: [(Int, Int)] = [], (i, j) = end
        while i > 0, j > 0 {
            switch way[i * (m + 1) + j] {
            case 1: out.append((i - 1, j - 1)); i -= 1; j -= 1
            case 4: i -= 1; j -= 1
            case 2: i -= 1
            default: j -= 1
            }
        }
        return out.reversed()
    }

    private static func places(_ pairs: [(note: Int, stroke: Int)], _ notes: [Sheet.Sounding], _ strokes: [Stroke]) -> [(at: Double, time: Double)] {
        var out: [(at: Double, time: Double)] = [], group: [Double] = [], at = -Double.infinity
        func close() { if !group.isEmpty { group.sort(); out.append((at, max(group[group.count / 2], out.last?.time ?? -.infinity))) } }
        for pair in pairs.sorted(by: { notes[$0.note].on < notes[$1.note].on }) {
            if notes[pair.note].on - at > 0.01 { close(); group = []; at = notes[pair.note].on }
            group.append(strokes[pair.stroke].on)
        }
        close()
        return out
    }
    private static func time(_ places: [(at: Double, time: Double)], _ place: Double) -> Double {
        var low = 0, high = places.count - 1
        while high - low > 1 { let middle = (low + high) / 2; if places[middle].at <= place { low = middle } else { high = middle } }
        let (a, b) = (places[low], places[min(high, places.count - 1)])
        return b.at > a.at ? a.time + (place - a.at) / (b.at - a.at) * (b.time - a.time) : a.time
    }
}

/// How a playing is shaped, beat by beat of the sheet; nothing where it says nothing.
struct Shaping {
    /// Quarter notes a minute; how hard the keys are struck, 1 to 127; how much of their written length the notes sound; how much harder the tune is struck than the rest.
    enum Side: Int, CaseIterable { case tempo, loudness, length, tune }
    var lines: [[Double?]]
    /// The playing's own middle, from which its line goes up and down.
    let middle: [Double]
    /// Beats that have notes in the sheet and are left out, because too few of them were found.
    let missed: Set<Int>
    subscript(_ side: Side) -> [Double?] { lines[side.rawValue] }

    /// `beats`: where each beat begins, in quarter notes, and the end of the last one. `lengths`: whether the ends of the notes can be trusted. `common`: the notes whose loudness and length count, those that another playing has too. `hand`: where one hand plays alone, the places of its notes; no others are missed.
    init(_ laid: Laid, _ strokes: [Stroke], on notes: [Sheet.Sounding], beats: [Double], lengths: Bool = true, common: Set<Int>? = nil, hand: [Int]? = nil) {
        let count = beats.count - 1
        var tempo = [Double?](repeating: nil, count: count), loud = tempo, length = tempo, tune = tempo
        var own = [[(note: Int, stroke: Int)]](repeating: [], count: count), beat = 0
        for pair in laid.pairs {
            while beat < count, notes[pair.note].on >= beats[beat + 1] - 0.001 { beat += 1 }
            if beat < count { own[beat].append(pair) }
        }
        var asked = [Int](repeating: 0, count: count)
        beat = 0
        for note in (hand.map { $0.map { notes[$0] } } ?? notes).sorted(by: { $0.on < $1.on }) {
            while beat < count, note.on >= beats[beat + 1] - 0.001 { beat += 1 }
            if beat < count { asked[beat] += 1 }
        }
        var missed: Set<Int> = []
        let used = Set(laid.pairs.map(\.stroke)), others = strokes.indices.filter { !used.contains($0) }.map { strokes[$0].on }.sorted()
        for beat in 0..<count {
            let (a, b) = (beats[beat], beats[beat + 1])
            // A beat says something only where most of its notes were found, and where the playing does not go elsewhere in between, as in a repeat.
            guard Double(own[beat].count) >= 0.7 * Double(asked[beat]) else { missed.insert(beat); continue }
            if a >= laid.range.lowerBound - 0.001, b <= laid.range.upperBound + 0.001 {
                let from = laid.time(at: a) + 0.03, to = laid.time(at: b) - 0.03
                guard others.count(where: { $0 >= from && $0 < to }) <= own[beat].count else { missed.insert(beat); continue }
            }
            if a >= laid.range.lowerBound - 0.001, b <= laid.range.upperBound + 0.001, !own[beat].isEmpty {
                let seconds = laid.time(at: b) - laid.time(at: a)
                if seconds > 0.02 { tempo[beat] = 60 * (b - a) / seconds }
            }
            if let common { own[beat].removeAll { !common.contains($0.note) } }
            guard !own[beat].isEmpty else { continue }
            loud[beat] = own[beat].map { Double(strokes[$0.stroke].velocity) }.reduce(0, +) / Double(own[beat].count)
            if lengths, let tempo = tempo[beat] {
                let parts = own[beat].map { (strokes[$0.stroke].off - strokes[$0.stroke].on) / max(0.02, (notes[$0.note].off - notes[$0.note].on) * 60 / tempo) }.sorted()
                // Shorter than a third is short, longer than twice is held by the pedal: how much more a recording does not tell.
                length[beat] = min(max(parts[parts.count / 2], 0.35), 2)
            }
            let top = own[beat].map { notes[$0.note].key }.max()!, (upper, lower) = (own[beat].filter { notes[$0.note].key >= top - 4 }, own[beat].filter { notes[$0.note].key < top - 4 })
            if !lower.isEmpty {
                func mean(_ pairs: [(note: Int, stroke: Int)]) -> Double { pairs.map { Double(strokes[$0.stroke].velocity) }.reduce(0, +) / Double(pairs.count) }
                tune[beat] = mean(upper) - mean(lower)
            }
        }
        self.missed = missed
        lines = [tempo, loud, length, tune]
        middle = lines.map { line in let all = line.compactMap { $0 }.sorted(); return all.isEmpty ? 0 : all[all.count / 2] }
    }

    /// How far a beat lies from the playing's own middle: tempo and length in powers of two, loudness and tune in steps.
    func off(_ side: Side, _ beat: Int) -> Double? {
        guard let value = self[side][beat] else { return nil }
        switch side {
        case .tempo, .length: return middle[side.rawValue] > 0 && value > 0 ? log2(value / middle[side.rawValue]) : nil
        case .loudness, .tune: return value - middle[side.rawValue]
        }
    }
}
