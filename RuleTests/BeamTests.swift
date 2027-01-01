import Foundation
import Testing

/// The file of a piece: which notes stand under one beam, as its page has them, and numbers that no score should have.
@MainActor struct BeamTests {
    init() { begin() }

    /// Begin, continue and end of the outer beam of each note, in the file of the piece.
    private func beams(_ sheet: Sheet) throws -> [String] {
        try String(decoding: sheet.file(), as: UTF8.self).matches(of: #/<beam number="1">([a-z ]+)</beam>/#).map { String($0.1) }
    }

    /// A printed beam over more than a beat stays whole, also after the file was read again; without one the notes stand in the usual groups.
    @Test(arguments: [("C5:8 D5:8 E5:8 F5:8 G5:8 A5:8", 3, 2), ("C5:16 D5:16 E5:16 F5:16 G5:16 A5:16 B5:16 C6:16 r:4", 3, 4), ("C5:8 D5:16 E5:16 F5:8 G5:16 A5:16 r:4", 3, 3), ("C5:16 D5:16 E5:8 F5:8 G5:8 A5:8 B5:8 C6:8 D6:8", 4, 3)]) func overABeat(_ bar: String, _ beats: Int, _ usual: Int) throws {
        var one = sheet([(0, bar)], time: (beats, 4))
        let notes = one.bars[0].voices[0].events.indices.filter { !one.bars[0].voices[0].events[$0].pitches.isEmpty }
        let plain = try beams(one)
        #expect(plain.count == notes.count && plain[0..<usual] == ["begin"] + Array(repeating: "continue", count: usual - 2) + ["end"], "\(plain)")
        for index in notes.dropFirst() { one.bars[0].voices[0].events[index].beam = true }
        let whole = ["begin"] + Array(repeating: "continue", count: notes.count - 2) + ["end"]
        #expect(try beams(one) == whole)
        // What stands as usual is not kept as asked for: the first note of each beat alone holds the beam.
        one.usualBeams()
        #expect(one.bars[0].voices[0].events.count { $0.beam == true } == notes.count / usual - 1)
        #expect(try beams(one) == whole)
        #expect(try beams(Sheet(file: one.file())) == whole)
        // One that begins anew in the middle of a beat.
        one.bars[0].voices[0].events[notes[usual + 1]].beam = false
        #expect(try beams(one)[usual] == "end")
    }

    /// A bar, its metre, and how many notes stand under each of its beams.
    nonisolated private static let groups: [(bar: String, time: [Int], notes: [Int])] = [
        ("C5:8 D5:8 E5:8 F5:8 A5:2", [4, 4], [4]), ("C5:8 D5:8 E5:8 F5:16 G5:16 A5:2", [4, 4], [2, 3]), ("A5:2 C5:8 D5:8 E5:8 F5:16 G5:16", [4, 4], [2, 3]), ("C5:8 D5:8 E5:8. F5:16 A5:2", [4, 4], [2, 2]),
        ("C5:8 D5:8 E5:8 r:16 F5:16 A5:2", [4, 4], [2]), ("C5:8 D5:8 E5:8t F5:8t G5:8t A5:2", [4, 4], [2, 3]), ("C5:8 D5:8 E5:8 F5:8 G5:16 A5:16 B5:16 C6:16 D6:8 E6:8", [4, 4], [4, 4, 2]),
        ("C5:16 D5:16 E5:8 F5:8 G5:8 A5:8 B5:8 C6:8 D6:8", [4, 4], [3, 2, 4]), ("C5:8 D5:8 E5:8 F5:16 G5:16", [2, 4], [2, 3]), ("C5:8 D5:8 E5:8 F5:16 G5:16 A5:2", [2, 2], [2, 3]),
        ("C5:8 D5:8 E5:8 F5:8 G5:8 A5:8", [3, 4], [2, 2, 2]), ("C5:8 D5:8 E5:8 F5:8 G5:16 A5:16 B5:8", [6, 8], [3, 4]),
        ("C5:8 D5:8 E5:8 F5:8 G5:8 A5:8 B5:8 C6:8", [2, 2], [4, 4]), ("C5:8 D5:8 E5:8 F5:8", [4, 8], [2, 2]), ("C5:8 D5:8 D5:16g E5:8 F5:8 A5:2", [4, 4], [4]),
    ]

    /// Plain eighths go together over half a bar in 4/4; with anything shorter in this half, or a triplet, each beat has its own beam, also before the shorter notes.
    @Test(arguments: groups) func theUsualGroups(_ bar: String, _ time: [Int], _ groups: [Int]) throws {
        let found = try beams(sheet([(0, bar)], time: (time[0], time[1])))
        #expect(found == groups.flatMap { ["begin"] + Array(repeating: "continue", count: $0 - 2) + ["end"] }, "\(found)")
    }

    /// An upbeat of three eighths ends with the bar: the first one stands before a beat and alone, the other two are a beat.
    @Test func anUpbeatThatBeginsBesideTheBeat() throws { #expect(try beams(sheet([(0, "C5:8 D5:8 E5:8 | F5:1")], pickup: 720)) == ["begin", "end"]) }

    /// A damaged file is read or refused; the number that takes a whole number over its end is one of these.
    @Test(arguments: ["nan", "inf", "1e99", "-9223372036854775808", "2147483647"]) func numbersOutOfRange(_ number: String) throws {
        let file = String(decoding: try sheet([(0, "C5:4 D5:4 E5:4 F5:4")], time: (4, 4)).file(), as: UTF8.self)
        for name in ["fifths", "staff", "octave", "duration", "beats"] {
            let own = file.replacing(try Regex("<\(name)>[^<]*</\(name)>"), with: "<\(name)>\(number)</\(name)>")
            #expect(own != file, "\(name) is not in the file")
            if let read = try? Sheet(file: Data(own.utf8)) { #expect((-7...7).contains(read.sharps(at: 0))) }
        }
    }

    /// From eight signs on the first letters have two.
    @Test func moreThanSevenSigns() throws {
        for sharps in [8, -8, 99] {
            var one = sheet([(0, "F5:4 G5:4 A5:4 B5:4")], time: (4, 4))
            one.bars[0].sharps = sharps
            #expect(!(try one.file()).isEmpty)
        }
    }
}
