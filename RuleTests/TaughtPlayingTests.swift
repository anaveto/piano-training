import Foundation
import Testing

/// How music is played and how playing is judged, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
/// Dolmetsch: https://www.dolmetsch.com/musictheory21.htm (loudness and touch) and musictheory23.htm (ornaments). Wikipedia: en.wikipedia.org, by the name of the page.
@MainActor struct TaughtPlayingTests {
    init() { begin() }

    /// The line at 60 beats a minute, where a quarter lasts a second, with more marks at some notes and signs of loudness at some ticks.
    private func line(_ notes: String, marks: [Int: Set<String>] = [:], signs: [(String, Int)] = [], sharps: Int = 0) -> Sheet {
        var own = sheet([(0, notes)], sharps: sharps)
        for (event, names) in marks { own.bars[0].voices[0].events[event].marks.formUnion(names) }
        own.bars[0].signs = signs.map { Sheet.Sign(name: $0.0, staff: 0, tick: $0.1) }
        return own
    }
    /// What Listen plays.
    private func heard(_ sheet: Sheet) -> [Sheet.Sounding] { sheet.sounding(tempo: 60).sorted { ($0.on, $0.key) < ($1.on, $1.key) } }
    private func passage(_ sheet: Sheet, tempo: Int = 60, style: String = "", strict: Strict? = nil, _ change: (inout Settings) -> Void = { _ in }) throws -> Passage {
        var settings = Settings()
        change(&settings)
        let own = Passage(try sheet.engraved(theEngraver, tolerant: true).piece, settings, tempo: tempo, extract: ("x", style, 1), strict: strict)
        own.bars = sheet.begins
        own.schedule(start: 100, tick: own.pace)
        return own
    }
    /// The color of the note with this key that begins at the tick.
    private func mark(_ own: Passage, _ key: Int, at tick: Int) -> Mark? {
        own.piece.notes.indices.first { own.piece.notes[$0].key == key && own.piece.notes[$0].start == tick && own.piece.notes[$0].end > tick && own.piece.notes[$0].touch != .grace }.flatMap { own.marks[$0] }
    }

    // MARK: Ornaments

    /// Dolmetsch: "for an undotted principal note, the appoggiatura, as performed, takes half its value", "for a dotted principal note … two thirds its value", and it "is always played on the beat".
    @Test(arguments: [("C5:4 A4:8g G4:4 C5:2", 0.5), ("C5:4 A4:8g G4:2 C5:4", 1.0), ("C5:4 A4:8g G4:4. C5:4.", 1.0)]) func aLongGraceNoteIsHeard(_ notes: String, _ takes: Double) throws {
        let all = heard(line(notes, marks: [1: ["long"]]))
        #expect(all.map(\.key) == [72, 69, 67, 72])
        #expect(abs(all[1].on - 1) < 0.001 && abs(all[2].on - (1 + takes)) < 0.001, "\(all)")
    }
    /// The main note is right where the appoggiatura puts it, and on its written beat; in between it is neither.
    @Test(arguments: [("C5:4 A4:8g G4:4 C5:2", 60, 0.5, Mark.right), ("C5:4 A4:8g G4:4 C5:2", 60, 0, .right), ("C5:4 A4:8g G4:4 C5:2", 60, 0.25, .off), ("C5:4 A4:8g G4:4 C5:2", 120, 0.25, .right),
                      ("C5:4 A4:8g G4:4. C5:4.", 60, 1, .right), ("C5:4 A4:8g G4:4. C5:4.", 60, 0.5, .off)]) func aLongGraceNoteMovesItsNote(_ notes: String, _ tempo: Int, _ late: Double, _ color: Mark) throws {
        let own = try passage(line(notes, marks: [1: ["long"]]), tempo: tempo), on = own.start + 480 * own.tick
        play(own, exact(own).flatMap { $0.key != 67 ? [$0] : (late > 0 ? [Hit(key: 69, on: on, off: on + late)] : []) + [Hit(key: 67, on: on + late, off: $0.off)] })
        #expect(mark(own, 67, at: 480) == color, "\(own.reasons.map(\.info))")
        #expect(own.extras.isEmpty && mark(own, 72, at: 0) == .right)
    }

