import Foundation

extension Piece {
    /// What the page asks for from a tick on: `unit` 8 for swung eighths, 16 for swung sixteenths, 0 for notes as they are written.
    /// Not every one is printed: a bar that is shorter than its metre, or one in 6/8, begins the pairs anew.
    struct Swing: Equatable {
        let tick: Int, unit: Int
        var isMark = true

        /// Two of them, in ticks.
        var pair: Int { unit == 0 ? 0 : 8 * Piece.quarter / unit }
        var name: String { unit == 0 ? "Straight" : unit == 16 ? "Swing 16ths" : "Swing" }

        /// The part of a pair that its first note has, by the pairs a minute. As jazz pianists play: two thirds up to 100, less and less above it.
        static func share(_ pairs: Double) -> Double { max(0.52, min(2 / 3, 0.67 - 0.15 * (pairs - 100) / 200)) }

        /// Up to so many pairs a minute, from so many off-beats on: the middle share under which they are even, not swung. So set that 1 in 20 of
        /// the stretches that jazz pianists played lies below it, and 1 in 20 of those that are played even above it; faster, no share tells them apart.
        private static let borders: [(pairs: Double, count: Int, share: Double)] = [(110, 8, 0.568), (120, 12, 0.565), (125, 16, 0.56), (140, 24, 0.565)]
        static func border(_ pairs: Double, of count: Int) -> Double? { borders.first(where: { pairs < $0.pairs + 0.5 && count >= $0.count })?.share }
        /// Under this share it is another rhythm, that of the second of three notes, which lies at a third: it does not count for the middle.
        static let least = 0.4
        /// Where pairs are slow, so much of one is right on either side: down to the share where even notes begin, and up to that which 1 in 20 of the pianists' off-beats goes beyond.
        static let room = 2 / 3 - 0.568
    }

    /// What holds at the end.
    var lastSwing: Int { swings.last { $0.isMark }?.unit ?? 0 }
}

/// How the pairs of a piece are played at a tempo.
struct Swung {
    /// From one tick on, two notes together last so many ticks, and the first one has this part of them; 0 where the notes are even. `origin`: where such a pair begins.
    struct Pairs { let from: Int, origin: Int, length: Int, share: Double }
    private(set) var pairs: [Pairs]
    /// Where pairs begin that hold shorter notes: these are played even, as they are written. In those with three notes the off-beat of the other hand comes with the last of them.
    private let even: Set<Int>, threes: Set<Int>

    /// `share`: the one that Rhythm and Technique ask for; else the page says where it is swung, and the tempo how much. `pace`: seconds of a tick. `times`: where notes begin and end.
    init(_ swings: [Piece.Swing], share: Double = 0.5, upbeat: Int, pace: Double, times: [Int]) {
        var pairs = share == 0.5 ? swings.map { own in
            Pairs(from: own.tick, origin: own.tick == 0 ? upbeat : own.tick, length: own.pair, share: Self.share(own.pair, pace))
        } : [Pairs(from: 0, origin: upbeat, length: Piece.quarter, share: share)]
        if let first = pairs.first, first.from > 0 { pairs.insert(Pairs(from: 0, origin: 0, length: 0, share: 0.5), at: 0) }
        self.pairs = pairs
        guard !pairs.isEmpty else {
            (even, threes) = ([], [])
            return
        }
        // A pair that a shorter bar cuts off is even, too.
        let cut = zip(pairs, pairs.dropFirst()).filter { $0.length > 0 && ($1.from - $0.origin) % $0.length != 0 }.map { $1.from - ($1.from - $0.origin) % $0.length }
        let inside = Set(times).compactMap { time -> (begin: Int, isThree: Bool)? in
            guard let own = pairs.last(where: { $0.from <= time }), own.length > 0, (time - own.origin) % (own.length / 2) != 0 else { return nil }
            let into = ((time - own.origin) % own.length + own.length) % own.length
            return (time - into, into % (own.length / 3) == 0)
        }
        even = Set(inside.filter { !$0.isThree }.map(\.begin) + cut)
        threes = Set(inside.map(\.begin)).subtracting(even)
    }

    /// By the tempo; a half where there are no pairs.
    private static func share(_ length: Int, _ pace: Double) -> Double { length == 0 ? 0.5 : Piece.Swing.share(60 / (Double(length) * pace)) }
    /// The same page at another tempo.
    func at(_ pace: Double) -> Swung {
        var own = self
        own.pairs = pairs.map { Pairs(from: $0.from, origin: $0.origin, length: $0.length, share: Self.share($0.length, pace)) }
        return own
    }

    /// The pair that a moment lies in, and where its parts sound; nothing where the notes are even.
    private func pair(at tick: Double) -> (begin: Int, own: Pairs, places: [(written: Double, sounding: Double)])? {
        guard let own = pairs.last(where: { Double($0.from) <= tick }) ?? pairs.first, own.length > 0 else { return nil }
        let begin = own.origin + own.length * Int(((tick - Double(own.origin)) / Double(own.length)).rounded(.down))
        if even.contains(begin) { return nil }
        // Just before the third of three notes, so that the times keep their order.
        return (begin, own, threes.contains(begin) ? [(0, 0), (1 / 3.0, 1 / 3.0), (0.5, 0.6665), (2 / 3.0, 2 / 3.0), (1, 1)] : [(0, 0), (0.5, own.share), (1, 1)])
    }

