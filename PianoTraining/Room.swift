import Foundation

/// The keys that the keyboard in use has. A small one has buttons that move them by octaves: whether something lies on it is asked of the tones from which to which it goes, in whichever octave.
struct Room: Equatable, Hashable {
    let keys: Int

    /// All 88: nothing is left out, and each octave counts as it is written.
    static let whole = Room(keys: 88)
    var isWhole: Bool { keys >= 88 }

    /// The lowest key as such keyboards are built, before a button moves them: C3 up to 37 keys.
    private static let lows = [(25, 48), (44, 41), (49, 36), (64, 33), (73, 28), (85, 21)]
    var low: Int { Self.lows.last { $0.0 <= keys }?.1 ?? 48 }
    /// The keys, as they lie without the buttons.
    var range: ClosedRange<Int> { low...min(108, low + keys - 1) }

    /// All keys from the lowest to the highest one are there, in one of the octaves.
    func fits(_ lowest: Int, _ highest: Int) -> Bool { isWhole || ((lowest - low) % 12 + 12) % 12 + highest - lowest < keys }
    func fits(_ all: some Sequence<Int>) -> Bool {
        if isWhole { return true }
        var ends: (low: Int, high: Int)?
        for key in all { ends = (min(key, ends?.low ?? key), max(key, ends?.high ?? key)) }
        return ends.map { fits($0.low, $0.high) } ?? true
    }

    /// The places that its keys can have, the usual one first.
    var places: [ClosedRange<Int>] { [0, 1, -1, 2, -2, 3].map { low + 12 * $0 }.filter { $0 >= 21 && $0 + keys <= 109 }.map { $0...$0 + keys - 1 } }

    /// Whether each note keeps its own octave: not on so few keys that the buttons are a part of playing.
    func hasOctaves(_ all: some Sequence<Int>) -> Bool { isWhole || keys >= 49 && all.allSatisfy(range.contains) }
    /// The note itself, or in the nearest octave in which its key is there.
    func near(_ key: Int) -> Int {
        if isWhole || range.contains(key) { return key }
        return key < range.lowerBound ? key + 12 * ((range.lowerBound - key + 11) / 12) : key - 12 * ((key - range.upperBound + 11) / 12)
    }

    /// So many half steps the buttons have moved the keys of the keyboard in use, as far as its keys have told.
    @MainActor static var moved = 0
    /// A key was struck that would not be there: a button has moved them.
    @MainActor func hear(_ key: Int) {
        guard !isWhole else { return Self.moved = 0 }
        while key < range.lowerBound + Self.moved { Self.moved -= 12 }
        while key > range.upperBound + Self.moved { Self.moved += 12 }
    }
    /// So far, in octaves, something has to be moved to lie on the keys as they are now; none where it does not fit at all.
    @MainActor func lift(_ lowest: Int, _ highest: Int) -> Int {
        let (low, high) = (range.lowerBound + Self.moved, range.upperBound + Self.moved)
        return isWhole ? 0 : [0, -1, 1, -2, 2, -3, 3, -4, 4].map { 12 * $0 }.first { lowest + $0 >= low && highest + $0 <= high } ?? 0
    }
    /// Where any key counts, and the right hand's keys begin at this one: with a place for both hands on the keys as they are now.
    @MainActor func split(_ key: Int) -> Int {
        let own = (range.lowerBound + 5...range.upperBound - 5).contains(key) ? key : range.lowerBound + keys / 2
        return own + Self.moved
    }
}

extension Room {
    /// Whether an item can be played on these keys. Of what is drawn anew each time – a phrase, a voicing, bars of a piece – it is looked at when it comes.
    @MainActor func takes(_ item: String, of subject: Subject) -> Bool {
        if isWhole { return true }
        switch subject {
        case .technique: return Drill.split(item).map { Drill.lies($0.group, in: $0.key, on: self) } ?? true
        case .leads: return (Leads.split(item)?.way ?? LeadWay(rawValue: Leads.group(item))).map { $0.least <= keys } ?? true
        case .transposing: return Transposing.least(item) <= keys
        default: return true
        }
    }
}

/// What an exercise asks for goes farther than the keys that there are: it waits for a keyboard that has them.
struct Lacks: Error, CustomStringConvertible {
    let room: Room
    var description: String { "not on \(room.keys) keys" }
}

extension Settings {
    /// Of the keyboard in use.
    var room: Room { Room(keys: keyCount) }
}
