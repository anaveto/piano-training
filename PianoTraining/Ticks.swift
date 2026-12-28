import Foundation

/// The ticks between slow beats. They go along with what is written: each of them lies where a hand's own division of the beat has a note, or all notes of
/// the hand lie on ticks. Where the hands divide a beat differently only the parts of both together are such ticks, six for three against two; where these
/// would come too fast, the ticks go along with the hand that divides the beat as the metre does. A slow beat never stays empty: where every division is too
/// fast, as seven to a beat, the slowest of them ticks.
enum Ticks {
    /// In how many parts a beat of so many seconds ticks. `hands`: in how many parts each hand divides it.
    static func parts(_ seconds: Double, _ hands: [Int], isCompound: Bool = false, _ settings: Settings) -> Int {
        guard settings.divides, seconds > 0, 60 / seconds < Double(settings.divideBelow) - 0.01 else { return 1 }
        func speed(_ parts: Int) -> Double { Double(parts) * 60 / seconds }
        func isOther(_ parts: Int) -> Bool { parts % (isCompound ? 3 : 2) != 0 }
        func best(_ hands: [Int]) -> Int? {
            let both = hands.reduce(0, common), all = hands.reduce(1) { $0 * $1 / common($0, $1) }
            let own = (1...both).filter { both % $0 == 0 }.sorted { (isCompound && isOther($0) ? 1 : 0, $0) < (isCompound && isOther($1) ? 1 : 0, $1) }
            let fitting = (own + [1, 2, 4, 8, 16].map { all * $0 }).filter { $0 > 1 && speed($0) < Double(settings.divideMost) + 0.01 }
            return fitting.first { speed($0) > Double(settings.divideLeast) - 0.01 } ?? fitting.max()
        }
        let played = hands.filter { $0 > 1 }, hands = played.isEmpty ? [isCompound ? 3 : 2] : played
        return best(hands) ?? hands.sorted { (isOther($0) ? 1 : 0, $0) < (isOther($1) ? 1 : 0, $1) }.lazy.compactMap { best([$0]) }.first
            ?? hands.map { hand in (2...hand).first { hand % $0 == 0 }! }.min()!
    }

    /// The first of these numbers of parts that is not too slow.
    static func parts(_ seconds: Double, of all: [Int], _ settings: Settings) -> Int {
        guard settings.divides, seconds > 0, 60 / seconds < Double(settings.divideBelow) - 0.01 else { return 1 }
        let fitting = all.filter { Double($0) * 60 / seconds < Double(settings.divideMost) + 0.01 }
        return fitting.first { Double($0) * 60 / seconds > Double(settings.divideLeast) - 0.01 } ?? fitting.max() ?? all.filter { $0 > 1 }.min() ?? 1
    }

    /// In how many parts a hand divides a beat whose notes and rests begin at these ticks after it. The times of seven or nine to a beat are rounded.
    static func parts(_ starts: Set<Int>, of beat: Int) -> Int {
        let exact = beat / starts.reduce(beat, common)
        guard exact > 32 else { return exact }
        return (7...32).first { parts in beat % parts != 0 && starts.allSatisfy { abs($0 * parts - Int((Double($0 * parts) / Double(beat)).rounded()) * beat) <= parts } } ?? exact
    }

    /// Where they sound after a beat that lasts so many seconds.
    static func places(_ beat: Beats.Beat, _ seconds: Double, _ hands: [Int]?, _ settings: Settings) -> [Int] {
        func places(_ count: Int) -> [Int] { (1..<count).map { beat.tick + $0 * beat.length / count } }
        // Beats that are not as long as each other are told by the notes that they are made of.
        if settings.divides, let part = beat.part, part < beat.length, beat.length % part == 0 {
            let count = beat.length / part, each = seconds / Double(count)
            if 60 / each < Double(settings.divideMost) + 0.01 { return places(count * parts(each, [], settings)) }
        }
        return places(parts(seconds, hands ?? [beat.isCompound ? 3 : 2], isCompound: beat.isCompound, settings))
    }

