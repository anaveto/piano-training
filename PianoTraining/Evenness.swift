import Foundation

/// What is heard at speed: a note that stands off its neighbours in time or loudness, a place in the beat that is always late,
/// a beat that stumbles, all of it beside the metronome, the hands one after the other.
struct Strict: Codable, Equatable {
    /// Per cent of the distance to the next note that a note may be off its neighbours, and milliseconds that it may be in any case.
    /// Trained pianists at 8 notes a second stay within 10 of both with 19 notes of 20 (van Vugt et al. 2013).
    var judgesTime = true
    var share = 10
    var least = 10
    /// The same for how far the playing on the whole may be off the metronome.
    var judgesBeat = true
    var beatShare = 30
    var beatLeast = 35
    /// Steps of loudness (of 127) that a note may be louder or softer than its neighbours.
    var judgesLoudness = true
    var loudness = 15
    /// Milliseconds between the hands, and between the notes of a chord.
    var judgesHands = true
    var hands = 25

    /// Tenths of a level that the loudness may be off the one asked for (from mf to f is one), and per cent of a crescendo or diminuendo that are enough.
    var level = 10
    var change = 50
    /// Per cent of the notes that may be yellow in an exercise that is clean.
    var offs = 10
    /// Steps of loudness that one voice inside a hand has to be above the others.
    var voice = 10
    /// A key that is struck harder comes down sooner: milliseconds between the notes of a chord then.
    static let lead = 40

    /// The part of the notes that may be held too long or too short, or come late to the beat, in a clean exercise.
}

struct Evenness {
    /// A key as it was struck. Times are seconds: when it was due, and how much later it came.
    struct Stroke {
        let id: Int, staff: Int, at: Double, after: Double, velocity: Int
        /// The beat, and the place in it: a part from 0 to 1.
        let beat: Int, place: Double
        /// How hard a key is struck for the loudness that is asked for here.
        var asked: Double?
        var isAccented = false
        /// An accent stands on the page: louder is right, and how much is not judged.
        var isMarked = false
    }
    enum Fault: Hashable { case early, late, ahead, behind, apart, loud, soft }

    /// By the strokes' own numbers.
    private(set) var faults: [Int: [Fault]] = [:]
    /// By how much, for the reader.
    private(set) var amounts: [Int: [Fault: String]] = [:]
    /// What keeps it from being clean, the most important first. A single note a little off is no such thing.
    private(set) var problems: [String] = []
    var isClean: Bool { problems.isEmpty }
    /// Nothing but one beat that is so little uneven that a trained pianist has it too, once in a while.
    private(set) var isDoubtful = false

    /// Notes on either side that a note is compared with.
    static let around = 4
    /// Slower than that a note is judged by the beat alone.
    static let slowest = 0.8
    /// How uneven a beat is, in limits: from here on it is named, and from there on it is certain.
    static let uneven = 1.6, certain = 2.0

    /// What one hand strikes at one moment.
    private struct Onset {
        let strokes: [Stroke], at: Double, after: Double
        var near = Double.infinity, off: Double?, line = 0.0, louder: Double?
        var beat: Int { strokes[0].beat }
        var place: Double { strokes[0].place }
        var loudest: Stroke { strokes.max { $0.velocity < $1.velocity }! }
    }

