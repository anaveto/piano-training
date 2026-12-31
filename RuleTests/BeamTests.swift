import Foundation
import Testing

/// Which notes stand under one beam, as the page of a piece and its file have them.
struct BeamTests {
    /// Begin, continue and end of the outer beam of each note, in the file of the piece.
    private func beams(_ sheet: Sheet) throws -> [String] {
        try String(decoding: sheet.file(), as: UTF8.self).matches(of: #/<beam number="1">([a-z ]+)</beam>/#).map { String($0.1) }
    }

    /// A printed beam over more than a beat stays whole, also after the file was read again; without one the notes stand in the usual groups.
    @Test(arguments: [("C5:8 D5:8 E5:8 F5:8 G5:8 A5:8", 3, 2), ("C5:16 D5:16 E5:16 F5:16 G5:16 A5:16 B5:16 C6:16 r:4", 3, 4), ("C5:8 D5:16 E5:16 F5:8 G5:16 A5:16 r:4", 3, 3)]) func overABeat(_ bar: String, _ beats: Int, _ usual: Int) throws {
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
}
