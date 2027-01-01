import Foundation
import Testing

/// The names and signs of notes, lengths and pieces, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
/// Minor scales: https://viva.pressbooks.pub/openmusictheory/chapter/minor-scales/. Wikipedia: en.wikipedia.org, by the name of the page.
@MainActor struct TaughtSpellingTests {
    init() { begin() }

    typealias Spot = Engraving.Spot

    // MARK: The leading note of minor

    /// Open Music Theory, Minor scales: harmonic minor has the raised 7, a half step below the tonic and on the letter before it. From seven flats to seven sharps.
    private nonisolated static let leading: [(tonic: String, sharps: Int, key: Int, name: String)] = [
        ("A♭", -7, 67, "G"), ("E♭", -6, 62, "D"), ("B♭", -5, 69, "A"), ("F", -4, 64, "E"), ("C", -3, 71, "B"), ("G", -2, 66, "F♯"), ("D", -1, 61, "C♯"), ("A", 0, 68, "G♯"),
        ("E", 1, 63, "D♯"), ("B", 2, 70, "A♯"), ("F♯", 3, 65, "E♯"), ("C♯", 4, 60, "B♯"), ("G♯", 5, 67, "F𝄪"), ("D♯", 6, 62, "C𝄪"), ("A♯", 7, 69, "G𝄪")]

    @Test(arguments: leading) func theLeadingNoteStandsOnItsOwnLetter(_ own: (tonic: String, sharps: Int, key: Int, name: String)) {
        let pitch = Sheet.Pitch(key: own.key, sharps: own.sharps, isMinor: true)
        #expect(Sheet.Event(pitches: [pitch]).name == own.name && pitch.key == own.key, "\(own.tonic) minor")
        #expect(MusicKey(rawValue: own.sharps + 22).written(own.key).note.name == own.name, "\(own.tonic) minor")
    }
    /// The same page: melodic minor going up has the raised 6, too; natural minor, and melodic minor going down, have the 6 and 7 of the signature.
    @Test(arguments: [(-1, 71, "B"), (0, 66, "F♯"), (-2, 64, "E"), (4, 70, "A♯"), (-1, 70, "B♭"), (-1, 60, "C"), (0, 65, "F"), (4, 69, "A")]) func theSixthInMinor(_ sharps: Int, _ key: Int, _ name: String) {
        #expect(Sheet.Event(pitches: [Sheet.Pitch(key: key, sharps: sharps, isMinor: true)]).name == name)
    }

    // MARK: What a wrong key is called

    /// A line in quarters and a half, whose second note is the one that is missed.
    private func said(_ notes: String, _ sharps: Int, isMinor: Bool, double: Bool = false, by shift: Int = 0, _ wanted: Int, _ struck: Int) throws -> [String] {
        var page = sheet([(0, notes)], sharps: sharps), settings = Settings()
        page.isMinor = isMinor
        if double { page.bars[0].voices[0].events[1].pitches[0].alter = 2 }
        (settings.options.transposes, settings.options.shift) = (shift != 0, shift)
        let own = Passage(try page.engraved(theEngraver, tolerant: true).piece, settings, tempo: 60, extract: ("x", "", 1))
        own.bars = page.begins
        own.schedule(start: 100, tick: own.pace)
        let right = exact(own)
        try #require(right.contains { $0.key == wanted + shift })
        play(own, right.map { $0.key == wanted + shift ? Hit(key: struck + shift, on: $0.on, off: $0.off) : $0 })
        return own.reasons.flatMap(\.info)
    }
    /// The page has the raised 7 (Open Music Theory, Minor scales); Wikipedia, Blues scale: the lowered 7 of C is B♭. Both notes are named as they are written.
    @Test(arguments: [("D5:4 C#5:4 D5:2", -1, true, false, 73, 69, "A played instead of C♯"), ("G4:4 F#4:4 G4:2", -2, true, false, 66, 62, "D played instead of F♯"), ("F#4:4 E#4:4 F#4:2", 3, true, false, 65, 61, "C♯ played instead of E♯"),
                      ("G#4:4 F#4:4 G#4:2", 5, true, true, 67, 63, "D♯ played instead of F𝄪"), ("C5:4 Bb4:4 C5:2", 0, false, false, 70, 67, "G played instead of B♭"), ("D5:4 C#5:4 D5:2", -1, true, false, 73, 72, "C♮ played instead of C♯")])
    func aWrongKeyIsNamedAsThePageWrites(_ notes: String, _ sharps: Int, _ isMinor: Bool, _ double: Bool, _ wanted: Int, _ struck: Int, _ words: String) throws {
        let all = try said(notes, sharps, isMinor: isMinor, double: double, wanted, struck)
        #expect(all == [words], "\(all)")
    }
    /// A whole step up, D minor is E minor, and its raised 7 is D♯. A half step down it is C♯ minor with B♯ (Open Music Theory, Minor scales).
    @Test(arguments: [(2, "B played instead of D♯ (written C♯)"), (-1, "G♯ played instead of B♯ (written C♯)")]) func inAnotherKeyItHasTheNameThere(_ shift: Int, _ words: String) throws {
        let all = try said("D5:4 C#5:4 D5:2", -1, isMinor: true, by: shift, 73, 69)
        #expect(all == [words], "\(all)")
    }