    /// `isOver`: with what shows only on the whole. `asksLoudness`: the loudness that the signs ask for has to be followed; else both who follows it and who does not is even. `accents`: a note that has one is louder than the others by a third of the limit, at least.
    init(_ strokes: [Stroke], _ limits: Strict, timing: Double = .infinity, isOver: Bool = true, asksLoudness: Bool = true) {
        var hands: [[Onset]] = []
        for staff in 0...1 {
            var onsets = Dictionary(grouping: strokes.filter { $0.staff == staff }, by: \.at).sorted { $0.key < $1.key }.map { at, own in
                Onset(strokes: own, at: at, after: Self.median(own.map(\.after)))
            }
            for index in onsets.indices {
                let before = index > 0 ? onsets[index].at - onsets[index - 1].at : .infinity, next = index + 1 < onsets.count ? onsets[index + 1].at - onsets[index].at : .infinity
                onsets[index].near = min(before, next)
            }
            Self.measure(&onsets, asksLoudness)
            hands.append(onsets)
        }
        func limit(_ onset: Onset) -> Double { min(timing, max(Double(limits.least) / 1000, Double(limits.share) / 100 * onset.near)) }
        func blame(_ onset: Onset, _ fault: Fault, _ amount: String) {
            for stroke in onset.strokes where faults[stroke.id]?.contains(fault) != true { faults[stroke.id, default: []].append(fault); amounts[stroke.id, default: [:]][fault] = amount }
        }
        func ms(_ seconds: Double) -> String { "\(Int((abs(seconds) * 1000).rounded())) ms" }
        func beside(_ onset: Onset) -> String { "by \(ms(onset.off!)) beside its neighbours" }
        var words: [(weight: Double, text: String)] = []

        if limits.judgesTime {
            var single = 0, most = 0.0, stumbles: Set<Int> = [], places: [String: Set<Int>] = [:], order: [(key: String, weight: Double)] = []
            for (staff, onsets) in hands.enumerated() {
                for onset in onsets {
                    guard let off = onset.off, abs(off) > limit(onset) else { continue }
                    blame(onset, off > 0 ? .late : .early, beside(onset))
                    if abs(off) > 2 * limit(onset) { single += 1 }
                }
                guard isOver else { continue }
                // The same place in every beat, as the second of four: less is heard when it comes again and again.
                let beats = Dictionary(grouping: onsets.filter { $0.off != nil }, by: \.beat)
                var each: [String: [Onset]] = [:]
                for own in beats.values where own.count > 1 {
                    for (index, onset) in own.sorted(by: { $0.at < $1.at }).enumerated() { each["\(Self.ordinal(index + 1)) of \(own.count)", default: []].append(onset) }
                }
                for (place, own) in each where own.count > 2 {
                    let offs = own.map { $0.off! }, mean = offs.reduce(0, +) / Double(offs.count)
                    let error = (offs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(offs.count - 1) / Double(offs.count)).squareRoot(), least = 0.6 * limit(own[0])
                    guard abs(mean) > least, abs(mean) > 2 * error else { continue }
                    for onset in own where onset.off! * mean > 0 && abs(onset.off!) > least { blame(onset, mean > 0 ? .late : .early, beside(onset)) }
                    let key = "\(place) \(mean > 0 ? "late" : "early")"
                    if places[key] == nil { order.append((key, abs(mean))) }
                    places[key, default: []].insert(staff)
                }
                // A beat whose notes follow each other unevenly, though each one alone may pass.
                for (beat, own) in beats where own.count > 2 {
                    let row = own.sorted { $0.at < $1.at } + (beats[beat + 1]?.min { $0.at < $1.at }.map { [$0] } ?? [])
                    let steps = zip(row, row.dropFirst()).map { $1.off! - $0.off! }, uneven = (steps.reduce(0) { $0 + $1 * $1 } / Double(steps.count)).squareRoot()
                    guard uneven > Self.uneven * limit(own[0]) else { continue }
                    stumbles.insert(beat)
                    most = max(most, uneven / limit(own[0]))
                    for onset in own where abs(onset.off!) > limit(onset) / 2 { blame(onset, onset.off! > 0 ? .late : .early, beside(onset)) }
                }
            }
            for (key, weight) in order.sorted(by: { $0.weight > $1.weight }).prefix(3) {
                words.append((3 + weight, "\(places[key]!.count == 2 || hands.contains { $0.isEmpty } ? "" : places[key]! == [0] ? "right hand " : "left hand ")\(key) by \(Int((weight * 1000).rounded())) ms"))
            }
            isDoubtful = words.isEmpty && single == 0 && stumbles.count == 1 && most < Self.certain
            if stumbles.count > single { words.append((2, stumbles.count == 1 ? isDoubtful ? "1 beat slightly uneven" : "1 beat uneven" : "\(stumbles.count) beats uneven")) } else if single > 0 { words.append((2, single == 1 ? "1 note out of time" : "\(single) notes out of time")) }
        }
        if limits.judgesBeat {
            var ahead: [Double] = []
            for onset in hands.joined() where onset.off != nil {
                let most = min(timing, max(Double(limits.beatLeast) / 1000, Double(limits.beatShare) / 100 * onset.near))
                guard abs(onset.line) > most else { continue }
                blame(onset, onset.line < 0 ? .ahead : .behind, "by \(ms(onset.line)) against the metronome")
                ahead.append(onset.line)
            }
            // As much as one stroke of them may be an accident.
            if ahead.count > 2 {
                let mean = ahead.reduce(0, +) / Double(ahead.count)
                words.append((2.5, "\(Int((abs(mean) * 1000).rounded())) ms \(mean < 0 ? "ahead of" : "behind") the beat"))
            }
        }
        if limits.judgesHands {
            let most = Double(limits.hands) / 1000
            // The notes of a chord: from the first to the last one.
            let chords = hands.joined().filter { $0.strokes.count > 1 }, loose = chords.filter { own in own.strokes.map(\.after).max()! - own.strokes.map(\.after).min()! > most }
            for onset in loose {
                // Only the fingers that were off count: against the note in the middle, of two the one nearer to where the hand was.
                let own = onset.strokes.sorted { $0.after < $1.after }, place = onset.off == nil ? 0 : onset.line, low = own[(own.count - 1) / 2].after, high = own[own.count / 2].after
                let middle = abs(low - place) <= abs(high - place) ? low : high, far = own.map { abs($0.after - middle) }.max()!
                for stroke in own where abs(stroke.after - middle) > most || abs(stroke.after - middle) == far {
                    faults[stroke.id, default: []].append(.apart)
                    amounts[stroke.id, default: [:]][.apart] = "\(ms(stroke.after - middle)) \(stroke.after < middle ? "before" : "after") it"
                }
            }
            if Double(loose.count) > max(1, 0.1 * Double(chords.count)) { words.append((1.5, "\(loose.count) chords not together")) }
            let left = Dictionary(uniqueKeysWithValues: hands[1].map { ($0.at, $0) }), both = hands[0].compactMap { right in left[right.at].map { (right, $0) } }
            let apart = both.filter { abs($0.after - $1.after) > most }
            // One mistake counts once: for the hand that left its own even line, or else for the one that is farther from the beat.
            for (right, other) in apart {
                let offs = (abs(right.off ?? 0), abs(other.off ?? 0)), isRight = max(offs.0, offs.1) > most / 2 ? offs.0 >= offs.1 : abs(right.after) >= abs(other.after)
                blame(isRight ? right : other, (right.after < other.after) == isRight ? .early : .late, "by \(ms(right.after - other.after)) beside the other hand")
            }
            if Double(apart.count) > max(1, 0.1 * Double(both.count)) {
                let mean = apart.map { $0.after - $1.after }.reduce(0, +) / Double(apart.count)
                words.append((1.5, abs(mean) > most / 2 ? "\(mean > 0 ? "left" : "right") hand first by \(Int((abs(mean) * 1000).rounded())) ms" : "hands apart"))
            }
        }
        if limits.judgesLoudness {
            var loud = 0, soft = 0, weak = 0
            for onset in hands.joined() {
                guard let louder = onset.louder else { continue }
                let most = Double(limits.loudness)
                if onset.loudest.isAccented { if louder < most / 3 { blame(onset, .soft, "there is an accent"); weak += 1 } } else if abs(louder) > most, louder < 0 || !onset.strokes.contains(where: \.isMarked) {
                    blame(onset, louder > 0 ? .loud : .soft, "\(Int(abs(louder).rounded())) of 127 steps \(louder > 0 ? "above" : "below") its neighbours")
                    if louder > 1.6 * most { loud += 1 } else if louder < -1.6 * most { soft += 1 }
                }
            }
            for (count, name) in [(loud, "too loud"), (soft, "too soft")] where count > 0 { words.append((1.8, "\(count) note\(count == 1 ? "" : "s") \(name)")) }
            if weak > 1 { words.append((1, "\(weak) accents too weak")) }
        }
        isDoubtful = isDoubtful && words.count == 1
        problems = words.sorted { $0.weight > $1.weight }.map(\.text)
    }