    static func common(_ a: Int, _ b: Int) -> Int { b == 0 ? a : common(b, a % b) }
}

/// Where the metronome beats in a piece, bar by bar as each is counted. The beats below 0 are those before the music: as if its first bar went on backwards.
struct Beats {
    /// `part`: what the beats of its bar and of the bars beside it have in common, where they are not all as long.
    struct Beat {
        let tick: Int, length: Int, isStrong: Bool, part: Int?
        var isCompound: Bool { 2880 % length == 0 && 1920 % length != 0 }
    }
    private var all: [Beat] = []
    private let metre: Metre, zero: Int, end: Int
    /// The shortest beat, and how many there are in the first bar.
    let shortest: Int, count: Int

    /// Bar after bar of one metre, without an end.
    init(_ metre: Metre) { (self.metre, zero, end, shortest, count) = (metre, 0, .max, metre.lengths.min()!, metre.lengths.count) }

    init(_ piece: Piece) {
        let bars = piece.counted.isEmpty ? ([0] + stride(from: piece.upbeat > 0 ? piece.upbeat : piece.bar, to: piece.ticks, by: piece.bar)).map { ($0, piece.metre) } : piece.counted
        (metre, end) = (bars[0].1, piece.ticks)
        // An upbeat is the end of a bar.
        zero = piece.upbeat > 0 ? piece.upbeat - metre.ticks : 0
        (shortest, count) = (metre.lengths.min()!, metre.lengths.count)
        for (index, bar) in bars.enumerated() {
            let next = index + 1 < bars.count ? bars[index + 1].0 : end, part = Self.part(bars[max(0, index - 1)...min(index + 1, bars.count - 1)].map(\.1))
            var tick = index == 0 ? zero : bar.0
            while tick < next {
                for beat in bar.1.lengths {
                    if tick >= bar.0, tick < next { all.append(Beat(tick: tick, length: next < end ? min(beat, next - tick) : beat, isStrong: bar.1.strong.contains((tick - (index == 0 ? zero : bar.0)) % bar.1.ticks), part: part)) }
                    tick += beat
                }
            }
        }
    }

    private static func part(_ metres: [Metre]) -> Int? {
        let lengths = Set(metres.flatMap(\.lengths))
        return lengths.count > 1 ? lengths.reduce(0, Ticks.common) : nil
    }

    subscript(number: Int) -> Beat {
        if number >= 0, !all.isEmpty { return number < all.count ? all[number] : Beat(tick: end, length: shortest, isStrong: false, part: nil) }
        let lengths = metre.lengths, starts = lengths.indices.map { lengths[..<$0].reduce(0, +) }
        let place = (starts.firstIndex(of: (all.first?.tick ?? 0) - zero) ?? count) + number, bar = Int((Double(place) / Double(count)).rounded(.down)), own = place - bar * count
        return Beat(tick: zero + bar * metre.ticks + starts[own], length: lengths[own], isStrong: metre.strong.contains(starts[own]), part: all.first?.part ?? Self.part([metre]))
    }

    /// How long so many beats are that come before another one, in ticks.
    func span(_ count: Int, before number: Int = 0) -> Int { self[number].tick - self[number - count].tick }

    /// The beat that has begun at a tick.
    func number(at tick: Double) -> Int {
        guard let first = all.first, tick >= Double(first.tick) else { return (1...).lazy.map { -$0 }.first { Double(self[$0].tick) <= tick }! }
        var (low, high) = (0, all.count)
        while high - low > 1 { let middle = (low + high) / 2; if Double(all[middle].tick) <= tick { low = middle } else { high = middle } }
        return low
    }
}

/// The quarters of a piece, or the dotted ones of 6/8 and the like, counted from the beginning of each bar by its own metre.
struct Pulses {
    private var bars: [(from: Int, begin: Int, length: Int, first: Int)] = []

