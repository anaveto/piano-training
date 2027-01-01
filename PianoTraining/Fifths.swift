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
        /// "B major or C♭ major".
        var full: String { keys.map(\.full).joined(separator: " or ") }
        var `where`: String { (isMinor ? "minor" : "major") + " key, " + Fifths.where(place) }
        /// So many places from the top, on the nearer side.
        var steps: Int { min(place, 12 - place) }
    }

    enum Ask: String, CaseIterable {
        /// A place is circled: the tonic of its major key, of its minor one, of both.
        case major, minor, both
        /// One of the two is named, the other one is circled.
        case inner, outer
        /// So many sharps or flats: the major key, or the minor one.
        case number
        /// A key is named: how many signs it has; which of them its neighbour with fewer has not; where it stands.
        case count, last, find
        /// The next key in one direction and in the other; both neighbours, and the keys of the other mode at all three places.
        case up, down, near
        /// The major key that has the signature of the minor one with the same tonic; a key's other name.
        case parallel, other
        /// All twelve, one after the other, in one direction and in the other.
        case round, back

        /// Asked for each place by itself.
        var isPlaced: Bool { [.major, .minor, .both, .inner, .outer].contains(self) }
        /// A number, a place or a second name is no key of the piano.
        var isTapped: Bool { [.count, .find, .other].contains(self) }
        /// A ring stands where the key is that is asked for. Elsewhere it would tell what the words ask.
        var isCircled: Bool { isPlaced || [.up, .down, .near, .round, .back].contains(self) }
    }

    let ask: Ask
    /// What the page names from the beginning.
    var given: [MusicKey] = []
    /// The field that each moment of the answer names.
    var asked: [Field] = []
    /// What else is named once the answer is there.
    var told: [Field] = []
    /// The signature that stands in the middle then.
    var signature: Int?

    /// What is circled when so many moments are right: a major key together with its own minor one, else the next one that is asked for.
    func rings(_ done: Int) -> [[Field]] {
        guard ask.isCircled, done < asked.count else { return [] }
        return ask == .both ? [Array(asked[done...])] : [[asked[done]]]
    }

    /// The keys that were found with so many moments right; once the answer stands there, all that are asked for.
    func shown(_ done: Int, _ isOpen: Bool) -> [Field] { isOpen ? asked : Array(asked.prefix(done)) }
    /// What stands at a place: nothing before the answer, unless the question itself names it.
    func names(_ field: Field, _ done: Int, _ isOpen: Bool) -> [String] {
        shown(done, isOpen).contains(field) || isOpen && told.contains(field) ? field.names : given.filter { Field($0) == field }.map(\.name)
    }
    /// What the page shows, in words.
    func words(_ done: Int, _ isOpen: Bool) -> String {
        let circled = isOpen ? [] : rings(done).joined().map(\.where), named = Field.all.filter { !names($0, done, isOpen).isEmpty }.map { "\($0.where): \(names($0, done, isOpen).joined(separator: " or "))" }
        return ((circled.isEmpty ? [] : ["Circled: " + circled.joined(separator: " and ")]) + (named.isEmpty ? ["No names"] : named)).joined(separator: ". ")
    }

    static func `where`(_ place: Int) -> String {
        let own = (place % 12 + 12) % 12, steps = min(own, 12 - own)
        return own == 0 ? "at the top" : own == 6 ? "at the bottom" : "\(steps) \(steps == 1 ? "step" : "steps") \(own < 6 ? "clockwise" : "counterclockwise")"
    }
    /// "3 flats", "1 sharp", "no sharps or flats".
    static func signs(_ sharps: Int, begins: Bool = false) -> String { sharps == 0 ? "\(begins ? "No" : "no") sharps or flats" : "\(abs(sharps)) \(sharps > 0 ? "sharp" : "flat")\(abs(sharps) == 1 ? "" : "s")" }
    /// "3♭", "1♯", "0": as an answer that is tapped, whole in the narrowest window with the largest text.
    static func short(_ sharps: Int) -> String { sharps == 0 ? "0" : "\(abs(sharps))\(sharps > 0 ? "♯" : "♭")" }
    /// A place that is tapped, as a key.
    static func key(_ place: Int) -> Int { 60 + 7 * place % 12 }
}

