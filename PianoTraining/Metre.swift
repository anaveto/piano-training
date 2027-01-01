import Foundation

/// A metre by its groups: 7/8 as 2+2+3. The rhythm metres (`Rhythm.swift`) and the metronome's time signatures (`Metronome.swift`) share it.
struct Metre: Codable, Hashable, Identifiable, Sendable {
    var groups: [Int], unit: Int

    var id: String { name }
    var beats: Int { groups.reduce(0, +) }
    var ticks: Int { beats * 1920 / unit }
    private var isEven: Bool { Set(groups).count == 1 }
    var name: String { "\(beats)/\(unit)" + (isEven ? "" : " (\(groups.map(String.init).joined(separator: "+")))") }

    /// In sixteenths figures are those of eighths, half as long.
    var plain: Metre { unit == 16 ? Metre(groups, 8) : self }
    /// The beats that figures fill: quarters, or in eighths groups of two and of three.
    var parts: [Int] {
        guard unit >= 8 else { return Array(repeating: 480, count: ticks / 480) }
        let eighth = 1920 / unit
        return groups.flatMap { group -> [Int] in
            if group % 3 == 0 { return Array(repeating: 3 * eighth, count: group / 3) }
            if group == 1 { return [eighth] }
            return Array(repeating: 2 * eighth, count: group / 2 - group % 2) + (group % 2 == 0 ? [] : [3 * eighth])
        }
    }
    /// The beats of the metronome in a bar, by their length in ticks. Groups of one length are beats: dotted quarters in 6/8, dotted halves in 6/4, halves in
    /// 4/4 that is counted in two. Of groups that differ each is a beat, the two and the three eighths of 5/8; in 5/4 the quarters are.
    var lengths: [Int] {
        let one = 1920 / unit, groups = groups.count > 1 && unit == 8 ? groups.flatMap { $0 == 4 ? [2, 2] : [$0] } : groups
        guard Set(groups).count == 1 else { return unit < 8 ? Array(repeating: one, count: beats) : groups.map { $0 * one } }
        let own = groups[0] * one, isBeat = groups[0] == 3 ? groups.count > 1 || unit > 4 : groups.count > 1 && own <= (groups[0] == 4 ? 480 : 960)
        return isBeat ? groups.map { _ in own } : Array(repeating: one, count: beats)
    }
    /// The strong ones: the first of a bar, in 5/4 that of each group, as in 10/4 that is counted in fives.
    var strong: Set<Int> { unit < 8 && (!isEven || lengths.count > groups.count) ? Set(groups.indices.map { groups[..<$0].reduce(0, +) * 1920 / unit }) : [0] }

    /// The note that a tempo names, in quarters: the beat, or where the beats differ what the metre counts.
    var quarters: Double { Double(Set(lengths).count == 1 ? lengths[0] : 1920 / unit) / 480 }
    func count(_ tempo: Int) -> Int { Int((Double(tempo) / quarters).rounded()) }
    /// A tempo in quarter notes a minute by the beats that are heard: "40 dotted quarter notes a minute".
    func tempo(_ tempo: Int) -> String {
        let names = [4: "whole", 2: "half", 1: "quarter", 0.5: "eighth", 0.25: "sixteenth", 0.125: "thirty-second"]
        return "\(count(tempo)) \(names[quarters] ?? names[quarters / 1.5].map { "dotted " + $0 } ?? "beat") notes a minute"
    }

    static let common = [Metre([4], 4), Metre([3], 4), Metre([2], 4), Metre([2], 2), Metre([3, 2], 4), Metre([2, 3], 4),
                         Metre([3, 3], 8), Metre([3, 3, 3], 8), Metre([3, 3, 3, 3], 8), Metre([3], 8), Metre([3, 2], 8), Metre([2, 3], 8),
                         Metre([2, 2, 3], 8), Metre([2, 3, 2], 8), Metre([3, 2, 2], 8), Metre([3, 3, 2], 8), Metre([2, 2, 2, 3], 8), Metre([3, 3, 2, 2, 2], 8)]

    init(_ groups: [Int], _ unit: Int) { (self.groups, self.unit) = (groups, unit) }

