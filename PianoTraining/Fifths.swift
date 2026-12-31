import Foundation

/// A question on the circle of fifths, which stands on the page without its names (FifthsView.swift): twelve places, C at the top, a fifth up from each to the next one clockwise,
/// major keys outside and their relative minor ones inside. What is known by heart is asked place by place; what follows from it is one question in all keys.
struct Fifths {
    /// A key at its place; where six signs of one kind meet six of the other, it has two names.
    struct Field: Hashable {
        let place: Int, isMinor: Bool
        static let all = [false, true].flatMap { isMinor in (0..<12).map { Field(place: $0, isMinor: isMinor) } }

        init(place: Int, isMinor: Bool) { (self.place, self.isMinor) = ((place % 12 + 12) % 12, isMinor) }
        init(_ key: MusicKey) { self.init(place: key.sharps, isMinor: key.isMinor) }

        /// The one with fewer signs first.
        var keys: [MusicKey] { (-7...7).filter { ($0 - place) % 12 == 0 }.sorted { (abs($0), -$0) < (abs($1), -$1) }.map { MusicKey(rawValue: $0 + (isMinor ? 22 : 7)) } }
        var names: [String] { keys.map(\.name) }
        var `where`: String { (isMinor ? "minor" : "major") + " key, " + Fifths.where(place) }
        /// So many places from the top, on the nearer side.
        var steps: Int { min(place, 12 - place) }
    }

    enum Ask: String, CaseIterable {
        /// A place is circled: the tonic of its major key, of its minor one, of both.
        case major, minor, both
        /// One of the two is named, the other one is circled.
        case inner, outer
        /// So many sharps or flats: the major key, the minor key.
        case sharps, flats
        /// A key is named: how many signs it has; which of them its neighbour with fewer has not; where it stands.
        case count, last, find
        /// The next key in one direction and in the other; both neighbours with the minor keys of all three.
        case up, down, near
        /// The major key that has the signature of a minor one with the same tonic.
        case parallel
        /// All twelve, one after the other, in one direction and in the other.
        case round, back

        /// Asked for each place by itself.
        var isPlaced: Bool { [.major, .minor, .both, .inner, .outer].contains(self) }
    }

    let ask: Ask, key: MusicKey
    /// What the page names from the beginning.
    var given: [MusicKey] = []
    /// The field that each moment of the answer names.
    var asked: [Field] = []
    /// What else is named once the answer is there.
    var told: [Field] = []
    /// The signature that stands in the middle then.
    var signature: Int?
    /// The answer is tapped: a place of the circle.
    var isTapped = false

    /// What is circled when so many moments are right: a major key together with its own minor one, else the next one that is asked for.
    func rings(_ done: Int) -> [[Field]] {
        guard !isTapped, ask != .count, ask != .last, done < asked.count else { return [] }
        return ask == .both ? [Array(asked[done...])] : [[asked[done]]]
    }

    static func `where`(_ place: Int) -> String {
        let own = (place % 12 + 12) % 12, steps = min(own, 12 - own)
        return own == 0 ? "at the top" : own == 6 ? "at the bottom" : "\(steps) \(steps == 1 ? "step" : "steps") \(own < 6 ? "clockwise" : "counterclockwise")"
    }
    /// "3 flats", "1 sharp", "No signs".
    static func signs(_ sharps: Int) -> String { sharps == 0 ? "No sharps or flats" : "\(abs(sharps)) \(sharps > 0 ? "sharp" : "flat")\(abs(sharps) == 1 ? "" : "s")" }
}