    init(_ piece: Piece) {
        let begins = piece.begins
        var first = 0
        for (number, (from, end)) in zip(begins, begins.dropFirst()).enumerated() {
            let metre = piece.bar(at: from).metre, length = Piece.isCompound(metre.beats, metre.unit) ? 12 * Piece.quarter / metre.unit : Piece.quarter, isUpbeat = number == 0 && piece.upbeat > 0
            // The beats of an upbeat are those before the first bar line.
            bars.append((from, isUpbeat ? piece.upbeat : from, length, first))
            if !isUpbeat { first += (end - from + length - 1) / length }
        }
    }

    /// The beat in which a tick lies.
    subscript(tick: Int) -> (number: Int, start: Int, length: Int) {
        var (low, high) = (0, bars.count)
        while high - low > 1 { let middle = (low + high) / 2; if bars[middle].from <= tick { low = middle } else { high = middle } }
        let bar = bars[low], own = Int((Double(tick - bar.begin) / Double(bar.length)).rounded(.down))
        return (bar.first + own, bar.begin + own * bar.length, bar.length)
    }
}

extension Passage {
    /// The ticks that sound after a beat, before the next.
    func ticks(after number: Int, _ settings: Settings) -> [Int] {
        let own = beats[number], at = own.tick
        // Where the beat is left to the player, it is left altogether.
        if let own = tapping, own.isSparse, own.bends.contains(where: { at >= $0.start && at < $0.end }) { return [] }
        let beat = own.length, seconds = (sounds(at + beat) - sounds(at)) * tick
        guard Ticks.parts(seconds, [], isCompound: own.isCompound, settings) > 1 else { return Ticks.places(own, seconds, nil, settings).filter { $0 < piece.ticks } }
        // Swung: the second note of the pair, or even thirds, in which it lies.
        if tapping?.bends.isEmpty != false, let all = swung.parts(from: at, to: at + beat) {
            let count = Ticks.parts(seconds, of: all, settings), begin = sounds(at)
            return (count == 2 ? [at + beat / 2] : (1..<count).map { Int(swung.written(begin + Double($0 * beat) / Double(count)).rounded()) }).filter { $0 < piece.ticks }
        }
        // Even or swung: sixths have both places, and pull to neither. Below 60 beats a minute they are up to a fifth faster than the usual limit: halves would
        // ask for even notes, thirds for swung ones.
        if isEither, beat == Piece.quarter, 6 * 60 / seconds < 1.2 * Double(settings.divideMost) + 0.01 {
            let count = 6 * 60 / seconds > Double(settings.divideLeast) - 0.01 ? 6 : 12
            return (1..<count).map { at + $0 * beat / count }.filter { $0 < piece.ticks }
        }
        // Where the notes and rests of each hand begin in each beat as long as this one.
        var starts: [Int: [Int: Set<Int>]] = [:]
        for (index, note) in piece.notes.enumerated() where note.end > note.start && note.touch != .grace && note.touch != .ornament && isPlayed(index) {
            let own = beats.number(at: Double(note.start)), into = note.start - beats[own].tick
            if into > 0, beats[own].length == beat { starts[own, default: [:]][note.staff, default: []].insert(into) }
        }
        let all = starts.mapValues { $0.values.map { Ticks.parts($0, of: beat) }.sorted() }
        // A beat with nothing in it, one of the count too, ticks as most of the others do.
        let usual = Dictionary(grouping: all.values) { $0 }.max { ($0.value.count, $1.key.count, $1.key.reduce(0, +)) < ($1.value.count, $0.key.count, $0.key.reduce(0, +)) }?.key
        return Ticks.places(own, seconds, all[number] ?? usual, settings).filter { $0 < piece.ticks }
    }
}

extension Settings {
    /// The beats counted between two exercises, by their key signatures. For none a bar or more, three beats at least, where the music does not go on: what
    /// changes is heard before it is played.
    func beats(isSame: Bool, bar: Int) -> Int {
        let own = isSame ? gapSame : gap
        return own == 0 ? (3 + bar - 1) / bar * bar : own
    }
}
