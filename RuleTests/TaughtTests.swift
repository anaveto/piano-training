import Foundation
import Testing

/// What the app tells and asks for in styles, number charts, chains of chords, own recordings and places that stop a tempo is so in the music it shows. Each case was told or judged wrongly once.
@MainActor struct TaughtTests {
    init() { begin() }

    // MARK: Styles

    /// A waltz has three beats, and what falls between the eighths is counted in sixteenths.
    @Test(arguments: [("halves", "1 and 2 and 3 and 4 and"), ("country", "1 and 2 and 3 and 4 and"), ("waltz", "1 and 2 and 3 and"), ("threes", "1 and 2 and 3 and"), ("six", "1 2 3 4 5 6"),
                      ("funk", "1 e and a 2 e and a 3 e and a 4 e and a"), ("samba", "1 e and a 2 e and a 3 e and a 4 e and a"), ("rolling", "1 e and a 2 e and a 3 e and a 4 e and a")])
    func countedAloud(_ style: String, _ text: String) throws { #expect(try #require(Style.named[style]).counted == text) }

    /// "The right hand has third and seventh": the progressions of such a style have chords with a seventh or a sixth.
    @Test(arguments: Style.all.filter { $0.voicing == .guide }.map(\.id)) func thirdAndSeventh(_ style: String) throws {
        let plain = try #require(Style.named[style]).progressions.filter { Progression.named[$0]!.chords.contains { !$0.type.intervals.contains { [5, 6].contains($0.letters) } } }
        #expect(plain.isEmpty)
    }

    // MARK: Number charts

    /// 5⁷ is no 57.
    @Test(arguments: [("V7", false, "5⁷"), ("ii7", false, "2-⁷"), ("IVmaj7", false, "4maj⁷"), ("I7/3", false, "1⁷/3"), ("vi", false, "6-"), ("i", true, "6-"), ("V7", true, "3⁷")])
    func numbersOfChords(_ numeral: String, _ isMinor: Bool, _ text: String) { #expect(Numeral(numeral).number(isMinor: isMinor) == text) }

    /// Chords that share a bar evenly need nothing more than the line under them; of others each has its beats, in 2/2 its quarters.
    @Test(arguments: [([0], 1920, 4, []), ([0, 960], 1920, 4, []), ([0, 1440], 1920, 4, [3, 1]), ([0, 480], 1920, 4, [1, 3]), ([0, 960, 1440], 1920, 4, [2, 1, 1]), ([0, 480, 960, 1440], 1920, 4, []),
                      ([0, 960], 1440, 4, [2, 1]), ([0, 480, 960], 1440, 4, []), ([0, 480], 1920, 2, [1, 3]), ([0, 720], 1440, 8, []), ([0, 960], 1440, 8, [4, 2])] as [([Int], Int, Int, [Int])])
    func beatsOfChordsInABar(_ starts: [Int], _ whole: Int, _ unit: Int, _ strokes: [Int]) { #expect(LeadExercise.strokes(starts, of: whole, unit: unit) == strokes) }

    // MARK: Chains

    /// "In the key of the signature": B♭ after C7 and F is no note of C major.
    @Test(arguments: [("[[1,2,\"m\"],[4,7,\"M\"],[0,0,\"M\"],[3,5,\"M\"]]", true), ("[[4,7,\"m\"],[0,0,\"7\"],[3,5,\"M\"],[6,10,\"M\"]]", false), ("[[2,4,\"M\"],[5,9,\"m\"],[1,2,\"m\"],[4,8,\"M\"]]", false)])
    func aChainGoesOnInItsKey(_ chords: String, _ goesOn: Bool) throws {
        let chain = try JSONSerialization.jsonObject(with: Data(chords.utf8)), row = ExampleBook.Row(id: "x", level: 1, isMinor: false, from: 0, to: 4, more: ["fifths", chain])
        #expect(row.goesOnInKey == goesOn)
    }
    /// The notes of a pattern that goes on are no chords: nothing is left out.
    @Test func aPatternGoesOn() { #expect(ExampleBook.Row(id: "x", level: 1, isMinor: false, from: 0, to: 4, more: ["up1", [0, 480, 960]]).goesOnInKey) }

    // MARK: One's own recording

    /// Sixteen bars of quarters, each on other notes than its neighbours.
    private func scale(_ sign: Sheet.Sign? = nil, at bar: Int = 0) -> Sheet {
        let names = ["C", "D", "E", "F", "G", "A", "B"], bars = (0..<16).map { bar in (0..<4).map { "\(names[(3 * bar + 2 * $0) % 7])\(4 + (bar + $0) % 2):4" }.joined(separator: " ") }
        var own = sheet([(0, bars.joined(separator: " | "))])
        if let sign { own.bars[bar].signs = [sign] }
        return own
    }
    /// Played with a last third that is a fifth faster than the first.
    private func drift(_ sheet: Sheet) throws -> Double? {
        let ground = Terrain(sheet)
        var time = 0.0, strokes: [Stroke] = []
        for (place, note) in ground.notes.enumerated() { strokes.append(Stroke(key: note.key, on: time, off: time + 0.4, velocity: 60)); time += 0.5 * (place < ground.notes.count / 2 ? 1 : 1 / 1.2) }
        let take = Judge(strokes, on: ground)
        try #require(take.verdict.isReached)
        return take.verdict.drift
    }
    @Test func aTempoThatGrowsIsTold() throws { #expect(abs(try #require(try drift(scale())) - 1.2) < 0.02) }
    /// A tempo at the first beat is that of the whole.
    @Test func theFirstTempoIsNoChange() throws { #expect(try drift(scale(.init(name: "tempo", staff: 0, tick: 0, text: "Allegro"))) != nil) }
    @Test(arguments: [("tempo", "Più mosso"), ("words", "accel."), ("words", "rit."), ("words", "a tempo"), ("words", "poco rit."), ("words", "un poco più mosso"), ("words", "allargando"), ("words", "morendo")]) func aTempoThatThePageChangesIsNoDrift(_ name: String, _ text: String) throws {
        #expect(try drift(scale(.init(name: name, staff: 0, tick: 0, text: text), at: 7)) == nil)
    }
    @Test(arguments: ["dolce", "ritmico", "con espressione"]) func otherWordsChangeNoTempo(_ text: String) throws { #expect(try drift(scale(.init(name: "words", staff: 0, tick: 0, text: text), at: 7)) != nil) }

    /// An accent asks for a louder note. How much louder, and against which notes, the page says with the numbers of the settings; where no loudness is looked at, it promises no count.
    @Test(arguments: [(Options.Judged.no, false, false), (.shown, true, false), (.counted, true, true)]) func accentsAreMeasuredAsThePageSays(_ judged: Options.Judged, _ isTold: Bool, _ isCounted: Bool) throws {
        var settings = Settings()
        settings.options.dynamics = judged
        settings.strict.loudness = 15
        let guide = try #require(Guide.of(.rhythm, "accents:1", settings))
        let text = try #require(guide.rows.first { $0.head == "Accents" }?.text)
        #expect(text.hasPrefix("A note with the sign > is louder than the others."))
        #expect(text.contains("5 of 127 steps above the four nearest notes") == isTold && text.contains("you read how many") == isTold && text.contains("is a mistake") == isCounted, "\(text)")
        // 65 among notes of 60 is an accent, 64 is none.
        for (loud, right) in [(65, 1), (64, 0)] {
            let strokes = (0..<5).map { Expression.Stroke(tick: $0 * 240, key: 60, staff: 0, velocity: $0 == 2 ? loud : 60, isAccented: $0 == 2) }
            #expect(Expression.accents(strokes, at: [[480]], least: Double(settings.strict.loudness) / 3).right == right)
        }
    }

    // MARK: Finding mistakes

    private static let tune = "C5:4 D5:4 E5:4 C6:4 | G5:4 C5:4 E5:4 D5:4", chords = "C3+E3+G3:2 G3+B3+D4:2 | C3+E3+G3:1"
    private func slips(_ right: String, _ left: String, _ change: (inout Sheet) -> Void = { _ in }) throws -> Slips? {
        var own = sheet([(0, right), (1, left)])
        change(&own)
        return Slips(try own.engraved(theEngraver, tolerant: true).piece, hand: nil, tempo: 100)
    }
    /// Where the page asks for a halt or another tempo, one that is played so is no mistake, and none is looked for.
    @Test func noMistakeUnderAFermata() throws {
        #expect(try slips(Self.tune, Self.chords) != nil)
        #expect(try slips(Self.tune, Self.chords) { $0.bars[0].voices[0].events[3].marks.insert("fermata") } == nil)
    }
    @Test(arguments: [("rit.", true), ("accel.", true), ("a tempo", true), ("molto rall.", true), ("dolce", false)]) func noMistakeWhereTheTempoChanges(_ text: String, _ isOut: Bool) throws {
        #expect((try slips(Self.tune, Self.chords) { $0.bars[1].signs = [.init(name: "words", staff: 0, tick: 0, text: text)] } == nil) == isOut)
    }

    /// How loud each staff is on the whole, as it is played without a mistake.
    private func loudness(_ right: String, _ left: String) throws -> (right: Double, left: Double) {
        let own = try #require(try slips(right, left)).right
        func middle(_ staff: Int) -> Double { let all = own.filter { $0.staff == staff }.map { Double($0.velocity) }; return all.reduce(0, +) / Double(all.count) }
        return (middle(0), middle(1))
    }
    /// "The left hand covers the tune" is asked only where the tune is surely in the right hand.
    @Test func theTuneIsLouder() throws {
        let own = try loudness(Self.tune, Self.chords)
        #expect(own.right > own.left + 8)
        let some = try #require(try slips(Self.tune, Self.chords))
        #expect(some.made(.covered, in: some.right, plain: 1...100) != nil)
    }
    /// As in "The Happy Farmer": the tune below, chords above it between the beats.
    @Test func aTuneInTheLeftHand() throws {
        let right = "r:8 A4+C5:8 r:8 A4+C5:8 r:8 A4+C5:8 r:8 A4+C5:8 | r:8 B4+D5:8 r:8 B4+D5:8 r:8 A4+C5:8 r:8 A4+C5:8", left = "F3:4 A3:4 C4:4 F4:4 | D4:4 B3:4 C4:2", own = try loudness(right, left)
        #expect(abs(own.right - own.left) < 5)
        let some = try #require(try slips(right, left))
        #expect(some.made(.covered, in: some.right, plain: 1...100) == nil)
    }

    // MARK: Places that stop a tempo

    private func kinds(_ keys: [[Int]], _ fingers: [Int]? = nil) -> [Wall.Kind] {
        let moments = keys.enumerated().map { place, keys in Fingering.Moment(tick: place * 240, keys: keys, ends: keys.map { _ in (place + 1) * 240 }, voices: keys.map { _ in 0 }) }
        return Wall.kinds(moments, at: keys.count - 1, 0, fingers: fingers?.map { [$0] })
    }
    /// "Another finger each time" is for one key struck again, not for a chord that comes again.
    @Test func theSameKeyAgain() { #expect(kinds([[60], [60]]).contains(.same) && !kinds([[60, 64, 67], [60, 64, 67]]).contains(.same) && !kinds([[60, 64], [60, 65]]).contains(.same)) }
    /// The hand goes in for the thumb and the fifth finger on a black key; a long finger lies there by itself.
    @Test(arguments: [([2, 1], true), ([4, 5], true), ([2, 3], false), ([1, 2], false)]) func aBlackKey(_ fingers: [Int], _ isOne: Bool) { #expect(kinds([[62], [63]], fingers).contains(.black) == isOne) }
    @Test func aBlackKeyWithoutFingers() { #expect(kinds([[62], [63]]).contains(.black)) }
    /// "The hand closes after each note": for a single note as far from the one before as a sixth to an octave, up or down. A fifth lies under the hand, and what is wider is a leap.
    @Test(arguments: [(0, false, false), (7, false, false), (8, true, false), (12, true, false), (13, false, true)]) func aWideStep(_ size: Int, _ isWide: Bool, _ isLeap: Bool) {
        for way in [1, -1] {
            let own = kinds([[60], [60 + way * size]])
            #expect(own.contains(.wide) == isWide && own.contains(.leap) == isLeap, "\(way * size): \(own)")
        }
    }
    @Test func aChordIsNoWideStep() { #expect(!kinds([[60], [64, 72]]).contains(.wide) && !kinds([[60, 64], [72]]).contains(.wide)) }

    /// Four notes in every order: each step from finger to finger, and the one from group to group, has its place in the record, whether one hand plays alone or both do.
    @Test(arguments: [0, 1, 2]) func theStepsOfEitherHandAreKept(_ hands: Int) throws {
        var drill = try #require(Drill("major:orders"))
        (drill.hands, drill.order, drill.four) = (hands, 0, [1, 2, 3, 4])
        #expect(drill.marks(in: MusicKey(rawValue: 7)) == [112, 123, 134, 160])
    }
}
