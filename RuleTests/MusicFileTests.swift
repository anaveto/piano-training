import Foundation
import Testing

/// What a file with notes says comes into the score as it is meant: its metre, its voices, its rests, its loudness. And what is written comes back.
@MainActor struct MusicFileTests {
    init() { begin() }

    /// A file of one part in the treble clef: what stands in each of its bars. Four divisions are a quarter note.
    private func read(_ bars: [String], time: [Int] = [4, 4]) throws -> Sheet {
        let first = "<attributes><divisions>4</divisions><key><fifths>0</fifths></key><time><beats>\(time[0])</beats><beat-type>\(time[1])</beat-type></time><clef><sign>G</sign><line>2</line></clef></attributes>"
        let measures = bars.enumerated().map { index, bar in "<measure number=\"\(index + 1)\">\(index == 0 ? first : "")\(bar)</measure>" }.joined()
        return try Sheet(file: Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"3.1\"><part-list><score-part id=\"P1\"><part-name>Piano</part-name></score-part></part-list><part id=\"P1\">\(measures)</part></score-partwise>".utf8))
    }
    /// A note of the first voice, in the octave above middle C.
    private func note(_ letter: String, _ duration: Int, octave: Int = 4, chord: Bool = false) -> String {
        "<note>\(chord ? "<chord/>" : "")<pitch><step>\(letter)</step><octave>\(octave)</octave></pitch><duration>\(duration)</duration><voice>1</voice></note>"
    }

    struct Mark: Sendable, CustomTestStringConvertible {
        let time: [Int], unit: String?, beats: [Int]
        var testDescription: String { "\(time[0])/\(time[1]), \(unit.map { "\($0) = 120" } ?? "no mark")" }
    }
    nonisolated static let marks = [
        Mark(time: [6, 8], unit: nil, beats: [720, 720]), Mark(time: [6, 8], unit: "quarter", beats: [720, 720]), Mark(time: [6, 8], unit: "eighth", beats: [240, 240, 240, 240, 240, 240]),
        Mark(time: [3, 8], unit: nil, beats: [720]), Mark(time: [3, 8], unit: "eighth", beats: [240, 240, 240]), Mark(time: [9, 8], unit: "eighth", beats: [240, 240, 240, 240, 240, 240, 240, 240, 240]), Mark(time: [7, 8], unit: "eighth", beats: [480, 480, 720]), Mark(time: [6, 4], unit: "eighth", beats: [1440, 1440]),
        Mark(time: [4, 4], unit: "quarter", beats: [480, 480, 480, 480]), Mark(time: [4, 4], unit: "half", beats: [960, 960]),
    ]

    /// "Eighth = 120" over 6/8 has its bar counted in six, over 3/8 in three, "half = 120" over 4/4 in two. A mark with a note that this metre is never counted in changes nothing. The beats are in ticks, a quarter note has 480.
    @Test(arguments: marks) func theTempoMarkNamesTheBeat(_ own: Mark) throws {
        let mark = own.unit.map { "<direction><direction-type><metronome><beat-unit>\($0)</beat-unit><per-minute>120</per-minute></metronome></direction-type></direction>" } ?? ""
        let sheet = try read([mark + String(repeating: note("C", 16 / own.time[1]), count: own.time[0])], time: own.time)
        #expect(sheet.metres.map(\.lengths) == [own.beats])
    }

    /// What figures of a rhythm fill: a beat of three eighths, each pair and each three of a metre that is not even, and each eighth where it is counted in eighths. In ticks.
    @Test(arguments: [([3, 3], [720, 720]), ([2, 2, 3], [480, 480, 720]), ([3, 2], [720, 480]), ([4, 3], [480, 480, 720]), ([1, 1, 1], [240, 240, 240])]) func theBeatsThatFiguresFill(_ groups: [Int], _ beats: [Int]) { #expect(Metre(groups, 8).parts == beats) }

    /// A voice that goes back to the beginning of its bar is two voices: each note of a chord belongs to the one before it, not to the long note that the voice began with.
    @Test func aChordStaysWithItsNoteWhereAVoiceGoesBack() throws {
        let sheet = try read([note("C", 16, octave: 5) + "<backup><duration>16</duration></backup>" + note("E", 8) + note("G", 8, chord: true) + note("F", 8)])
        #expect(sheet.bars[0].voices.filter { $0.staff == 0 }.map { $0.events.map { $0.pitches.map(\.key) } } == [[[72]], [[64, 67], [65]]])
    }

    struct Rest: Sendable, CustomTestStringConvertible {
        let testDescription: String, time: [Int], duration: Int, isForBar: Bool, type: String?, lengths: [Int]
        var rest: String { "<note><rest\(isForBar ? " measure=\"yes\"" : "")/><duration>\(duration)</duration><voice>1</voice>\(type.map { "<type>\($0)</type>" } ?? "")</note>" }
    }
    nonisolated static let rests = [
        Rest(testDescription: "for the bar, 2/4", time: [2, 4], duration: 8, isForBar: true, type: "whole", lengths: [0]), Rest(testDescription: "for the bar, 3/4", time: [3, 4], duration: 12, isForBar: true, type: "whole", lengths: [0]),
        Rest(testDescription: "for the bar, 4/4", time: [4, 4], duration: 16, isForBar: true, type: "whole", lengths: [0]), Rest(testDescription: "without a word on its length", time: [3, 4], duration: 12, isForBar: false, type: nil, lengths: [0]),
        Rest(testDescription: "a half one", time: [2, 4], duration: 8, isForBar: false, type: "half", lengths: [2]),
    ]

    /// A rest that the file says is for the bar stands in the middle of it, whatever the metre (0), and is no dotted half rest in 3/4. One with a length of its own keeps it.
    @Test(arguments: rests) func aRestForTheBar(_ own: Rest) throws {
        let full = note("C", 16 * own.time[0] / own.time[1]), sheet = try read([full, own.rest, full], time: own.time), events = try #require(sheet.bars[1].voices.first { $0.staff == 0 }).events
        #expect(events.map(\.length.type) == own.lengths)
        #expect(events.allSatisfy { $0.pitches.isEmpty && $0.length.dots == 0 })
    }

    /// Where a note follows in the same bar, it is a rest as long as the time before the note.
    @Test func aRestForTheBarWithANoteAfterIt() throws {
        let sheet = try read(["<note><rest measure=\"yes\"/><duration>8</duration><voice>1</voice></note>" + note("C", 8)])
        #expect(sheet.bars[0].voices.filter { $0.staff == 0 }.map { $0.events.map(\.length) } == [[Sheet.Length(type: 2), Sheet.Length(type: 2)]])
    }

    /// Loudness has a name of its own in the file or is written as letters; letters that are words stand as words.
    @Test(arguments: [("<f/>", ["f", ""]), ("<sfz/>", ["sfz", ""]), ("<other-dynamics>m f p</other-dynamics>", ["mfp", ""]), ("<other-dynamics>sempre f</other-dynamics>", ["words", "sempre f"])])
    func loudness(_ written: String, _ sign: [String]) throws {
        let sheet = try read(["<direction><direction-type><dynamics>\(written)</dynamics></direction-type></direction>" + note("C", 16)])
        #expect(sheet.bars[0].signs?.map { [$0.name, $0.text ?? ""] } == [sign])
    }

    private func words(_ text: String, sound: String = "") -> String { "<direction><direction-type><words>\(text)</words></direction-type>\(sound)</direction>" }

    /// Words that say where to go on are a jump, however they are spaced. A pedal, a mute or a heading with the same letters in it is none.
    @Test(arguments: [("D.C.", "jump"), ("D. C. al Fine", "jump"), ("D.S. al Coda", "jump"), ("Menuetto D.C.", "jump"), ("Da Capo", "jump"), ("dal segno", "jump"), ("To Coda", "jump"), ("Fine", "jump"),
                      ("Ped. simile", "words"), ("Ped. come prima", "words"), ("sord. sempre", "words"), ("sord. cresc.", "words"), ("And. con moto", "words"), ("Final coda", "words"), ("Moderato", "tempo")])
    func whichWordsAreAJump(_ text: String, _ name: String) throws { #expect(try read([words(text) + note("C", 16)]).bars[0].signs?.map(\.name) == [name]) }

    /// Where the words name no jump and the file does, both are written again as they were.
    @Test(arguments: ["dacapo=\"yes\"", "dalsegno=\"segno\"", "tocoda=\"coda\"", "fine=\"yes\""]) func aJumpThatTheWordsDoNotName(_ jump: String) throws {
        let sheet = try read([words("Gently", sound: "<sound \(jump)/>") + note("C", 16)]), again = try Sheet(file: sheet.file())
        for own in [sheet, again] {
            let file = String(decoding: try own.file(), as: UTF8.self)
            #expect(file.contains("<sound \(jump)/>") && file.contains(">Gently</words>"))
        }
    }

    /// The name of a chord in the file is that of its symbol, with b and # for ♭ and ♯, too, and with brackets around them. The symbol itself stays as it was written.
    @Test(arguments: [("Am7b5", "m7b5", "half-diminished"), ("Am7♭5", "m7♭5", "half-diminished"), ("Am7(b5)", "m7(b5)", "half-diminished"), ("G7#5", "7#5", "augmented-seventh"), ("Am7", "m7", "minor-seventh"), ("G7b5#9", "7b5#9", "dominant"), ("Am(maj7)", "m(maj7)", "major-minor"), ("B♭6", "6", "major-sixth")])
    func theKindOfAChordSymbol(_ symbol: String, _ text: String, _ kind: String) throws {
        var music = sheet([(0, "C5:1")])
        music.bars[0].signs = [.init(name: "harmony", staff: 0, tick: 0, text: symbol)]
        #expect(try String(decoding: music.file(), as: UTF8.self).contains("<kind text=\"\(text)\">\(kind)</kind>"))
    }

    /// A ♯ or ♭ right after the root is the root's own: one that belongs to the fifth stands in brackets there. After a 7 or an m it needs none.
    @Test(arguments: [("G", "major", 5, 1, "G(♯5)"), ("G", "major", 5, -1, "G(♭5)"), ("G", "major", 11, 1, "G(♯11)"), ("G", "dominant", 9, -1, "G7♭9"), ("G", "minor", 5, 1, "Gm♯5"), ("G", "major", 9, 0, "G(add9)")])
    func aFifthThatIsRaised(_ root: String, _ kind: String, _ degree: Int, _ alter: Int, _ symbol: String) throws {
        let own = "<harmony><root><root-step>\(root)</root-step></root><kind>\(kind)</kind><degree><degree-value>\(degree)</degree-value><degree-alter>\(alter)</degree-alter><degree-type>\(alter == 0 ? "add" : "alter")</degree-type></degree></harmony>"
        #expect(try read([own + note("C", 16)]).bars[0].signs?.map(\.text) == [symbol])
    }

    /// Lines of an octave, by their bars.
    struct Lines: Sendable, CustomTestStringConvertible { let testDescription: String, bars: [[Sheet.Octaves]] }
    nonisolated static let lines = [
        Lines(testDescription: "over two bars", bars: [[.init(staff: 0, to: nil, up: 1)], [.init(staff: 0, to: nil, up: 1)], []]), Lines(testDescription: "over the whole piece", bars: [[.init(staff: 0, to: nil, up: 1)], [.init(staff: 0, to: nil, up: 1)], [.init(staff: 0, to: nil, up: 1)]]),
        Lines(testDescription: "over two notes", bars: [[.init(staff: 0, from: 480, to: 1440, up: 1)], [], []]), Lines(testDescription: "over the bar line", bars: [[], [.init(staff: 0, from: 960, to: nil, up: 1)], [.init(staff: 0, to: 960, up: 1)]]),
        Lines(testDescription: "under the left hand", bars: [[.init(staff: 1, to: nil, up: -1)], [.init(staff: 1, to: nil, up: -1)], []]), Lines(testDescription: "two octaves", bars: [[], [.init(staff: 0, to: nil, up: 2)], [.init(staff: 0, to: nil, up: 2)]]),
        Lines(testDescription: "one octave, then two", bars: [[.init(staff: 0, to: nil, up: 1)], [.init(staff: 0, to: nil, up: 2)], []]),
    ]

    /// What is written into a file is read again as it was: each line over the same notes, and each note at its height.
    @Test(arguments: lines) func octaveLinesStayInTheFile(_ own: Lines) throws {
        var music = sheet([(0, "C6:4 D6:4 E6:4 F6:4 | G6:4 F6:4 E6:4 D6:4 | C6:4 D6:4 E6:4 F6:4"), (1, "C3:4 D3:4 E3:4 F3:4 | G3:4 F3:4 E3:4 D3:4 | C3:4 D3:4 E3:4 F3:4")])
        for bar in music.bars.indices { music.bars[bar].octaves = own.bars[bar].isEmpty ? nil : own.bars[bar] }
        let again = try Sheet(file: music.file())
        #expect(again.bars.map { $0.octaves ?? [] } == own.bars)
        #expect(again.bars.map(\.notes) == music.bars.map(\.notes))
    }
}