    // MARK: Chords that were played

    /// Open Music Theory, Minor scales and Seventh chords: V7 of minor has the raised 7 as its third, a letter of its own: A C♯ E G, D F♯ A C, C♯ E♯ G♯ B.
    @Test(arguments: [([[50, 57, 62, 65], [43, 58, 62, 67], [49, 57, 64, 67], [50, 57, 62, 65]], ["Dm", "Gm", "A7/C♯", "Dm"]), ([[43, 58, 62, 67], [48, 55, 60, 63], [42, 57, 60, 62], [43, 58, 62, 67]], ["Gm", "Cm", "D7/F♯", "Gm"]),
                      ([[42, 57, 61, 66], [47, 54, 59, 62], [41, 56, 59, 61], [42, 57, 61, 66]], ["F♯m", "Bm", "C♯7/E♯", "F♯m"])]) func ownChordsHaveTheirLetters(_ chords: [[Int]], _ names: [String]) throws {
        var own = OwnChords()
        for (place, keys) in chords.enumerated() {
            for key in keys { own.key(key, true, Double(place)) }
            for key in keys { own.key(key, false, Double(place) + 0.5) }
        }
        #expect(own.names == names)
        // The bass of the third one, on the page.
        let bass = try #require(names[2].split(separator: "/").last), page = own.sheet(every: false)
        #expect(page.bars[1].voices.filter { $0.staff == 1 }.flatMap(\.events).compactMap { $0.pitches.min { $0.key < $1.key } }.first.map { Sheet.Event(pitches: [$0]).name } == String(bass))
    }

    // MARK: The note editor