    /// Where a tick sounds: the second note of a pair comes later, and what lies between moves along.
    func sounds(_ tick: Double) -> Double {
        guard let (begin, own, places) = pair(at: tick) else { return tick }
        let part = (tick - Double(begin)) / Double(own.length), next = places.firstIndex { part < $0.written } ?? places.count - 1, (a, b) = (places[next - 1], places[next])
        return Double(begin) + (a.sounding + (part - a.written) * (b.sounding - a.sounding) / (b.written - a.written)) * Double(own.length)
    }

    /// The tick that sounds at that one.
    func written(_ now: Double) -> Double {
        guard let (begin, own, places) = pair(at: now) else { return now }
        let part = (now - Double(begin)) / Double(own.length), next = places.firstIndex { part < $0.sounding } ?? places.count - 1, (a, b) = (places[next - 1], places[next])
        return Double(begin) + (a.written + (part - a.sounding) * (b.written - a.written) / (b.sounding - a.sounding)) * Double(own.length)
    }

    /// The pairs where this is the first note of one, or the second one, with nothing between them in either hand.
    func place(_ tick: Int) -> (own: Pairs, isOffBeat: Bool)? {
        guard let (begin, own, places) = pair(at: Double(tick)), places.count == 3, tick == begin || 2 * (tick - begin) == own.length else { return nil }
        return (own, tick != begin)
    }
    /// The pair of a note that is the second one of it and swung, with the share that it has there.
    func offBeat(_ tick: Int) -> Pairs? {
        guard let (begin, own, places) = pair(at: Double(tick)), 2 * (tick - begin) == own.length, let share = places.first(where: { $0.written == 0.5 })?.sounding else { return nil }
        return Pairs(from: own.from, origin: own.origin, length: own.length, share: share)
    }
    func isOffBeat(_ tick: Int) -> Bool { offBeat(tick) != nil }

    /// In how many parts a beat of swung pairs can tick: at each second note or where its pairs begin, or in thirds of them, where that note lies, too. Nothing for another beat.
    func parts(from at: Int, to end: Int) -> [Int]? {
        guard let own = pair(at: Double(at))?.own, abs(own.share - 2 / 3) < 0.02, (end - at) % own.length == 0 else { return nil }
        let pairs = stride(from: at, to: end, by: own.length).map { pair(at: Double($0)) }, count = pairs.count
        guard zip(pairs, stride(from: at, to: end, by: own.length)).allSatisfy({ $0?.begin == $1 && $0?.own.length == own.length }) else { return nil }
        return (count > 1 ? [count] : pairs[0]!.places.count == 3 ? [2] : []) + [3, 6, 12, 24].map { $0 * count }.filter { $0 <= 24 }
    }

    /// It begins as the other one ends.
    func goesOn(from last: Swung) -> Bool { (pairs.first?.length ?? 0, pairs.first?.share ?? 0.5) == (last.pairs.last?.length ?? 0, last.pairs.last?.share ?? 0.5) }
}

extension Music {
    /// "either" in its place: even on the page, and as right when it is swung.
    static func isEither(_ root: Node) -> Bool { root.attributes["swing"] == "either" }
    /// Where an extract is swung (tools/sight-reading/swing.py): "0:8 1920:0".
    static func swings(_ root: Node) -> [Piece.Swing] {
        (root.attributes["swing"] ?? "").split(separator: " ").compactMap { word in
            let own = word.split(separator: ":").compactMap { Int($0) }
            return own.count == 2 ? Piece.Swing(tick: own[0], unit: own[1]) : nil
        }
    }
}

extension Sheet {
    /// What the words over the staves say of swing; those of the playback alone are not on the page.
    static func swing(_ direction: Node) -> Int? {
        let words = direction.every("words").map(\.text).joined(separator: " ").lowercased(), sound = direction.every("swing").first
        func has(_ all: String...) -> Bool { all.contains { words.contains($0) } }
        if has("no swing", "not swung", "straight", "even 8") || sound?.first("straight") != nil { return 0 }
        guard has("swing", "swung", "shuffle") else { return nil }
        return has("16", "sixteenth", "double") || sound?.text("swing-type") == "16th" ? 16 : 8
    }

    func swing(at bar: Int) -> Int { bars[...bar].last { $0.swing != nil }?.swing ?? 0 }

    /// The same by ticks. Eighths are swung only where two of them are a beat.
    var swings: [Piece.Swing] {
        var out: [Piece.Swing] = [], asked = 0, unit = 4, from = 0
        for (bar, begin) in zip(bars.indices, begins) {
            let own = bars[bar].swing ?? asked
            unit = bars[bar].time?.unit ?? unit
            let next = Piece.Swing(tick: begin, unit: own == 8 && unit >= 8 ? 0 : own, isMark: own != asked)
            if next.isMark || next.unit != out.last?.unit ?? 0 || next.pair > 0 && (begin - from) % next.pair != 0 { (out, from) = (out + [next], begin) }
            asked = own
        }
        return out
    }

    func swung(tempo: Int) -> Swung {
        let swings = swings, first = ticks(of: 0)
        let times = swings.isEmpty ? [] : zip(bars.indices, begins).flatMap { bar, begin in bars[bar].voices.flatMap { Self.starts($0.events, bar: ticks(of: bar)) }.map { $0 + begin } }
        return Swung(swings, upbeat: first < time(at: 0).ticks ? first : 0, pace: 1 / (8 * Double(tempo)), times: times)
    }
}