    /// A small note is long only by itself and where the file gives it its time ("steal-time-following": "for the grace note playback, as for appoggiaturas", MusicXML 4.0, "grace"). Without that, with a stroke, or
    /// with a second small note beside it, it comes before the beat, and the main note is right on its beat alone. Written to a file and read again.
    @Test(arguments: [("C5:4 A4:8g G4:4 C5:2", ["long"], true), ("C5:4 A4:8g G4:4 C5:2", [], false), ("C5:4 A4:8g G4:4 C5:2", ["slash"], false), ("C5:4 A4:16g B4:16g G4:4 C5:2", ["long"], false), ("C5:4 A4:16g B4:16g G4:4 C5:2", [], false)]
        as [(String, Set<String>, Bool)]) func whichSmallNotesAreLong(_ notes: String, _ marks: Set<String>, _ isLong: Bool) throws {
        let small = notes.split(separator: " ").indices.filter { notes.split(separator: " ")[$0].hasSuffix("g") }
        let music = try Sheet(file: line(notes, marks: Dictionary(uniqueKeysWithValues: small.map { ($0, marks) })).file())
        #expect(music.bars[0].voices[0].events.filter(\.isGrace).count == small.count)
        #expect(abs(try #require(heard(music).first { $0.key == 67 }).on - (isLong ? 1.5 : 1)) < 0.001)
        for (late, isRight) in [(0.0, true), (0.5, isLong)] {
            let own = try passage(music), on = own.start + 480 * own.tick
            play(own, exact(own).map { $0.key == 67 ? Hit(key: 67, on: on + late, off: $0.off) : $0 })
            #expect((mark(own, 67, at: 480) == .right) == isRight, "\(late) s late")
        }
    }

    /// Wikipedia, "Accidental": a sign applies to the following notes on its line "for the remainder of the measure". Dolmetsch: the other note of an ornament comes from the key signature
    /// unless a sign stands at the ornament. Where the two differ both are right, and Listen plays one of them.
    @Test(arguments: [("F#5:4 E5:2 C5:4", 0, [77, 78]), ("F5:4 E5:2 C5:4", 1, [77, 78]), ("C5:4 E5:2 C5:4", 0, [77]), ("C5:4 E5:2 C5:4", 1, [78])]) func theKeyBesideAnOrnament(_ notes: String, _ sharps: Int, _ right: [Int]) throws {
        let music = line(notes, marks: [1: ["trill-mark"]], sharps: sharps), others = Set(heard(music).filter { $0.on > 0.99 && $0.on < 2.99 }.map(\.key)).subtracting([76])
        #expect(others.count == 1 && others.isSubset(of: right), "Listen: \(others)")
        for other in [77, 78] {
            let own = try passage(music), on = own.start + 480 * own.tick
            play(own, exact(own).flatMap { hit in hit.key != 76 ? [hit] : (0..<8).map { Hit(key: $0 % 2 == 0 ? 76 : other, on: on + 0.25 * Double($0), off: on + 0.25 * Double($0) + 0.24) } })
            #expect((mark(own, 76, at: 480) == .right) == right.contains(other), "\(other)")
        }
    }