    /// Wikipedia, D minor: "D E F G A B♭ C♯ D". Played to the metronome on a page that is set to D minor.
    @Test func whatIsPlayedInMinorHasItsLeadingNote() {
        var page = sheet([(0, "r:1")], sharps: -1)
        page.isMinor = true
        page.write(played: [(62, 0.0), (61, 480), (62, 960), (70, 1440)].map { Sheet.Played(key: $0.0, on: $0.1, off: $0.1 + 480) }, from: 0)
        #expect(page.bars[0].voices[0].events.map(\.name) == ["D", "C♯", "D", "B♭"])
    }
    /// Dolmetsch, https://www.dolmetsch.com/musictheory15.htm: rests "make clear the rhythmic structure of the bar"; https://musictheory.pugetsound.edu/mt21c/CommonRhythmicNotationErrors.html: notation shows "where the beginning of each beat occurs",
    /// and a syncopation over the third beat "involves ties across those strong beats". An eighth on 1 and the next note on 4; then a note of two beats from the second half of 2 on.
    @Test(arguments: [([(0.0, 240.0), (1440, 1920)], ["8", "8 rest", "4 rest", "4 rest", "4"]), ([(720, 1680), (1680, 1920)], ["4 rest", "8 rest", "8 tied", "4.", "8"])]) func theBeatsAreSeen(_ played: [(Double, Double)], _ written: [String]) {
        var page = sheet([(0, "r:1")])
        page.write(played: played.map { Sheet.Played(key: 72, on: $0.0, off: $0.1) }, from: 0)
        #expect(page.bars[0].voices[0].events.map { one in
            "\(one.length.type)" + (one.length.dots > 0 ? "." : "") + (one.pitches.isEmpty ? " rest" : one.pitches[0].isTied ? " tied" : "")
        } == written)
    }

    /// Wikipedia, Mordent: "the note above (the upper mordent) or below (the lower mordent)"; Ornament (music): a turn is "the note above the one indicated, the note itself, the note below …, and the note itself again", an inverted one begins below.
    /// In MusicXML the lower mordent is "mordent", the upper one "inverted-mordent". Whichever sign was tapped.
    @Test(arguments: [("C5:16 B4:16 C5:8", "mordent"), ("C5:16 D5:16 C5:8", "inverted-mordent")]) func aMordentGoesWhereItsNotesGo(_ notes: String, _ sign: String) throws {
        for tapped in ["mordent", "inverted-mordent"] {
            let own = try #require(Sheet.meant(events(notes), tapped, MusicKey(rawValue: 7)))
            #expect(own.id == sign && own.pitches.map(\.key) == [72] && own.more.isEmpty, "\(tapped) tapped")
        }
    }
    @Test(arguments: [("D5:16 C5:16 B4:16 C5:16", "turn"), ("B4:16 C5:16 D5:16 C5:16", "inverted-turn")]) func aTurnGoesWhereItsNotesGo(_ notes: String, _ sign: String) throws {
        for tapped in ["turn", "inverted-turn"] {
            let own = try #require(Sheet.meant(events(notes), tapped, MusicKey(rawValue: 7)))
            #expect(own.id == sign && own.pitches.map(\.key) == [72] && own.more.isEmpty, "\(tapped) tapped")
        }
    }
    /// Wikipedia, Double sharp: F𝄪 is the raised 7 of G♯ minor, no F♯ and no G.
    @Test func aDoubleSharpIsNamed() {
        var page = sheet([(0, "G#4:4 F#4:4 G#4:2")], sharps: 5)
        page.bars[0].voices[0].events[1].pitches[0].alter = 2
        page.bars[0].voices[0].events[1].pitches[0].finger = "3"
        let all = Pick(Set((0..<3).map { Spot(bar: 0, voice: 0, event: $0, pitch: 0) }))
        #expect(page.standing(all).map(\.name) == ["Finger 3 at F𝄪"])
    }

    // MARK: Bars and pieces by name

    /// Wikipedia, Bar (music): "When the piece begins with an anacrusis …, 'bar 1' or 'm. 1' is the following bar". So the fifth bar of the file is bar 4.
    @Test(arguments: [(true, "bar 4"), (false, "bar 5")]) func theUpbeatHasNoNumber(_ hasUpbeat: Bool, _ name: String) throws {
        let left = Array(repeating: "C3:8 G3:8 E3:8 G3:8 C3:8 G3:8 E3:8 G3:8", count: 4).joined(separator: " | ")
        let piece = Scores.piece((hasUpbeat ? "G4:4" : "G4:1") + " | C5:1 | C5:1 | C5:1 | C5:1", (hasUpbeat ? "r:4" : "r:1") + " | " + left) { if hasUpbeat { $0.sheet.bars[0].ticks = 480 } }
        let desk = PieceDesk(piece.id, try Scores.course(), Player())
        desk.choose(4..<5)
        desk.use(try #require(desk.accompaniment))
        #expect(desk.message?.hasPrefix("The left hand of \(name) now comes in ") == true, "\(desk.message ?? "nothing")")
    }

    /// Wikipedia, Early modern period: "c. 1500 – c. 1800"; Modernism (music): "from about 1890 to 1930". The music from Satie to Bartók is of the early 20th century.
    @Test func debussyIsNotEarlyModern() {
        #expect(["Early modern", "Baroque", "Romantic"].map(Reading.title) == ["Early 20th century", "Baroque", "Romantic"])
    }

    /// Wikipedia, Piano Sonata No. 8 (Beethoven): the Adagio cantabile is "in A♭ major", the sonata in C minor. A title with both words names no key.
    @Test(arguments: [("Adagio cantabile", "Piano Sonata in C minor", []), ("Prelude in C minor", "", ["minor"]), ("Minuet in G major", "Suite in C minor", ["major"]), ("24 Preludes in all major and minor keys", "", [])])
    func aPieceIsMinorByItsOwnTitle(_ title: String, _ set: String, _ modes: [String]) throws {
        let list = made(composers: [["name": "Beethoven", "given": "Ludwig van"]], works: [["id": "one", "c": 0, "t": title, "of": set]])
        #expect(list.tags(of: try #require(list.works.first)).filter { $0.group == .mode }.map(\.value) == modes)
    }
    /// Wikipedia, Cantabile: "in a singing style". An aria is sung; "aria" is a part of "variations" and "Hungarian", too, which say nothing of it.
    @Test(arguments: [("Aria", true), ("Adagio cantabile", true), ("32 Variations in C minor", false), ("Hungarian Rhapsody No. 2", false), ("Dance in Bulgarian Rhythm No. 153", false)]) func whatIsToSing(_ title: String, _ isSung: Bool) throws {
        let list = made(composers: [["name": "Beethoven", "given": "Ludwig van"]], works: [["id": "one", "c": 0, "t": title, "era": 1]])
        #expect(PieceAim.cantabile.holds(try #require(list.works.first)) == isSung)
    }
    /// Wikipedia, Lyric Pieces: 66 short pieces of every kind, among them Halling and March of the Dwarfs; the name asks for no free tempo. Wikipedia, Tempo rubato: Chopin wrote the word in mazurkas and a nocturne.
    @Test(arguments: [("Halling, Lyric Pieces", [], false), ("Mazurka in F-sharp minor", ["mazurka"], true)] as [(String, [String], Bool)]) func whatIsFreeInTime(_ title: String, _ tags: [String], _ isFree: Bool) throws {
        let list = made(composers: [["name": "Grieg", "given": "Edvard"]], works: [["id": "one", "c": 0, "t": title, "era": 2, "tags": tags]])
        #expect(PieceAim.rubato.holds(try #require(list.works.first)) == isFree)
    }
}