/// What is asked, in which keys and in which order.
extension Fifths {
    /// "major:3": the place whose major key is asked for; "up": the rule, in whichever key.
    static func parts(_ item: String) -> (ask: Ask, place: Int)? {
        let parts = Quiz.rest(item).split(separator: ":").map(String.init)
        guard Quiz.kind(item) == .circle, let ask = parts.first.flatMap(Ask.init), ask.isPlaced == (parts.count == 2), let place = parts.count == 2 ? Int(parts[1]) : 0, 0..<12 ~= place else { return nil }
        return (ask, place)
    }

    /// Few signs first, sharps and flats in turns, major before minor, what is circled before what is named; a rule once the places that it goes by have been asked for.
    static let items: [String] = {
        let places = [0, 1, 11, 2, 10, 3, 9, 4, 8, 5, 7, 6].map { Field(place: $0, isMinor: false) }
        let placed: [(Ask, Double)] = [(.major, 0), (.minor, 1.5), (.inner, 2.5), (.outer, 2.6), (.both, 3.5)]
        let rules: [(Ask, Double)] = [(.up, 2.1), (.down, 2.2), (.number, 3.1), (.count, 3.2), (.find, 3.3), (.last, 4.1), (.round, 7), (.back, 7.5), (.near, 8), (.parallel, 9), (.other, 9.5)]
        let all = placed.flatMap { ask, level in places.map { (level + Double($0.steps), "circle:\(ask):\($0.place)") } } + rules.map { ($0.1, "circle:\($0.0)") }
        return all.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.map(\.element.1)
    }()

    /// The other questions of Theory with these among them, one after every two, as soon as the first signatures have been asked for.
    static func among(_ others: [String]) -> [String] {
        let start = others.lastIndex { ["signature:tonic7", "signature:tonic6", "signature:tonic8"].contains($0) }.map { $0 + 1 } ?? 0
        var out = Array(others[..<start]), rest = items[...]
        for (number, item) in others[start...].enumerated() { out += [item] + (number % 2 == 1 ? rest.popFirst().map { [$0] } ?? [] : []) }
        return out + rest
    }

    /// Of a circled place the keys that stand there, of a rule all that it holds for.
    static func keys(_ item: String) -> [MusicKey] {
        guard let (ask, place) = parts(item) else { return [] }
        let all = (0..<30).map(MusicKey.init)
        return switch ask {
        case .major, .both, .inner: Field(place: place, isMinor: false).keys
        case .minor, .outer: Field(place: place, isMinor: true).keys
        case .number, .count, .find: all
        case .last: all.filter { $0.sharps != 0 }
        case .up: all.filter { $0.sharps < 7 }
        case .down: all.filter { $0.sharps > -7 }
        case .near: all.filter { abs($0.sharps) < 7 }
        // The minor key has three flats more, and no more than seven.
        case .parallel: all.filter { !$0.isMinor && $0.sharps >= -4 }
        case .other: all.filter { abs($0.sharps) >= 5 }
        // By their usual names.
        case .round, .back: all.filter { -5...6 ~= $0.sharps }
        }
    }

    static func name(_ item: String) -> String? {
        guard let (ask, place) = parts(item) else { return nil }
        let major = Field(place: place, isMinor: false), minor = Field(place: place, isMinor: true)
        func short(_ field: Field) -> String { field.keys.map { String($0.full.prefix { $0 != " " }) }.joined(separator: " or ") + (field.isMinor ? " minor" : " major") }
        let what = switch ask {
        case .major: short(major)
        case .minor: short(minor)
        case .both: "\(short(major)) and \(short(minor))"
        case .inner: "\(short(major)) to its relative minor"
        case .outer: "\(short(minor)) to its relative major"
        case .number: "the key with so many sharps or flats"
        case .count: "how many sharps or flats a key has"
        case .last: "the sharp or flat that a key adds"
        case .find: "the place of a key"
        case .up: "a fifth above"
        case .down: "a fifth below"
        case .near: "the five nearest keys"
        case .parallel: "from major to the minor key with the same tonic"
        case .other: "the other name of a key"
        case .round: "all twelve keys clockwise"
        case .back: "all twelve keys counterclockwise"
        }
        return "Circle: " + what
    }

