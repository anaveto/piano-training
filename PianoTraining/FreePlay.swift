import Foundation

/// What the page of free play shows of the keys: nothing is asked, judged or kept. Their sound goes its own way, before this (`Player.playKeys`).
struct FreePlay: Equatable {
    /// The keys that are held, and those that only the pedal holds, each with the time when it was struck.
    private var held: [Int: Double] = [:], pedalled: [Int: Double] = [:], hasPedal = false
    /// From the lowest up: what sounds. When all keys are up it stays to be read, until the next one.
    private(set) var shown: [Int] = []

    /// So many seconds lie between the first and the last finger that leaves a chord, mostly. In legato a key goes up sooner after the next one was struck: 0.16 s in nine of ten (the iPad's logs of December 2026).
    static let lift = 0.3
    /// Keys that were struck within so many seconds are one chord: in the same logs the next key of a chord came within 0.03 s, mostly, and the next note after 0.12 s.
    private static let together = 0.1
    /// Those of a piano. What the buttons of a small keyboard move beyond them has no sound on the iPad.
    private static let piano = 21...108

    /// Some keys may be down already when the page opens.
    init(held: Set<Int> = [], hasPedal: Bool = false) {
        (self.held, self.hasPedal) = (Dictionary(uniqueKeysWithValues: held.filter(Self.piano.contains).map { ($0, 0) }), hasPedal)
        rest()
    }

    private var sounding: [Int: Double] { held.merging(pedalled) { max($0, $1) } }

    mutating func key(_ key: Int, _ isStruck: Bool, at time: Double) {
        guard Self.piano.contains(key) else { return }
        if isStruck {
            held[key] = time
            return shown = sounding.keys.sorted()
        }
        guard let struck = held.removeValue(forKey: key) else { return }
        if hasPedal { pedalled[key] = struck } else { end(struck, at: time) }
    }

    mutating func pedal(_ isDown: Bool, at time: Double) {
        hasPedal = isDown
        guard !isDown, let struck = pedalled.values.max() else { return }
        pedalled = [:]
        end(struck, at: time)
    }

    /// What was struck then sounds no more. Where a later key has just taken its place, it goes at once; else it may be the first finger that leaves a chord, and `rest` tells.
    private mutating func end(_ struck: Double, at time: Double) {
        if let last = sounding.values.max(), last - struck > Self.together, time - last < Self.lift { rest() }
    }

    /// Nothing has moved for `lift` seconds: only what still sounds is shown, if anything does.
    mutating func rest() { if !sounding.isEmpty { shown = sounding.keys.sorted() } }

    /// The keyboard or the app has gone: no key that is down will tell its end.
    mutating func leave() { (held, pedalled, hasPedal) = ([:], [:], false) }

    /// Both staves, with room for all keys of a piano and for the signs of all black ones, five beside each other: they stand still, but where one staff holds its middle and an end of the piano at once.
    static let room = StaffLayout.Room(steps: 5...56, count: 1, chords: true, signs: 6)

    /// The chord that these keys are, if they are one.
    var chord: Chord? { Chord.named(shown) }
    /// The keys as they are written: in a chord as it has them, else with the fewest signs.
    var notes: [Written] {
        if let chord { return chord.written(Set(shown)) }
        let sharps = OwnChords.sharps(shown)
        return shown.map { let pitch = Sheet.Pitch(key: $0, sharps: sharps); return Written(step: pitch.step, alter: pitch.alter) }
    }
    /// Each name once, from the lowest up.
    var names: String { notes.map(Chord.name).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: "  ") }
}
