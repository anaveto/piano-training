import Foundation

/// The ticks between slow beats. They go along with what is written: each of them lies where a hand's own division of the beat has a note, or all notes of
/// the hand lie on ticks. Where the hands divide a beat differently only the parts of both together are such ticks, six for three against two; where these
/// would come too fast, the ticks go along with the hand that divides the beat as the metre does.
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
        let hands = hands.filter { $0 > 1 }
        guard !hands.isEmpty else { return best([isCompound ? 3 : 2]) ?? 1 }
        return best(hands) ?? hands.sorted { (isOther($0) ? 1 : 0, $0) < (isOther($1) ? 1 : 0, $1) }.lazy.compactMap { best([$0]) }.first ?? 1
    }

    /// The first of these numbers of parts that is not too slow.
    static func parts(_ seconds: Double, of all: [Int], _ settings: Settings) -> Int {
        guard settings.divides, seconds > 0, 60 / seconds < Double(settings.divideBelow) - 0.01 else { return 1 }
        let fitting = all.filter { Double($0) * 60 / seconds < Double(settings.divideMost) + 0.01 }
        return fitting.first { Double($0) * 60 / seconds > Double(settings.divideLeast) - 0.01 } ?? fitting.max() ?? 1
    }

    static func common(_ a: Int, _ b: Int) -> Int { b == 0 ? a : common(b, a % b) }
}

extension Passage {
    /// The ticks that sound after the beat at this one, before the next.
    func ticks(after at: Int, _ settings: Settings) -> [Int] {
        // Where the beat is left to the player, it is left altogether.
        if let own = tapping, own.isSparse, own.bends.contains(where: { at >= $0.start && at < $0.end }) { return [] }
        let beat = beat, seconds = (sounds(at + beat) - sounds(at)) * tick, isCompound = beat % 360 == 0
        guard Ticks.parts(seconds, [], isCompound: isCompound, settings) > 1 else { return [] }
        // Swung: the second note of the pair, or even thirds, in which it lies.
        if tapping?.bends.isEmpty != false, let all = swung.parts(from: at, to: at + beat) {
            let count = Ticks.parts(seconds, of: all, settings), begin = sounds(at)
            return (count == 2 ? [at + beat / 2] : (1..<count).map { Int(swung.written(begin + Double($0 * beat) / Double(count)).rounded()) }).filter { $0 < piece.ticks }
        }
        func number(_ tick: Int) -> Int { Int((Double(tick - piece.upbeat % beat) / Double(beat)).rounded(.down)) }
        // What each hand has of each beat, as the largest part that all of its notes and rests lie on.
        var parts: [Int: [Int: Int]] = [:]
        for (index, note) in piece.notes.enumerated() where note.end > note.start && note.touch != .grace && note.touch != .ornament && isPlayed(index) {
            let own = number(note.start), into = note.start - piece.upbeat % beat - own * beat
            if into > 0 { parts[own, default: [:]][note.staff] = Ticks.common(parts[own]?[note.staff] ?? beat, into) }
        }
        let all = parts.mapValues { $0.values.map { beat / $0 }.sorted() }
        // A beat with nothing in it, one of the count too, ticks as most of the others do.
        let usual = Dictionary(grouping: all.values) { $0 }.max { ($0.value.count, $1.key.count, $1.key.reduce(0, +)) < ($1.value.count, $0.key.count, $0.key.reduce(0, +)) }?.key
        let count = Ticks.parts(seconds, all[number(at)] ?? usual ?? [isCompound ? 3 : 2], isCompound: isCompound, settings)
        return (1..<count).map { at + $0 * beat / count }.filter { $0 < piece.ticks }
    }
}
