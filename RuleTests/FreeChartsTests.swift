import Foundation
import Testing

/// The charts beside Free play: what each shows, what lights up in it, and what is kept of them.
@MainActor struct FreeChartsTests {
    init() { begin() }

    private func charts(_ key: String) -> FreeCharts {
        var own = FreeCharts()
        own.choose((0..<30).map(MusicKey.init).first { $0.name == key }!)
        return own
    }

    // MARK: The buttons

    @Test func nothingIsOpenAtFirst() { #expect(FreeCharts().shown.isEmpty) }

    @Test func eachButtonShowsAndHidesItsOwnChart() {
        var own = FreeCharts()
        own.turn(.scale)
        own.turn(.fifths)
        #expect(own.shown == [.fifths, .scale])
        own.turn(.fifths)
        #expect(own.shown == [.scale])
    }

    @Test func whatIsOpenStaysSoTheNextTime() throws {
        var own = charts("E♭m")
        for chart in FreeCharts.Chart.allCases { own.turn(chart) }
        own.choose(scale: "harmonic")
        own.choose(root: 7)
        own.turnKinds()
        #expect(try JSONDecoder().decode(FreeCharts.self, from: JSONEncoder().encode(own)) == own)
    }

    /// A chart or a scale of another version, a key that does not exist: the rest is read.
    @Test func whatIsNotKnownLeavesTheRest() throws {
        let own = try JSONDecoder().decode(FreeCharts.self, from: Data(#"{"open":["Scales","Tonnetz"],"key":31,"scale":"enigmatic","root":12}"#.utf8))
        #expect(own.shown == [.scale] && own.key.name == "C" && own.scale == "major" && own.root == 0)
        #expect(try JSONDecoder().decode(FreeCharts.self, from: Data("{}".utf8)) == FreeCharts())
    }

    // MARK: The key

    @Test(arguments: [("C", "C", 60), ("F♯", "F♯", 66), ("B♭", "B♭", 70), ("C♭", "C♭", 59), ("Am", "A", 69), ("G♯m", "G♯", 68), ("E♭m", "E♭", 63)]) func theTonicOfAKey(_ key: String, _ name: String, _ number: Int) {
        let tonic = charts(key).key.tonic
        #expect(tonic.name == name && tonic.key == number)
    }

    @Test func theOtherChartsGoWithTheKey() {
        var own = charts("E♭")
        #expect(own.title == "E♭ major" && own.shapes[0].symbol == "E♭" && own.places[1].triad.symbol(in: own.key) == "Fm")
        own.tap(.init(place: 0, isMinor: true))
        #expect(own.key.name == "Am" && own.title == "A natural minor" && own.shapes[0].symbol == "A")
        own.tap(.init(place: 2, isMinor: false))
        #expect(own.title == "D major")
    }

    @Test func aScaleThatIsNeitherMajorNorMinorStays() {
        var own = charts("C")
        own.choose(scale: "dorian")
        own.tap(.init(place: 3, isMinor: true))
        #expect(own.title == "F♯ dorian")
    }

    /// At the bottom a place has two names: the first tap takes the one with fewer signs, the next one the other.
    @Test func aSecondTapTakesTheOtherName() {
        var own = FreeCharts(), names: [String] = []
        for _ in 0..<3 { own.tap(.init(place: 5, isMinor: false)); names.append(own.key.name) }
        #expect(names == ["B", "C♭", "B"])
    }

    // MARK: The circle

    @Test func theChordsOfAKeyStandTogether() {
        func names(_ key: String) -> Set<String> { Set(FreeCharts.near(charts(key).key).map { $0.names[0] }) }
        #expect(names("C") == ["F", "C", "G", "Dm", "Am", "Em"] && names("Am") == names("C") && names("D") == ["G", "D", "A", "Em", "Bm", "F♯m"])
    }

    @Test(arguments: [([60, 64, 67], "C"), ([64, 67, 72], "C"), ([55, 59, 62, 65], "G"), ([57, 60, 64], "Am"), ([61, 64, 68], "C♯m"), ([63, 67, 70, 74], "E♭"), ([62, 65, 69, 72], "Dm")]) func aChordLightsItsField(_ keys: [Int], _ name: String) {
        #expect(FreeCharts.field(Chord.named(keys))?.names[0] == name)
    }
    /// A diminished chord, a suspended one and a single key are no key of the circle.
    @Test(arguments: [[59, 62, 65], [60, 65, 67], [60], [60, 67], []]) func otherNotesLightNone(_ keys: [Int]) { #expect(FreeCharts.field(Chord.named(keys)) == nil) }

    /// All fifteen major signatures, none over another one, over the circle or over the edge.
    @Test func eachSignatureHasItsRoom() {
        let all = (0..<12).flatMap(FreeCharts.signatures), (width, height) = FreeCharts.sign
        #expect(all.map(\.sharps).sorted() == Array(-7...7))
        for (index, own) in all.enumerated() {
            #expect(abs(own.x) + width / 2 <= 0.5001 && abs(own.y) + height / 2 <= 0.5001, "\(own)")
            #expect(hypot(max(0, abs(own.x) - width / 2), max(0, abs(own.y) - height / 2)) >= FreeCharts.radius, "\(own)")
            for other in all[(index + 1)...] { #expect(abs(own.x - other.x) >= width - 0.0001 || abs(own.y - other.y) >= height - 0.0001, "\(own) \(other)") }
        }
    }
    @Test func aSignatureStandsAtItsKey() {
        #expect(FreeCharts.signatures(0).map(\.sharps) == [0] && FreeCharts.signatures(3).map(\.sharps) == [3] && FreeCharts.signatures(9).map(\.sharps) == [-3] && FreeCharts.signatures(5).map(\.sharps) == [5, -7])
        let top = FreeCharts.signatures(0)[0], right = FreeCharts.signatures(3)[0]
        #expect(top.y < 0 && abs(top.x) < 0.001 && right.x > 0 && abs(right.y) < 0.001)
    }

    // MARK: The chords of the key

    @Test(arguments: [
        ("C", ["C", "Dm", "Em", "F", "G", "Am", "Bdim"], ["Cmaj7", "Dm7", "Em7", "Fmaj7", "G7", "Am7", "Bm7♭5"]),
        ("E♭", ["E♭", "Fm", "Gm", "A♭", "B♭", "Cm", "Ddim"], ["E♭maj7", "Fm7", "Gm7", "A♭maj7", "B♭7", "Cm7", "Dm7♭5"]),
        ("Am", ["Am", "Bdim", "C", "Dm", "Em", "E", "F", "G", "G♯dim"], ["Am7", "Bm7♭5", "Cmaj7", "Dm7", "Em7", "E7", "Fmaj7", "G7", "G♯dim7"]),
        ("F♯m", ["F♯m", "G♯dim", "A", "Bm", "C♯m", "C♯", "D", "E", "E♯dim"], ["F♯m7", "G♯m7♭5", "Amaj7", "Bm7", "C♯m7", "C♯7", "Dmaj7", "E7", "E♯dim7"]),
    ]) func theChordsOfAKey(_ key: String, _ triads: [String], _ sevenths: [String]) {
        let own = charts(key)
        #expect(own.places.map { $0.triad.symbol(in: own.key) } == triads)
        #expect(own.places.map { $0.seventh.symbol(in: own.key) } == sevenths)
    }
    @Test func theirNumerals() {
        #expect(charts("G").places.map(\.triad.text) == ["I", "ii", "iii", "IV", "V", "vi", "vii°"])
        #expect(charts("Gm").places.map(\.triad.text) == ["i", "ii°", "♭III", "iv", "v", "V", "♭VI", "♭VII", "vii°"])
    }

    /// In any position, with the seventh or the ninth of the key; not with a note from outside of it.
    @Test(arguments: [
        ("C", [60, 64, 67], "I"), ("C", [65, 69, 74], "ii"), ("C", [62, 65, 69, 72, 76], "ii"), ("C", [55, 59, 62, 65], "V"), ("C", [59, 62, 65], "vii°"), ("C", [59, 62, 65, 69], "vii°"),
        ("C", [62, 66, 69, 72], nil), ("C", [60, 64, 67, 70], nil), ("C", [60, 65, 67], nil), ("C", [60, 67], nil), ("C", [60], nil),
        ("Am", [64, 68, 71, 74], "V"), ("Am", [64, 67, 71], "v"), ("Am", [56, 59, 62, 65], "vii°"), ("Am", [59, 62, 65, 68], "vii°"), ("Am", [65, 68, 71, 74], "vii°"), ("Am", [57, 60, 63, 66], nil), ("C", [59, 62, 65, 68], nil), ("Am", [59, 62, 65, 69], "ii°"), ("Am", [56, 59, 62], "vii°"), ("Am", [55, 59, 62], "♭VII"), ("Am", [57, 61, 64], nil), ("E♭", [63, 67, 70], "I"),
    ] as [(String, [Int], String?)]) func aPlayedChordLightsItsPlace(_ key: String, _ keys: [Int], _ numeral: String?) {
        let own = charts(key), lit = own.places.filter { own.isPlayed($0, Chord.named(keys)) }.map(\.triad.text)
        #expect(lit == (numeral.map { [$0] } ?? []))
    }

    // MARK: The scales

    @Test(arguments: [
        ("C", "major", "C D E F G A B", "1 2 3 4 5 6 7"), ("A♭", "major", "A♭ B♭ C D♭ E♭ F G", "1 2 3 4 5 6 7"), ("G♯m", "harmonic", "G♯ A♯ B C♯ D♯ E F𝄪", "1 2 ♭3 4 5 ♭6 7"), ("D", "dorian", "D E F G A B C", "1 2 ♭3 4 5 6 ♭7"),
        ("F♯", "lydian", "F♯ G♯ A♯ B♯ C♯ D♯ E♯", "1 2 3 ♯4 5 6 7"), ("E♭", "minorPentatonic", "E♭ G♭ A♭ B♭ D♭", "1 ♭3 4 5 ♭7"), ("C", "minorBlues", "C E♭ F F♯ G B♭", "1 ♭3 4 ♯4 5 ♭7"), ("C", "altered", "C D♭ E♭ F♭ G♭ A♭ B♭", "1 ♭2 ♭3 ♭4 ♭5 ♭6 ♭7"),
    ]) func theNotesOfAScale(_ key: String, _ scale: String, _ names: String, _ numbers: String) {
        var own = charts(key)
        own.choose(scale: scale)
        #expect(own.degrees.map(\.note.name).joined(separator: " ") == names && own.degrees.map(\.number).joined(separator: " ") == numbers)
    }
    /// Only melodic minor has other keys on its way down; the blues only writes the same key otherwise.
    @Test func theWayDown() {
        var own = charts("Am")
        own.choose(scale: "melodic")
        #expect(own.degrees.map(\.note.name) == ["A", "B", "C", "D", "E", "F♯", "G♯"] && own.down?.map(\.note.name) == ["G", "F", "E", "D", "C", "B", "A"])
        #expect(FreeCharts.scales.filter { own.choose(scale: $0.id); return own.down != nil }.map(\.id) == ["melodic"])
    }
    /// On each tonic every scale can be written: the keys go up, and no note has more than two signs.
    @Test func everyScaleOnEveryTonic() {
        for key in (0..<30).map(MusicKey.init) {
            for scale in FreeCharts.scales {
                let own = FreeCharts.degrees(scale.steps, from: key.tonic), keys = own.map(\.note.key)
                #expect(own.allSatisfy { abs($0.note.alter) <= 2 } && keys == keys.sorted() && Set(keys).count == keys.count && keys.last! < key.tonic.key + 12, "\(key.name) \(scale.id)")
            }
        }
    }

    // MARK: The drawn keys

    @Test func keysFromWhiteToWhite() {
        #expect(DrawnKeys(60, 72).whites == [60, 62, 64, 65, 67, 69, 71, 72] && DrawnKeys(61, 73).keys == 60...74)
    }
    @Test func aBlackKeyLiesOverTheEdge() {
        let own = DrawnKeys(60, 72), white = own.box(62), black = own.box(61)
        #expect(own.box(60).x == 0 && abs(own.box(72).x + own.box(72).width - 1) < 0.0001)
        #expect(abs(black.x + black.width / 2 - white.x) < 0.0001 && black.width < white.width && black.height < 1 && white.height == 1)
    }

    // MARK: The chord shapes

    @Test func theShapesAreTheUsualChords() {
        let all = FreeCharts().shapes.map(\.type.rawValue)
        #expect(all.count == 12 && all[0] == "" && Set(all).isSuperset(of: ["", "m", "7", "maj7", "m7", "m7♭5", "dim7", "6"]))
    }
    /// The rest is one tap away, and the usual ones stay first.
    @Test func allKindsOfChordsCanBeShown() {
        var own = FreeCharts()
        let usual = own.shapes.map(\.symbol)
        own.turnKinds()
        let all = own.shapes.map(\.symbol)
        #expect(Array(all.prefix(12)) == usual && Set(all).count == all.count && Set(all).isSuperset(of: ["C5", "C13", "Csus2", "C7♯9", "Cm(maj7)", "C6/9"]) && all.count == ChordType.allCases.count)
        own.turnKinds()
        #expect(own.shapes.map(\.symbol) == usual)
    }
    @Test func aShapeFromANote() {
        var own = FreeCharts()
        own.choose(root: 7)
        #expect(own.shapes.first { $0.type.rawValue == "7" }?.notes.map(\.name) == ["G", "B", "D", "F"])
        own.choose(root: 10)
        #expect(own.shapes.first { $0.type.rawValue == "m7" }?.notes.map(\.name) == ["B♭", "D♭", "F", "A♭"])
    }
    @Test func onlyTheShapeThatIsPlayedLightsUp() {
        var own = FreeCharts()
        own.choose(root: 2)
        func lit(_ keys: Int...) -> [String] { own.shapes.filter { own.isPlayed($0, Chord.named(keys), keys) }.map(\.symbol) }
        #expect(lit(62, 65, 69) == ["Dm"] && lit(65, 69, 74) == ["Dm"] && lit(62, 65, 69, 72) == ["Dm7"] && lit(60, 64, 67).isEmpty && lit(62).isEmpty)
    }

    /// The same keys can have another name over that bass: the shape lights up all the same. Without its fifth C7 keeps its name.
    @Test(arguments: [(0, [60, 64, 67, 69], "C6"), (9, [57, 60, 64, 67], "Am7"), (0, [63, 66, 69, 72], "Cdim7"), (0, [60, 64, 70], "C7"), (0, [64, 67, 72], "C")]) func aShapeIsKnownByItsKeys(_ root: Int, _ keys: [Int], _ name: String) {
        var own = FreeCharts()
        own.choose(root: root)
        #expect(own.shapes.filter { own.isPlayed($0, Chord.named(keys), keys) }.map(\.symbol) == [name])
    }

    // MARK: The intervals

    @Test(arguments: [
        ([60, 61], "Minor second"), ([60, 62], "Major second"), ([60, 63], "Minor third"), ([64, 60], "Major third"), ([60, 65], "Perfect fourth"), ([60, 66], "Tritone"), ([60, 67], "Perfect fifth"), ([60, 68], "Minor sixth"),
        ([60, 69], "Major sixth"), ([60, 70], "Minor seventh"), ([60, 71], "Major seventh"), ([60, 72], "Octave"), ([60, 73], "Minor second and an octave"), ([60, 76], "Major third and an octave"), ([48, 72], "2 octaves"), ([48, 79], "Perfect fifth and 2 octaves"),
        ([21, 108], "Minor third and 7 octaves"), ([60], nil), ([60, 64, 67], nil), ([], nil),
    ] as [([Int], String?)]) func theNameOfTwoKeys(_ keys: [Int], _ words: String?) { #expect(FreeCharts.words(keys) == words) }

    @Test func anIntervalFromTheTonic() {
        func examples(_ key: String) -> [String] { let own = charts(key); return FreeCharts.distances.map(own.example) }
        #expect(examples("C") == ["C–D♭", "C–D", "C–E♭", "C–E", "C–F", "C–F♯, C–G♭", "C–G", "C–A♭", "C–A", "C–B♭", "C–B", "C–C"])
        #expect(examples("A").prefix(5) == ["A–B♭", "A–B", "A–C", "A–C♯", "A–D"])
    }
    @Test func eachIntervalCanBeWrittenInEachKey() {
        for key in (0..<30).map(MusicKey.init) {
            var own = FreeCharts()
            own.choose(key)
            #expect(FreeCharts.distances.allSatisfy { !own.example($0).isEmpty })
        }
    }
}