    /// Wikipedia, "Tremolo": three strokes for thirty-seconds "except on notes which already have beams or flags: quavers then take two slashes, and semiquavers take one".
    @Test(arguments: [("C5:4 r:4 r:2", "tremolo-3", 8), ("C5:8 r:8 r:4 r:2", "tremolo-2", 4), ("C5:16 r:16 r:8 r:4 r:2", "tremolo-1", 2), ("C5:8 r:8 r:4 r:2", "tremolo-1", 2), ("C5:2 r:2", "tremolo-1", 4)])
    func strokesOfATremoloWithFlags(_ notes: String, _ sign: String, _ strikes: Int) { #expect(heard(line(notes, marks: [0: [sign]])).count == strikes) }

    // MARK: Touch

    /// Dolmetsch: staccato "only half its written length", portato under a slur "three-quarters of their written duration", staccatissimo "one quarter of its time value". A dot with a line is portato, too.
    @Test(arguments: [("C5:4' D5:4' E5:4' F5:4'", [], 0.5), ("C5:4'( D5:4' E5:4' F5:4')", [], 0.75), ("C5:4'- D5:4'- E5:4'- F5:4'-", [], 0.75), ("C5:4 D5:4 E5:4 F5:4", ["detached-legato"], 0.75),
                      ("C5:4 D5:4 E5:4 F5:4", ["staccatissimo"], 0.25), ("C5:4 D5:4 E5:4 F5:4", ["spiccato"], 0.25), ("C5:4( D5:4 E5:4 F5:4)", [], 1)] as [(String, Set<String>, Double)]) func howLongATouchSounds(_ notes: String, _ marks: Set<String>, _ seconds: Double) {
        let all = heard(line(notes, marks: Dictionary(uniqueKeysWithValues: (0..<4).map { ($0, marks) })))
        #expect(all.count == 4 && all.allSatisfy { abs($0.off - $0.on - seconds) < 0.001 }, "\(all.map { $0.off - $0.on })")
    }

    /// MusicXML: spiccato is "a stroke articulation, as opposed to a dot or a wedge"; SMuFL has the dot as E4A2 and E4A3, the wedge as E4A8 and E4A9, the stroke as E4AA and E4AB.
    @Test(arguments: [("staccato", Set(0xE4A2...0xE4A3)), ("staccatissimo", Set(0xE4A8...0xE4A9)), ("spiccato", Set(0xE4AA...0xE4AB))]) func eachShortTouchHasItsSign(_ mark: String, _ signs: Set<Int>) throws {
        let drawn = try line("C5:4 D5:4 E5:4 F5:4", marks: [0: [mark]]).engraved(theEngraver, tolerant: true).piece.lines.flatMap { $0.glyphs.map(\.code) }.filter { (0xE4A0...0xE4AF).contains($0) }
        #expect(drawn.count == 1 && signs.isSuperset(of: drawn), "\(drawn.map { String($0, radix: 16) })")
    }

    /// Wikipedia, "Staccato": "separated from the note that may follow by silence". Held up to the next note it is never right, however fast; shorter it is.
    @Test(arguments: [40, 60, 100, 120, 160, 208], [(0.5, Mark.right), (1, .off)]) func staccatoIsNeverJoined(_ tempo: Int, _ held: (share: Double, color: Mark)) throws {
        let own = try passage(line("C5:16' D5:16' E5:16' F5:16' G5:4' F5:4' r:4"), tempo: tempo)
        play(own, exact(own).map { Hit(key: $0.key, on: $0.on, off: $0.on + held.share * ($0.off - $0.on)) })
        for (key, tick) in [(72, 0), (74, 120), (76, 240), (79, 480)] { #expect(mark(own, key, at: tick) == held.color, "\(key)") }
    }

    /// Wikipedia, "Arpeggio": the notes of a rolled chord go from the lowest to the highest. In Scales and exercises that is asked, in real pieces not.
    @Test(arguments: [("up", [0, 0.05, 0.1], [Mark.right, .right, .right]), ("down", [0.1, 0.05, 0], [.right, .off, .off]), ("the middle last", [0, 0.1, 0.05], [.right, .right, .off]), ("together", [0, 0.003, 0.005], [.right, .off, .off])])
    func rolledFromTheLowestNoteUp(_ name: String, _ after: [Double], _ colors: [Mark]) throws {
        let music = line("C4+E4+G4:2 C4+E4+G4:2", marks: [0: ["arpeggiate"], 1: ["arpeggiate"]]), keys = [60, 64, 67]
        for isExercise in [true, false] {
            let own = try passage(music, style: isExercise ? Subject.technique.title : "", strict: isExercise ? Strict() : nil)
            play(own, [0, 960].flatMap { tick in keys.indices.map { Hit(key: keys[$0], on: own.start + Double(tick) * own.tick + after[$0], off: own.start + Double(tick + 950) * own.tick) } })
            for tick in [0, 960] { #expect(keys.map { mark(own, $0, at: tick) } == (isExercise ? colors : [.right, .right, .right]), "\(tick)") }
            #expect(own.reasons.allSatisfy { $0.info.joined().contains("not rolled from the lowest note up") })
        }
    }
    /// The same as the app gives it, from its own notes: who rolls each chord upwards has all of it right, who strikes it at once has not.
    @Test(arguments: [false, true]) func rolledChordsAsAnExercise(_ atOnce: Bool) throws {
        let own = try Sitting(.technique, by: #""materials":["M"],"tempo":60,"forms":["Block chords"],"keys":[7],"drill":{"octaves":1,"figure":1,"touch":"Rolled chords"}"#)
        if atOnce {
            own.hand.change = { number, tick, _, hit in
                let passage = own.reader.passages[number], chord = passage.piece.notes.filter { $0.key > 0 && $0.start <= tick }.map(\.start).max()!
                return [Hit(key: hit.key, on: passage.start + passage.sounds(chord) * passage.tick, off: hit.off)]
            }
        }
        let report = try own.report("% right")
        #expect(report.contains(": 100% right") == !atOnce, "\(report)")
    }

    // MARK: Loudness

    /// Wikipedia, "Dynamics (music)": fp "denotes a forte followed immediately by piano", pf "abbreviates poco forte, translating to 'a little loud'". Dolmetsch: sfp is "sforzato or sforzando immediately
    /// dropping to piano", sf "sforzato: force". As loud as the first settings strike: p 44, mf 68, f 82 of 127, an accent 16 more, a little loud between mf and f.
    @Test(arguments: [("fp", [44, 82, 44, 44]), ("mfp", [44, 68, 44, 44]), ("ffp", [44, 96, 44, 44]), ("pf", [44, 75, 75, 75]), ("f", [44, 82, 82, 82]), ("sff", [44, 60, 44, 44]), ("sf", [44, 60, 44, 44])])
    func lettersAreHeard(_ name: String, _ steps: [Int]) { #expect(heard(line("C5:4 D5:4 E5:4 F5:4", signs: [("p", 0), (name, 480)])).map(\.velocity) == steps) }
    @Test(arguments: [("sfp", [82, 98, 44, 44]), ("sfpp", [82, 98, 32, 32]), ("sfz", [82, 98, 82, 82])]) func lettersAfterForte(_ name: String, _ steps: [Int]) {
        #expect(heard(line("C5:4 D5:4 E5:4 F5:4", signs: [("f", 0), (name, 480)])).map(\.velocity) == steps)
    }
    /// The same letters as they are judged, where "Dynamics" counts.
    @Test(arguments: [("fp", [82, 44, 44, 44], true), ("fp", [44, 44, 44, 44], false), ("fp", [82, 82, 82, 82], false), ("mfp", [68, 44, 44, 44], true), ("pf", [75, 75, 75, 75], true), ("pf", [32, 32, 32, 32], false)])
    func lettersAreJudged(_ name: String, _ steps: [Int], _ isRight: Bool) throws {
        let own = try passage(line("C5:4 D5:4 E5:4 F5:4", signs: [(name, 0)])) { $0.options.dynamics = .counted }
        play(own, zip(exact(own), steps).map { Hit(key: $0.key, on: $0.on, off: $0.off, vel: $1) })
        _ = own.express(touch: 0)
        #expect(own.expressed.count > 0 && (own.expressed.right == own.expressed.count) == isRight, "\(own.expressed)")
        #expect(own.isClean == isRight)
    }
    /// fp: loud, and soft at once after it. A hairpin that begins there goes out from that soft, so it grows from the second note on.
    @Test(arguments: [([82, 44, 50, 56, 62, 68, 74, 80], true), ([82, 82, 82, 82, 82, 82, 82, 82], false)]) func louderAgainAfterFortepiano(_ loud: [Int], _ isRight: Bool) throws {
        var music = line("C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8 | G5:4 G5:4 G5:2", signs: [("fp", 0), ("crescendo", 0)])
        music.bars[1].signs = [Sheet.Sign(name: "stop", staff: 0, tick: 0), Sheet.Sign(name: "f", staff: 0, tick: 0)]
        let own = try passage(music) { $0.options.dynamics = .counted }
        play(own, zip(exact(own), loud + [82, 82, 82]).map { Hit(key: $0.key, on: $0.on, off: $0.off, vel: $1) })
        _ = own.express(touch: 0)
        #expect(own.expressed.count > 1 && (own.expressed.right == own.expressed.count) == isRight, "\(own.expressed)")
    }
    /// The same in quarter notes: a hairpin over four of them is too short to be judged. What is said of the fp is said all the same, and so it is where another level begins after one note more.
    @Test(arguments: [("crescendo", [82, 44, 56, 70], nil), ("crescendo", [82, 82, 82, 82], "f no louder than the p after it"), ("crescendo", [44, 44, 56, 70], "f no louder than the p after it"),
                      ("", [82, 44, 82, 82], nil), ("", [82, 82, 82, 82], "f no louder than the p after it")] as [(String, [Int], String?)])
    func fortepianoBeforeFewNotes(_ hairpin: String, _ loud: [Int], _ wrong: String?) throws {
        var music = line(hairpin.isEmpty ? "C5:4 D5:2. | G5:4 G5:4 G5:2" : "C5:4 D5:4 E5:4 F5:4 | G5:4 G5:4 G5:2", signs: [("fp", 0)] + (hairpin.isEmpty ? [] : [(hairpin, 0)]))
        music.bars[1].signs = (hairpin.isEmpty ? [] : [Sheet.Sign(name: "stop", staff: 0, tick: 0)]) + [Sheet.Sign(name: "f", staff: 0, tick: 0)]
        let own = try passage(music) { $0.options.dynamics = .counted }
        play(own, zip(exact(own), loud + [82, 82, 82]).map { Hit(key: $0.key, on: $0.on, off: $0.off, vel: $1) })
        let said = try #require(own.express(touch: 0).text)
        #expect(said.hasPrefix(wrong.map { "dynamics 1 of 2 (\($0))" } ?? "dynamics 2 of 2"), "\(said)")
        #expect(own.expressed.count == 2 && own.expressed.right == (wrong == nil ? 2 : 1), "\(own.expressed)")
    }
    /// A note with sf is struck with force: louder than its neighbours it is no uneven one.
    @Test(arguments: [("sf", true), ("", false)]) func forceIsNotUneven(_ sign: String, _ isRight: Bool) throws {
        let own = try passage(line("C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8", signs: sign.isEmpty ? [] : [(sign, 960)]), tempo: 80, strict: Strict())
        play(own, exact(own).map { Hit(key: $0.key, on: $0.on, off: $0.off, vel: $0.key == 79 ? 90 : 60) })
        #expect((mark(own, 79, at: 960) == .right) == isRight, "\(own.reasons.map(\.info))")
    }

    // MARK: What is said

    /// Wikipedia, "Tie": the two notes are "played as a single note". Who strikes the second one is told so; where no note stands there is none.
    @Test(arguments: [("C5:4 C5:4~ C5:4 E5:4", 72, 960, "C struck again: it is tied to the note before it"), ("C5:4 C5:4~ C5:4 E5:4", 74, 960, "D extra: there is no note there"),
                      ("C5:4~ C5:4~ C5:4 E5:4", 72, 480, "C struck again: it is tied to the note before it"), ("C5:4~ C5:4~ C5:4 E5:4", 72, 960, "C struck again: it is tied to the note before it")])
    func aTiedNoteStruckAgain(_ notes: String, _ key: Int, _ tick: Int, _ says: String) throws {
        let own = try passage(line(notes)), on = own.start + Double(tick) * own.tick
        // The key that is down comes up before it is struck again.
        play(own, exact(own).map { $0.key == key && $0.on < on && $0.off > on ? Hit(key: key, on: $0.on, off: on - 0.05) : $0 } + [Hit(key: key, on: on, off: on + 0.9)])
        #expect(own.reasons.contains { $0.info.contains(says) }, "\(own.reasons.map(\.info))")
    }

    /// Wikipedia, "Swing (jazz performance style)": the ratio lies between 1 : 1 and 3 : 1. Who plays even eighths is told from where on they count as swung.
    @Test func evenEighthsAreToldTheRange() throws {
        var music = line("C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8 | C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8")
        music.bars[0].swing = 8
        let own = try passage(music, tempo: 80)
        play(own, exact(own).enumerated().map { place, hit in let on = own.start + Double(240 * place) * own.tick; return Hit(key: hit.key, on: on, off: on + 200 * own.tick) })
        let said = own.reasons.flatMap(\.info).filter { $0.contains("even, not swung") }
        #expect(!said.isEmpty && said.allSatisfy { $0.contains("instead of 67%, green from 57%") }, "\(own.reasons.map(\.info))")
    }

    /// Wikipedia, "Tempo": a number cannot be taken from a word like Allegro. Where the page gives none the app says that its 80 is its own.
    @Test func whetherThePageGivesATempo() {
        var music = line("C5:1 | C5:1")
        #expect(!music.givesTempo(at: 1))
        music.bars[1].signs = [Sheet.Sign(name: "metronome", number: 96, staff: 0, tick: 0, text: "quarter")]
        #expect(!music.givesTempo(at: 0) && music.givesTempo(at: 1))
        music.tempo = 66
        #expect(music.givesTempo(at: 0))
    }

    // MARK: Two voices

    /// Open Music Theory, "First-Species Counterpoint": the intervals "between the two voices are all consonances". A fifth between them is a perfect one, seven half steps.
    @Test(arguments: [false, true]) func fifthsOfTwoVoicesArePerfect(_ isMinor: Bool) {
        let scale = isMinor ? [0, 2, 3, 5, 7, 8, 11] : [0, 2, 4, 5, 7, 9, 11]
        func half(_ step: Int) -> Int { scale[(step % 7 + 7) % 7] + 12 * Int((Double(step) / 7).rounded(.down)) }
        var fifths = 0
        for level in 3...6 { for _ in 0..<200 {
            for moment in Duet(level, minor: isMinor).moments { if let low = moment[0], let high = moment[1], high - low == 4 { fifths += 1; #expect(half(high) - half(low) == 7, "\(low) \(high)") } }
        } }
        #expect(fifths > 20)
    }
}
