import Foundation

/// Rapid fire by ear: a note sounds for a moment and is to be played at once, and lifting the right keys brings the next one: as many questions as a few minutes can hold.
struct Rapid: Codable, Equatable {
    /// Seconds: so long a question sounds, and so long after its end its answer may take.
    var sound = 0.1
    var answer = 2.0
    /// Of one round, also in Automatic practice.
    var minutes = 5

    /// Keys so near to each other, in seconds, are one answer; and nobody answers sooner after a question begins.
    static let together = 0.1
    /// So long at most the keys of a missed answer may sound on before the question is heard again.
    static let lifting = 0.3

    // MARK: What is asked

    /// C4 to G4, the other white keys up to C5, the black ones, more octaves; then two notes at once, three, four and more, with the farthest octaves among them. Only what lies on these keys.
    static func items(on room: Room) -> [String] {
        let notes = Settings.notes(room.range), names = { (keys: [Int]) in keys.map(String.init) }
        let together = Quiz.items.filter { $0.hasPrefix("interval:t") || $0.hasPrefix("chord:") }.map { (item: $0, shape: shape($0)) }.filter { ($0.shape.last?.semitones ?? 0) < room.range.count }
        let chords = together.enumerated().sorted { ($0.element.shape.count, $0.offset) < ($1.element.shape.count, $1.offset) }.map(\.element.item)
        return names(notes.dropLast().flatMap { $0 }) + Settings.woven(chords, names(notes.last ?? []))
    }

    static func name(_ item: String) -> String? { Int(item).map { "\(keyNames[$0 % 12])\($0 / 12 - 1)" } ?? Quiz.name(item) }

    /// The notes of a chord above its lowest one, in letters and half steps; of a single note only itself.
    private static func shape(_ item: String) -> [(letters: Int, semitones: Int)] {
        guard let own = Question(item, in: MusicKey(rawValue: 7), tempo: 60, given: false)?.answer.first?.sorted(by: { $0.key < $1.key }), let low = own.first else { return [(0, 0)] }
        return own.map { ($0.step - low.step, $0.key - low.key) }
    }

    /// The notes of a question. A chord comes on the white keys around C4 at first, as far as it has a place there, and after two steps anywhere among the notes that were met. Not where the last question lay.
    static func notes(_ item: String, steps: Int, met: [Int], after last: [Int], on room: Room) -> [Written]? {
        if let key = Int(item) { return [Written(key: key)] }
        let shape = shape(item), range = room.range, usual = 48...83
        guard let width = shape.last?.semitones, width < range.count else { return nil }
        let places = (range.lowerBound...range.upperBound - width).map { low in shape.map { low + $0.semitones } }
        func within(_ own: ClosedRange<Int>, isWhite: Bool = false) -> [[Int]] { places.filter { $0.allSatisfy { own.contains($0) && !(isWhite && blackKeys.contains($0 % 12)) } } }
        let first = { [within(60...72, isWhite: true), within(usual, isWhite: true), within(60...72), within(usual)] }, later = { [within((met.min() ?? 60)...(met.max() ?? 72))] }
        let open = (steps < 2 ? first() : later()).first { !$0.isEmpty } ?? places, others = open.filter { $0 != last }
        return (others.isEmpty ? open : others).randomElement().map { written(shape, from: $0[0]) }
    }

    /// Written with as few signs as can be: D♭ major, not C♯ major.
    private static func written(_ shape: [(letters: Int, semitones: Int)], from key: Int) -> [Written] {
        let sharp = Written(key: key), lows = sharp.alter == 0 ? [sharp] : [Written(step: sharp.step + 1, alter: -1), sharp]
        return lows.map { low in shape.map { Question.above(low, $0.letters, $0.semitones) } }.min { signs($0) < signs($1) }!
    }
    private static func signs(_ notes: [Written]) -> Int { notes.reduce(0) { $0 + abs($1.alter) } }
}

/// One try at a question: which keys answer it, from the moment in which it sounds. What was down before neither helps nor harms, but for a right key that is still held.
struct RapidTry {
    enum Said { case open, right, wrong }
    let asked: Set<Int>
    /// On few keys their buttons move them: there any octave is right, the same for all notes of a chord.
    let isAnyOctave: Bool
    /// When it sounds, and the last moment for an answer; none where there is all the time.
    let begin: Double, end: Double?
    /// The keys that came down since then, and when one of them was lifted last.
    private(set) var struck: [Int] = []
    private var lifted: [Int: Double] = [:]
    private var down: Set<Int>

    init(_ asked: Set<Int>, isAnyOctave: Bool, begin: Double, end: Double?, down: Set<Int>) { (self.asked, self.isAnyOctave, self.begin, self.end, self.down) = (asked, isAnyOctave, begin, end, down) }

    private var shifts: [Int] { isAnyOctave ? stride(from: -96, through: 96, by: 12).map { $0 } : [0] }
    /// All of these belong to the answer.
    private func fit(_ keys: some Sequence<Int>) -> Bool { shifts.contains { shift in keys.allSatisfy { asked.contains($0 + shift) } } }
    func isAsked(_ key: Int) -> Bool { fit([key]) }

    /// The keys that are the answer, once all of them are down together.
    func whole(at time: Double) -> Set<Int>? {
        let there = down.union(lifted.filter { $0.value >= time - Rapid.together }.keys)
        return shifts.lazy.map { shift in Set(asked.map { $0 - shift }) }.first { !$0.isDisjoint(with: struck) && $0.isSubset(of: there) }
    }

    mutating func press(_ key: Int, at time: Double) -> Said {
        down.insert(key)
        guard time >= begin + (end == nil ? 0 : Rapid.together) else { return .open }
        struck.append(key)
        // Where there is all the time a wrong key is no end of it.
        if end != nil, !fit(struck) { return .wrong }
        return whole(at: time) == nil ? .open : .right
    }

    mutating func lift(_ key: Int, at time: Double) {
        down.remove(key)
        if struck.contains(key) { lifted[key] = time }
    }

    /// When it is missed if no other key comes: at its end, a moment later where a part of a chord is down, and as soon where all that was played of it was let go.
    var missed: Double? {
        guard let end else { return nil }
        guard !struck.isEmpty else { return end }
        return struck.contains(where: down.contains) ? end + Rapid.together : min(end, lifted.values.max() ?? end) + Rapid.together
    }
}
