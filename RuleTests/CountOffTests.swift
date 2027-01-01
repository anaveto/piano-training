import Foundation
import Testing

/// "all but the first count off only did three beats instead of four": before each round in time as many beats stand on the page as are set, from the moment that the round before is over.
/// What is set is a number of beats at 60 a minute, so a time: 4 are four seconds at any tempo.
@MainActor struct CountOffTests {
    init() { begin() }

    /// The numbers that stood on the page before a round, each with how many beats it stood there.
    private struct Count { var numbers: [Int] = [], beats: [Double] = [], ticks = 0 }

    /// Plays all as written up to a round, and tells what stood there between the end of the round before each one and its first note.
    private func counts(_ own: Sitting, upTo last: Int) throws -> [Int: Count] {
        let reader = own.reader
        var seen: [(at: Double, number: Int?)] = []
        own.hand.go(Clock.now + 900) {
            if seen.last?.number != reader.count { seen.append((Clock.now, reader.count)) }
            return reader.playing >= last && reader.passages[last].isScheduled && Clock.now > reader.passages[last].start + 0.01
        }
        try #require(reader.playing >= last)
        var counts: [Int: Count] = [:]
        for number in 1...last where !reader.passages[number].isFree && !reader.passages[number - 1].isFree {
            let next = reader.passages[number], from = reader.passages[number - 1].end, beat = next.pace * Double(next.beat)
            var count = Count(ticks: own.player.clicks.filter { $0.at > from - 0.01 && $0.at < next.start - 0.01 }.count)
            for (index, own) in seen.enumerated() where own.number != nil && own.at > from - 0.01 && own.at < next.start {
                count.numbers.append(own.number!)
                count.beats.append(((index + 1 < seen.count ? seen[index + 1].at : next.start) - own.at) / beat)
            }
            counts[number] = count
        }
        return counts
    }

    /// The player's own numbers for four beats that are set: 2 at 30, 4 at 60, 5 at 61, 8 at 120 and 14 at 200. One scale after the other, each clean at once.
    @Test(arguments: [(30, 2), (60, 4), (61, 5), (120, 8), (200, 14)]) func asManyAsAreSet(_ tempo: Int, _ beats: Int) throws {
        let own = try Sitting(.technique, #"{"autoTechnique":false,"gap":4,"gapSame":4,"push":{"firstTempo":\#(tempo)},"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"keys":[7,8,9,10],"tempo":\#(tempo),"practice":"Off","drill":{"figure":1,"octaves":1}}}"#)
        let counts = try counts(own, upTo: 3)
        #expect(own.reader.passages[...3].map(\.tempo) == [tempo, tempo, tempo, tempo])
        for number in 1...3 {
            let count = try #require(counts[number])
            #expect(count.numbers == Array((1...beats).reversed()), "round \(number)")
            #expect(count.ticks == beats, "round \(number)")
            #expect(count.beats.allSatisfy { abs($0 - 1) < 0.06 }, "round \(number): the numbers stood for \(count.beats) beats")
        }
        own.reader.stop()
    }

    /// The beat is that of the metre: four seconds are five quarters at 65 quarter notes a minute, four dotted quarters at 68 and three halves at 70. A piece that gets faster comes at 60 and then, as it is set here, five of its beats a minute faster: at 65, 68 or 70 quarter notes.
    @Test(arguments: [((4, 4), "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4", 65, 5), ((3, 4), "C4:4 D4:4 E4:4 | G4:4 F4:4 E4:4", 65, 5), ((6, 8), "C4:8 D4:8 E4:8 F4:4. | G4:8 F4:8 E4:8 D4:4.", 68, 4), ((2, 2), "C4:2 E4:2 | G4:2 E4:2", 70, 3)])
    func inEachMetre(_ time: (Int, Int), _ line: String, _ tempo: Int, _ beats: Int) throws {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, line)], time: time), source: .hand)
        Pieces.shared.save(work)
        let settings = try Settings(saved: Data(#"{"gap":4,"gapSame":4,"push":{"steps":{"first":5,"second":5,"third":5}},"playing":{"practice":"Off"}}"#.utf8)), own = Sitting(.passages, with: settings, .init(id: work.id, bars: 0..<2, tempo: 60, pushes: true))
        let count = try #require(try counts(own, upTo: 1)[1])
        try #require(own.reader.passages[...1].map(\.tempo) == [60, tempo])
        #expect(count.numbers == Array((1...beats).reversed()))
        #expect(count.ticks == beats)
        #expect(count.beats.allSatisfy { abs($0 - 1) < 0.06 }, "the numbers stood for \(count.beats) beats")
        own.reader.stop()
    }

    /// Every training that is played in time, by itself: the numbers go down to 1 without a gap, each for a whole beat, and last four seconds, not a beat more than that needs.
    @Test(arguments: [Subject.technique, .rhythm, .harmony, .leads, .transposing, .keys]) func inEachTraining(_ subject: Subject) throws {
        let own = try Sitting(subject, #"{"gap":4,"gapSame":4,"harmony":{"isFree":false}}"#)
        // Staccato held for its whole length is a mistake, and after it comes free tempo, which is not counted off.
        own.letsGo()
        let counts = try counts(own, upTo: 4)
        #expect(!counts.isEmpty)
        for (number, count) in counts.sorted(by: { $0.key < $1.key }) {
            let next = own.reader.passages[number], beat = next.pace * Double(next.beat), beats = count.numbers.count
            #expect(beats > 0 && count.numbers == Array((0..<beats).map { beats - $0 }), "round \(number)")
            #expect(count.beats.allSatisfy { abs($0 - 1) < 0.06 }, "round \(number): the numbers stood for \(count.beats) beats")
            #expect(Double(beats) * beat > 3.99 && Double(beats - 1) * beat < 4, "round \(number): \(beats) beats of \(beat) s")
        }
        own.reader.stop()
    }

    /// The circles between two exercises: none is full while the first one goes on, one more with each beat, and all of them as the next one begins.
    @Test func aCircleForEachBeat() throws {
        let own = try Sitting(.technique, by: #""materials":["major"],"forms":["Scale or arpeggio"],"keys":[7,8],"tempo":60,"practice":"Off","drill":{"figure":1,"octaves":1}"#), reader = own.reader
        let last = reader.passages[0], row = try #require(reader.rows.last { $0.passage === last }), end = last.end
        #expect(reader.ending(of: row) == .counted(nil), "the next one is not chosen before this one is judged")
        var full: [Int] = [], told: [SightReader.Ending?] = []
        for at in [-1, -0.1, 0.5, 1.5, 2.5, 3.5, 4.1] {
            own.hand.go(end + at)
            full.append(reader.counted(after: row))
            told.append(reader.ending(of: row))
        }
        #expect(full == [0, 0, 1, 2, 3, 4, 4])
        #expect(told[2...4] == [.counted(4), .counted(4), .counted(4)])
        // Nothing is counted in a pause, nor behind the exercise that only follows.
        let next = try #require(reader.rows.last { $0.passage === reader.passages[1] })
        #expect(reader.counted(after: next) == 0)
        reader.pause()
        #expect(reader.counted(after: row) == 0)
        reader.stop()
    }
}