    /// Why the answer is what it is.
    static func explained(_ item: String) -> String? {
        guard let (ask, place) = parts(item) else { return nil }
        let major = Field(place: place, isMinor: false), minor = Field(place: place, isMinor: true)
        /// "E♭ major and C minor: 3 flats".
        let pairs = zip(major.keys, minor.keys).map { "\($0.full) and \($1.full): \(signs($0.sharps))" }.joined(separator: "; ")
        return switch ask {
        case .major: "C is at the top. Each step clockwise is a fifth up and one sharp more, each step counterclockwise a fifth down and one flat more. Here: \(major.keys.map { "\($0.full), \(signs($0.sharps))" }.joined(separator: "; "))."
        case .minor, .both: "The minor key stands inside the major key with the same signature, and its tonic is three half steps lower. \(pairs)."
        case .inner: "The relative minor has the same signature, and its tonic is three half steps lower. \(pairs)."
        case .outer: "The relative major has the same signature, and its tonic is three half steps higher. \(pairs)."
        case .number: "Go so many steps from C at the top: clockwise for sharps, counterclockwise for flats. 3 sharps are G, D, A: A major. The minor key is inside it, three half steps lower."
        case .count: "Its steps from the top: clockwise each one is a sharp more, counterclockwise a flat more. D is two steps clockwise: 2 sharps. A minor key has the signs of its relative major."
        case .last: "All other signs stay. Clockwise the new sharp is the 7 of the major key: C♯ in D major. Counterclockwise the new flat is its 4: E♭ in B♭ major. A minor key has the signs of its relative major."
        case .find: "Clockwise from C: G D A E B F♯, one sharp more each. Counterclockwise: F B♭ E♭ A♭ D♭ G♭, one flat more each. A minor key stands inside its relative major."
        case .up: "The next place clockwise, seven half steps up: one sharp more or one flat less. From C: G D A E B F♯ D♭ A♭ E♭ B♭ F, and C again."
        case .down: "The next place counterclockwise, seven half steps down or five up: one flat more or one sharp less. From C: F B♭ E♭ A♭ D♭ G♭ B E A D G, and C again."
        case .near: "The next places on both sides, and the relative keys of all three: none has more than one sharp or flat more or less. In a major key they are also the chords ii, iii, IV, V and vi."
        case .parallel: "With the same tonic, minor has three flats more or three sharps less: three steps counterclockwise. A major has 3 sharps, A minor none, as C major."
        case .other: "At the bottom sharps and flats meet: B and C♭, F♯ and G♭, C♯ and D♭ are the same keys of the piano, and so are their minor keys. The signs of both names make twelve: 5 sharps or 7 flats."
        case .round: "Each key is a fifth above the one before. From C: G D A E B F♯ D♭ A♭ E♭ B♭ F, and C again."
        case .back: "Each key is a fifth below the one before. From C: F B♭ E♭ A♭ D♭ G♭ B E A D G, and C again. The word BEAD is in it twice, first with flats, then without."
        }
    }
}