    /// As musicians count so many notes to a bar: by threes where three divides them, but for 3/4 and 3/2; else each note by itself, five and seven of them in
    /// groups, sixteenths by fours or twos. `notes`: from where to where in its bar each note, rest and beam goes. Where they lie much better in
    /// other groups these hold: 6/4 as three halves, 9/8 as 2+2+2+3. 6/8 and 12/8 say themselves what they are: there it is the rhythm that goes across the beat.
    init(_ beats: Int, _ unit: Int, notes: [Range<Int>] = []) {
        self.init(Self.usual(beats, unit), unit)
        guard unit >= 4, (5...16).contains(beats), !(beats == 6 && unit > 4), !(beats == 12 && unit == 8), beats % 3 == 0 || (unit == 4 ? beats < 8 : unit == 8 || beats % 4 != 0) else { return }
        let all = [groups] + Self.parts(beats).filter { $0 != groups }, crossed = all.map { Self.crossed($0, unit, notes) }
        let best = crossed.indices.min { crossed[$0] < crossed[$1] }!
        // As few as 3 of 105 are the rhythm of a moment; from 4 in 100 on it is the metre.
        if crossed[best] <= crossed[0] - 2, 2 * crossed[best] <= crossed[0], 25 * crossed[0] >= notes.count { groups = all[best] } else if unit < 8, !isEven, crossed.dropFirst().contains(where: { $0 <= crossed[0] }) { groups = [beats] }
    }
    /// From where to where in the bar each group goes.
    private static func spans(_ groups: [Int], _ unit: Int) -> [Range<Int>] { groups.indices.map { index in let begin = groups[..<index].reduce(0, +) * 1920 / unit; return begin..<begin + groups[index] * 1920 / unit } }
    /// How many of the notes lie across a border of the groups without filling whole ones.
    private static func crossed(_ groups: [Int], _ unit: Int, _ notes: [Range<Int>]) -> Int {
        let edges = spans(groups, unit).map(\.lowerBound) + [groups.reduce(0, +) * 1920 / unit]
        return notes.filter { note in edges.contains { note.lowerBound < $0 && $0 < note.upperBound } && !(edges.contains(note.lowerBound) && edges.contains(note.upperBound)) }.count
    }
    /// How each of these bars of a metre is counted, by its notes: as all bars are, but in uneven eighths, and in 9/8, in the groups of other bars where its own notes lie better in these.
    /// Blue Rondo à la Turk has three bars of 2+2+2+3, then one of 3+3+3. Two bars have to show such groups, the usual ones one bar: a note, a rest or a beam for each, and none across.
    func each(_ bars: [[Range<Int>]]) -> [Metre] {
        guard unit == 8, groups.count > 1, beats % 3 != 0 || beats == 9 else { return bars.map { _ in self } }
        let kinds = [groups] + Self.parts(beats).filter { way in
            way != groups && bars.filter { notes in Self.crossed(way, unit, notes) == 0 && Self.spans(way, unit).allSatisfy(notes.contains) }.count >= (way == Self.usual(beats, unit) ? 1 : 2)
        }
        return bars.map { notes in Metre(kinds.min { Self.crossed($0, unit, notes) < Self.crossed($1, unit, notes) }!, unit) }
    }
    /// Counted in halves, as the sign for it says.
    var halved: Metre { (beats, unit) == (4, 4) ? Metre([2, 2], 4) : self }
    private static func usual(_ beats: Int, _ unit: Int) -> [Int] {
        if beats % 3 == 0, unit >= 8 || unit == 4 && beats > 3 { return Array(repeating: 3, count: beats / 3) }
        if unit < 4 || beats < 5 && unit <= 8 || unit == 4 && beats > 7 { return [beats] }
        if let own = [5: [3, 2], 7: [2, 2, 3], 10: [3, 2, 3, 2], 11: [3, 3, 3, 2], 13: [3, 3, 3, 2, 2]][beats] ?? (unit == 8 && beats == 8 ? [3, 3, 2] : nil) { return own }
        if beats % 4 == 0, beats > 4 { return Array(repeating: 4, count: beats / 4) }
        return beats < 4 ? [beats] : Array(repeating: 2, count: beats / 2 - beats % 2) + (beats % 2 == 0 ? [] : [3])
    }
    /// All ways to make a number of twos and threes.
    private static func parts(_ number: Int) -> [[Int]] { number == 0 ? [[]] : [2, 3].filter { $0 <= number }.flatMap { first in parts(number - first).map { [first] + $0 } } }
}