    /// Each onset against a straight line through those around it: the median of the slopes, so that one that is off moves the line little.
    private static func measure(_ onsets: inout [Onset], _ asksLoudness: Bool) {
        let size = 2 * around + 1
        for index in onsets.indices {
            let first = max(0, min(index - around, onsets.count - size)), near = onsets[first..<min(onsets.count, first + size)]
            guard near.count > around else { return }
            if onsets[index].near <= slowest {
                let line = line(near.map { ($0.at, $0.after) })
                (onsets[index].line, onsets[index].off) = (line(onsets[index].at), onsets[index].after - line(onsets[index].at))
            }
            // Against the others only, without the accents; what is asked for is taken away first.
            let others = near.indices.filter { $0 != index && !onsets[$0].loudest.isAccented && !onsets[$0].strokes.contains(where: \.isMarked) }
            func louder(_ part: Double) -> Double {
                func own(_ onset: Onset) -> Double { Double(onset.loudest.velocity) - part * (onset.loudest.asked ?? 0) }
                return own(onsets[index]) - line(others.map { (onsets[$0].at, own(onsets[$0])) })(onsets[index].at)
            }
            if others.count >= around { onsets[index].louder = (asksLoudness ? [1] : [1, 0]).map(louder).min { abs($0) < abs($1) } }
        }
    }

    private static func line(_ points: [(x: Double, y: Double)]) -> (Double) -> Double {
        var slopes: [Double] = []
        for (index, a) in points.enumerated() { for b in points[(index + 1)...] where b.x != a.x { slopes.append((b.y - a.y) / (b.x - a.x)) } }
        let slope = slopes.isEmpty ? 0 : median(slopes), base = median(points.map { $0.y - slope * $0.x })
        return { base + slope * $0 }
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted(), half = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[half] : (sorted[half - 1] + sorted[half]) / 2
    }

    private static func ordinal(_ number: Int) -> String { "\(number)" + (number == 1 ? "st" : number == 2 ? "nd" : number == 3 ? "rd" : "th") }
}