extension Question {
    /// Of the circle of fifths. In any octave: what is asked for is a key, not a note at its height.
    mutating func encircle() -> Bool {
        guard let (ask, _) = Fifths.parts(item), Fifths.keys(item).contains(key) else { return false }
        let mode = key.isMinor ? "minor" : "major", other = key.isMinor ? "major" : "minor", way = key.sharps > 0 ? 1 : -1
        /// The same mode, so many places further.
        func beside(_ steps: Int, _ from: MusicKey) -> MusicKey { MusicKey(rawValue: from.rawValue + steps) }
        func all(_ keys: [MusicKey]) -> String { keys.map(\.full).joined(separator: ", ") }
        /// The right answer among four others, in their order.
        func choose<Value: Equatable>(_ right: Value, _ others: [Value], _ isBefore: (Value, Value) -> Bool, _ text: (Value) -> String) {
            let own = (others.shuffled().prefix(4) + [right]).sorted(by: isBefore)
            (choices, answer) = (own.map(text), [[Written(key: Question.keys[own.firstIndex(of: right)!])]])
        }
        var circle = Fifths(ask: ask), keys = [key]
        isAfloat = true
        switch ask {
        case .major, .minor:
            (asks, says) = ("A place is circled: play the tonic of its \(mode) key", Fifths.Field(key).full)
        case .both:
            keys = [key, key.relative]
            (asks, says) = ("A place is circled: play its major and its minor tonic", keys.map { Fifths.Field($0).full }.joined(separator: ", "))
        case .inner, .outer:
            keys = [key.relative]
            (circle.given, circle.told) = ([key], [.init(key)])
            (asks, says) = ("\(key.full): play the tonic of its relative \(other)", key.relative.full)
        case .number:
            (asks, says) = ("\(Fifths.signs(key.sharps, begins: true)): play the tonic of the \(mode) key", key.full)
        case .count:
            let near = Set([key.sharps - 2, key.sharps - 1, key.sharps + 1, key.sharps + 2, -key.sharps, 1 - key.sharps, -1 - key.sharps]).filter { $0 != key.sharps && abs($0) <= 7 }
            choose(key.sharps, near.sorted(), <, Fifths.short)
            (asks, says) = ("How many sharps or flats has \(key.full)?", "\(key.full): \(Fifths.signs(key.sharps))")
        case .last:
            // F C G D A E B, and backwards.
            let order = [3, 0, 4, 1, 5, 2, 6], letter = key.sharps > 0 ? order[key.sharps - 1] : order[7 + key.sharps], before = beside(-way, key)
            answer = [[Written(step: 28 + letter, alter: way)]]
            (circle.given, circle.told) = ([before, key], [.init(key)])
            (asks, says) = ("\(key.full) adds one \(way > 0 ? "sharp" : "flat") to \(before.full): play it", Chord.name(answer[0][0]))
            keys = []
        case .find:
            answer = [[Written(key: Fifths.key(Fifths.Field(key).place))]]
            (asks, says) = ("Where does \(key.full) stand?", "\(key.full), \(Fifths.where(key.sharps))")
        case .up, .down:
            keys = [beside(ask == .up ? 1 : -1, key)]
            circle.given = [key]
            (asks, says) = ("Play the tonic a fifth \(ask == .up ? "above" : "below") \(key.full)", keys[0].full)
        case .near:
            keys = [beside(-1, key), beside(1, key), key.relative, beside(-1, key.relative), beside(1, key.relative)]
            circle.given = [key]
            (asks, says) = ("Play each circled tonic: the keys near \(key.full)", all(keys))
        case .parallel:
            keys = [beside(-3, key)]
            (circle.given, circle.told) = ([key], [.init(keys[0].relative)])
            let tonic = String(key.full.prefix { $0 != " " })
            (asks, says) = ("\(key.full) becomes minor: play its relative major", "\(tonic) minor, as \(keys[0].full): \(Fifths.signs(keys[0].sharps))")
        case .other:
            let second = beside(-12 * way, key), others = Fifths.keys("circle:number").filter { $0.isMinor == key.isMinor && abs($0.sharps) >= 3 && Fifths.Field($0) != Fifths.Field(key) }
            choose(second, others, { $0.full < $1.full }) { String($0.full.prefix { $0 != " " }) }
            (asks, says) = ("What is the other name of \(key.full)?", "\(key.full) and \(second.full): the same keys of the piano")
            circle.signature = second.sharps
        case .round, .back:
            keys = (0..<12).map { MusicKey(rawValue: ((key.sharps + (ask == .round ? $0 : -$0) + 5 + 12) % 12) - 5 + (key.isMinor ? 22 : 7)) }
            circle.given = [key]
            (asks, says) = ("Play all \(mode) tonics from \(key.full.prefix { $0 != " " }), \(ask == .round ? "clockwise" : "counterclockwise")", keys.map { String($0.full.prefix { $0 != " " }) }.joined(separator: " "))
        }
        circle.asked = keys.map { Fifths.Field($0) }
        // Of twelve keys none is the one whose signature would stand there.
        if circle.signature == nil, keys.count < 12 { circle.signature = (keys.count == 1 ? keys[0] : key).sharps }
        if !ask.isTapped, ask != .last { answer = keys.map { [Question.tonic($0, from: 57)] } }
        fifths = circle
        return true
    }
}
