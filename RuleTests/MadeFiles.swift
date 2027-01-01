import Foundation
import Testing

/// Files with notes, made up for the whole runs as other programs write them, sound and damaged: MusicXML by parts and by bars, MEI, packed ones. Single bars and scales, nothing by anybody.
enum MadeFiles {
    struct Made: Sendable, CustomTestStringConvertible {
        let name: String, make: @Sendable () -> Data
        init(_ name: String, _ make: @escaping @Sendable () -> String) { (self.name, self.make) = (name, { Data(make().utf8) }) }
        init(_ name: String, data: @escaping @Sendable () -> Data) { (self.name, self.make) = (name, data) }
        var testDescription: String { name }
    }

    // MARK: How they are written

    /// "C#5" a note, "+E5" one more of its chord, "gC5" a small one, "r" a rest, "R" one for the whole bar, "x" a note without a pitch. `type`: "quarter." with its dots. `more`: what else stands in it, as MusicXML.
    static func n(_ what: String, _ length: Int? = nil, _ type: String? = nil, v: String? = "1", s: Int? = nil, _ more: String = "", at: String = "") -> String {
        var name = Substring(what), out = "<note\(at.isEmpty ? "" : " " + at)>"
        if name.first == "g" { out += "<grace\(more.contains("steal") ? " steal-time-following=\"50\"" : more.contains("slash") ? " slash=\"yes\"" : "")/>"; name = name.dropFirst() }
        if name.first == "+" { out += "<chord/>"; name = name.dropFirst() }
        switch name {
        case "r": out += "<rest/>"
        case "R": out += "<rest measure=\"yes\"/>"
        case "x": out += "<unpitched/>"
        default:
            let signs = name.dropFirst().prefix { "#b".contains($0) }, alter = signs.reduce(0) { $0 + ($1 == "#" ? 1 : -1) }
            out += "<pitch><step>\(name.first!)</step>\(alter == 0 ? "" : "<alter>\(alter)</alter>")<octave>\(name.dropFirst(1 + signs.count))</octave></pitch>"
        }
        if let length { out += "<duration>\(length)</duration>" }
        if let v { out += "<voice>\(v)</voice>" }
        if let type { out += "<type>\(type.filter { $0 != "." })</type>" + String(repeating: "<dot/>", count: type.count { $0 == "." }) }
        if let s { out += "<staff>\(s)</staff>" }
        return out + more + "</note>"
    }
    static func back(_ length: Int) -> String { "<backup><duration>\(length)</duration></backup>" }
    static func on(_ length: Int) -> String { "<forward><duration>\(length)</duration></forward>" }
    /// What stands at the beginning of a part. `time`: "4/4", or "3+2/8".
    static func head(_ divisions: Int, time: String? = "4/4", key: String? = "0", clefs: [String] = ["G2", "F4"], staves: Int? = 2, _ more: String = "") -> String {
        let parts = (time ?? "").split(separator: "/")
        return "<attributes><divisions>\(divisions)</divisions>" + (key.map { "<key><fifths>\($0)</fifths></key>" } ?? "") + (parts.count == 2 ? "<time><beats>\(parts[0])</beats><beat-type>\(parts[1])</beat-type></time>" : "") + (staves.map { "<staves>\($0)</staves>" } ?? "")
            + clefs.enumerated().map { "<clef number=\"\($0.offset + 1)\"><sign>\($0.element.first!)</sign>\($0.element.count > 1 ? "<line>\($0.element.dropFirst())</line>" : "")</clef>" }.joined() + more + "</attributes>"
    }
    static func sign(_ what: String, staff: Int = 1, place: String? = nil, _ more: String = "") -> String { "<direction\(place.map { " placement=\"\($0)\"" } ?? "")><direction-type>\(what)</direction-type>\(more)<staff>\(staff)</staff></direction>" }
    static func words(_ text: String, _ how: String = "") -> String { "<words \(how)>\(text)</words>" }
    static func part(_ bars: [String]) -> String { part("P1", bars) }
    static func part(_ id: String, _ bars: [String]) -> String { numbered(id, bars.enumerated().map { ("\($0.offset + 1)", $0.element) }) }
    static func numbered(_ id: String, _ bars: [(String, String)]) -> String { "<part id=\"\(id)\">" + bars.map { "<measure number=\"\($0.0)\">\($0.1)</measure>" }.joined() + "</part>" }
    static func file(_ parts: String..., names: [String] = ["Piano"], head: String = "<work><work-title>Made up</work-title></work>") -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"4.0\">\(head)<part-list>" + names.enumerated().map { "<score-part id=\"P\($0.offset + 1)\"><part-name>\($0.element)</part-name><part-abbreviation>\($0.element.prefix(1))</part-abbreviation></score-part>" }.joined() + "</part-list>" + parts.joined() + "</score-partwise>"
    }
    static let whole = n("C5", 4, "whole", s: 1) + back(4) + n("C3", 4, "whole", v: "5", s: 2), walk = ["C5", "D5", "E5", "F5"].map { n($0, 1, "quarter", s: 1) }.joined() + back(4) + n("C3", 4, "whole", v: "5", s: 2)
    private static func slur(_ kinds: String...) -> String { "<notations>" + kinds.map { "<slur type=\"\($0.first == "(" ? "start" : "stop")\" number=\"\($0.dropFirst())\"/>" }.joined() + "</notations>" }
    private static func group(_ actual: Int, _ normal: Int) -> String { "<time-modification><actual-notes>\(actual)</actual-notes><normal-notes>\(normal)</normal-notes></time-modification>" }

    // MARK: The files

    static let all: [Made] = lengths + voices + parts + changes + signs + damaged + pages + editions

    private static let lengths: [Made] = [
        Made("times that the file rounds") { file(part([
            head(10) + ["C5", "D5", "E5"].map { n($0, 3, "eighth", s: 1, group(3, 2)) }.joined() + n("F5", 10, "quarter", s: 1) + n("G5", 20, "half", s: 1) + back(39) + n("C3", 10, "quarter", v: "5", s: 2) + n("D3", 29, "half.", v: "5", s: 2),
            n("C5", 20, "half", s: 1) + ["C5", "D5", "E5"].map { n($0, 6, "quarter", s: 1, group(3, 2)) }.joined() + sign("<dynamics><f/></dynamics>") + back(38) + on(13) + n("C3", 7, "quarter", v: "5", s: 2, group(3, 2)) + on(18),
            on(3) + n("C5", 7, nil, s: 1) + n("D5", 15, nil, s: 1) + n("E5", 15, nil, s: 1)])) },
        Made("lengths that do not fit their names") { file(part([
            head(480, time: "4/4") + n("C5", 480, "eighth", s: 1) + n("D5", 240, "quarter", s: 1) + n("E5", 160, "eighth", s: 1) + n("F5", 1040, "16th", s: 1),
            n("C5", 1920, "breve", s: 1) + back(1920) + n("C3", 77, "256th", v: "5", s: 2) + n("D3", 1843, "whole", v: "5", s: 2),
            n("C5", 60, "16th", s: 1, group(6561, 256)) + n("D5", 60, "16th", s: 1, group(2, 1)) + n("E5", 120, "eighth", s: 1, group(4, 2)) + n("F5", 1680, nil, s: 1),
            n("C5", 480, "half", s: 1, group(2, 1) + "<notations><ornaments><tremolo type=\"start\">3</tremolo></ornaments></notations>") + n("E5", 480, "half", s: 1, group(2, 1) + "<notations><ornaments><tremolo type=\"stop\">3</tremolo></ornaments></notations>")
                + n("C5", 320, "half", s: 1, group(6, 2) + "<notations><ornaments><tremolo type=\"start\">2</tremolo></ornaments></notations>") + n("E5", 320, "half", s: 1, group(6, 2) + "<notations><ornaments><tremolo type=\"stop\">2</tremolo></ornaments></notations>") + n("r", 320, "quarter", s: 1, group(3, 2)),
            n("r", 1920, s: 1) + back(1920) + n("R", 1920, "whole", v: "5", s: 2), n("C5", 1920, "whole", s: 1)])) },
        Made("no length at all") { file(part([head(1) + n("C5", nil, "quarter", s: 1) + n("D5", 4, "whole", s: 1)])) },
        Made("small notes at the edges") { file(part([
            head(2) + n("gC5", nil, "eighth", s: 1, "<!--slash-->") + n("gD5", nil, "16th", s: 1) + n("g+F5", nil, "16th", s: 1) + n("C5", 8, "whole", s: 1) + n("gE5", nil, "eighth", s: 1, "<!--steal-->") + back(8) + n("gC3", nil, "eighth", v: "5", s: 2) + n("C3", 8, "whole", v: "5", s: 2),
            n("gC5", nil, "eighth", s: 2) + n("C5", 8, "whole", s: 1)])) }]

    private static let voices: [Made] = [
        Made("a voice that goes back over itself") { file(part([
            head(1) + n("C5", 4, "whole", s: 1) + back(4) + n("E5", 2, "half", s: 1) + n("F5", 2, "half", s: 1) + back(4) + n("G5", 1, "quarter", s: 1),
            n("C5", 2, "half", s: 1) + back(2) + n("r", 2, "half", s: 1) + n("D5", 2, "half", s: 1) + back(2) + n("R", 4, s: 1),
            n("R", 4, s: 1) + back(4) + n("C5", 1, "quarter", s: 1) + n("r", 1, "quarter", s: 1) + back(1) + n("D5", 2, "half", s: 1),
            n("R", 4, s: 1) + n("E5", 1, "quarter", s: 1),
            n("r", 2, "half", s: 1) + back(1) + n("C5", 2, "half", s: 1) + back(3) + n("gE5", nil, "eighth", s: 1) + n("F5", 3, "half.", s: 1)])) },
        Made("silence") { file(part([
            head(1) + on(2) + n("C5", 2, "half", s: 1) + back(4) + on(1) + n("C3", 1, "quarter", v: "5", s: 2) + on(2), on(3) + n("C5", 1, "quarter", s: 1), on(4) + back(3) + n("C3", 1, "quarter", v: "5", s: 2), back(2) + n("C5", 4, "whole", s: 1), on(4), n("C5", 4, "whole", s: 1)])) },
        Made("notes that are not printed") { file(part([
            head(4) + n("C5", 4, "quarter", s: 1, "<notations><ornaments><trill-mark/></ornaments></notations>") + n("D5", 4, "quarter", s: 1, at: "print-object=\"no\"") + n("+F5", 4, "quarter", s: 1) + n("+A5", 4, "quarter", s: 1, at: "print-object=\"no\"") + n("gE5", nil, "eighth", s: 1, at: "print-object=\"no\"") + n("r", 8, "half", s: 1, at: "print-object=\"no\"")
                + back(16) + (0..<4).map { n($0 % 2 == 0 ? "C5" : "D5", 1, "16th", v: "2", s: 1, at: "print-object=\"no\"") }.joined() + back(4) + n("C3", 4, "quarter", v: "5", s: 2, at: "print-object=\"no\"") + n("gF3", nil, "eighth", v: "5", s: 2, at: "print-object=\"no\"") + n("g+A3", nil, "eighth", v: "5", s: 2) + n("C3", 12, "half.", v: "5", s: 2),
            n("C5", 16, "whole", s: 1)])) },
        Made("one voice on both staves") { file(part([
            head(2) + ["C4", "E4"].map { n($0, 1, "eighth", s: 2) }.joined() + n("G4", 1, "eighth", s: 1) + n("+C4", 1, "eighth", s: 2) + n("C5", 1, "eighth", s: 1) + n("E5", 4, "half", s: 1) + back(8) + n("C3", 4, "half", v: "5", s: 1) + n("E3", 4, "half", v: "5", s: 2),
            n("C5", 4, "half", v: nil, s: 1) + n("+E5", 4, "half", v: "3", s: 1) + n("x", 4, "half", s: 1) + back(8) + n("C3", 8, "whole", v: "7", s: 3) + back(8) + n("B2", 8, "whole", v: "9", s: 0)])) },
        Made("slurs from voice to voice and over rests") { file(part([
            head(1) + n("C5", 1, "quarter", s: 1, slur("(1")) + n("D5", 1, "quarter", s: 1, slur("(1")) + n("E5", 1, "quarter", s: 1, slur(")1")) + n("F5", 1, "quarter", s: 1, slur(")1", "(2")) + back(4) + n("C3", 2, "half", v: "5", s: 2, slur(")2", "(3")) + n("E3", 2, "half", v: "5", s: 2, slur("(4")),
            n("r", 1, "quarter", s: 1, slur("(5")) + n("D5", 1, "quarter", s: 1) + n("E5", 1, "quarter", s: 1) + n("r", 1, "quarter", s: 1, slur(")5")) + back(4) + n("C3", 2, "half", v: "5", s: 2, slur(")3")) + n("r", 2, "half", v: "5", s: 2, slur(")4", "(6")),
            n("C5", 2, "half", s: 1, slur(")6", "(7")) + n("r", 2, "half", s: 1, slur(")7", ")8")) + back(4) + n("C3", 4, "whole", v: "5", s: 2, slur("(8", ")9")), n("C5", 4, "whole", s: 1, slur("(9"))])) }]

    private static let parts: [Made] = [
        Made("a hand in each part") { file(part("P1", [head(1, clefs: ["G2"], staves: nil) + n("C5", 4, "whole"), n("D5", 4, "whole"), n("E5", 4, "whole")]), part("P2", [head(2, clefs: ["F4"], staves: nil) + n("C3", 8, "whole") + sign("<dynamics><p/></dynamics>"), n("D3", 6, "half.")]), names: ["Right", "Left"]) },
        Made("the left hand alone") { file(part([head(1, clefs: ["F4"], staves: nil) + n("C3", 2, "half") + sign("<pedal type=\"start\"/>") + n("E3", 2, "half"), n("C3", 4, "whole") + "<attributes><clef><sign>G</sign><line>2</line></clef></attributes>"])) },
        Made("a song with its piano") { file(part("P1", [head(1, clefs: ["G2"], staves: nil) + n("G5", 4, "whole", "<lyric><syllabic>single</syllabic><text>la</text></lyric>"), n("A5", 4, "whole", "<lyric><text>lo</text></lyric>")]), part("P2", [head(1) + sign(words("Swing")) + walk, whole]), part("P3", [head(1, clefs: ["F4"], staves: nil) + n("C2", 4, "whole"), n("C2", 4, "whole")]), names: ["Voice", "Piano", "Bass"]) },
        Made("three parts of one staff each") { file(part("P1", [head(1, clefs: ["G2"], staves: nil) + n("C5", 4, "whole")]), part("P2", [head(1, clefs: ["C3"], staves: nil) + n("C4", 4, "whole")]), part("P3", [head(1, clefs: ["F4"], staves: nil) + n("C3", 4, "whole")]), names: ["A", "B", "C"]) },
        Made("for an instrument in another key") { file(part([head(1, key: "6", "<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic><octave-change>1</octave-change></transpose>") + "<harmony><root><root-step>C</root-step></root><kind>major</kind></harmony>" + walk, "<attributes><key><fifths>-6</fifths><mode>minor</mode></key><transpose><chromatic>3</chromatic></transpose></attributes>" + whole, "<attributes><key><fifths>9</fifths></key><transpose><chromatic>0</chromatic></transpose></attributes>" + whole])) },
        Made("minor by its notes") { file(part([head(2) + n("A4", 2, "quarter", s: 1) + n("G#4", 2, "quarter", s: 1) + n("A4", 4, "half", s: 1) + back(8) + n("A2", 8, "whole", v: "5", s: 2), n("E4", 4, "half", s: 1) + n("G#4", 4, "half", s: 1), n("E4", 8, "whole", s: 1) + back(8) + n("E2", 8, "whole", v: "5", s: 2)])) },
        Made("major by its word") { file(part([head(1, "").replacingOccurrences(of: "</key>", with: "<mode>major</mode></key>") + n("A4", 4, "whole", s: 1) + back(4) + n("A2", 4, "whole", v: "5", s: 2)])) },
        Made("numbers that begin anew") { file(numbered("P1", [("0", head(1) + n("C5", 1, "quarter", s: 1)), ("1", whole), ("2", whole + "<barline location=\"right\"><bar-style>light-heavy</bar-style></barline>"), ("1", whole), ("2", whole), ("3", whole), ("1", whole), ("X1", whole), ("2", whole + "<barline location=\"right\"><repeat direction=\"backward\"/></barline>"), ("0", n("C5", 1, "quarter", s: 1)), ("1", whole)])) },
        Made("empty bars at the end") { file(part([head(1) + whole, "", n("R", 4, s: 1), sign("<dynamics><f/></dynamics>"), ""])) },
        Made("a file of the app itself") { file(numbered("P1", [("1", head(2) + n("C5", 1, "eighth", s: 1, "<beam number=\"1\">begin</beam>") + n("D5", 1, "eighth", s: 1, "<beam number=\"1\">continue</beam>") + n("E5", 1, "eighth", s: 1, "<beam number=\"1\">end</beam>") + n("F5", 1, "eighth", s: 1) + n("G5", 1, "eighth", s: 1, "<beam>begin</beam>") + n("A5", 1, "eighth", s: 1, "<beam number=\"2\">end</beam><beam number=\"1\">end</beam>") + n("B5", 2, "quarter", s: 1)), ("1", whole)]),
                                                      head: "<identification><creator type=\"lyricist\">Somebody</creator><creator type=\"composer\">Nobody</creator><encoding><software>Piano Training</software></encoding></identification><movement-title>By the app</movement-title>") }]

    private static let changes: [Made] = [
        Made("metres of every kind") { file(part([
            head(2, time: "3+2+2/8") + n("C5", 7, "half..", s: 1), "<attributes><time symbol=\"cut\"><beats>2</beats><beat-type>2</beat-type></time></attributes>" + n("C5", 8, "whole", s: 1), "<attributes><time symbol=\"cut\"><beats>4</beats><beat-type>4</beat-type></time></attributes>" + n("C5", 8, "whole", s: 1),
            "<attributes><time><beats>0</beats><beat-type>4</beat-type></time></attributes>" + n("C5", 6, "half.", s: 1), "<attributes><time><beats>4</beats><beat-type>3</beat-type></time></attributes>" + n("C5", 8, "whole", s: 1), "<attributes><time><beats>2000</beats><beat-type>4</beat-type></time></attributes>" + n("C5", 8, "whole", s: 1),
            "<attributes><time><beats>5+1</beats><beat-type>8</beat-type></time></attributes>" + n("C5", 6, "half.", s: 1), "<attributes><time><senza-misura/></time></attributes>" + n("C5", 6, "half.", s: 1)])) },
        Made("how a metre is counted") { file(part([
            head(2) + sign("<metronome><beat-unit>half</beat-unit><per-minute>60</per-minute></metronome>", "<sound tempo=\"120\"/>") + n("C5", 8, "whole", s: 1), "<attributes><time><beats>6</beats><beat-type>8</beat-type></time></attributes>" + sign("<metronome><beat-unit>eighth</beat-unit><per-minute>100</per-minute></metronome>") + n("C5", 6, "half.", s: 1),
            "<attributes><time><beats>3</beats><beat-type>8</beat-type></time></attributes>" + sign("<metronome><beat-unit>eighth</beat-unit><per-minute>c. 90</per-minute></metronome>") + n("C5", 3, "quarter.", s: 1), "<attributes><time><beats>9</beats><beat-type>8</beat-type></time></attributes>" + sign("<metronome><beat-unit>quarter</beat-unit><beat-unit-dot/><per-minute>60</per-minute></metronome>") + n("C5", 9, "whole", s: 1),
            "<attributes><time><beats>3</beats><beat-type>4</beat-type></time></attributes>" + sign("<metronome><beat-unit>half</beat-unit><beat-unit>quarter</beat-unit></metronome>") + sign("<metronome><beat-unit>half</beat-unit><per-minute>1</per-minute></metronome>") + "<sound tempo=\"5\"/>" + n("C5", 6, "half.", s: 1)])) },
        Made("the first tempo counts") { file(part([head(1) + "<sound tempo=\"4\"/><sound tempo=\"66.6\"/><sound tempo=\"120\"/>" + whole])) },
        Made("clefs") { file(part([
            head(2, clefs: ["G", "F"]) + n("C5", 4, "half", s: 1) + "<attributes><clef><sign>F</sign></clef><clef number=\"2\"><sign>percussion</sign></clef><clef number=\"2\"><sign>C</sign></clef><clef number=\"2\"><sign>G</sign><line>2</line></clef></attributes>" + n("C4", 4, "half", s: 1) + "<attributes><clef number=\"1\"><sign>G</sign><line>2</line></clef></attributes>",
            n("C5", 8, "whole", s: 1) + "<attributes><clef number=\"1\"><sign>C</sign><line>4</line></clef></attributes>", "<attributes><clef number=\"1\"><sign>G</sign><line>1</line></clef></attributes>" + n("C5", 8, "whole", s: 1), n("C5", 8, "whole", s: 1) + "<attributes><clef number=\"9\"><sign>F</sign><line>4</line></clef></attributes>"])) },
        Made("octave lines in any order") { file(part([
            head(2) + sign("<octave-shift type=\"down\"/>") + n("C5", 4, "half", s: 1) + sign("<octave-shift type=\"stop\" size=\"8\"/>") + n("D5", 4, "half", s: 1) + back(8) + sign("<octave-shift type=\"stop\"/>", staff: 2) + n("C3", 4, "half", v: "5", s: 2) + back(4) + sign("<octave-shift type=\"up\" size=\"15\"/>", staff: 2) + n("C2", 4, "half", v: "5", s: 2),
            sign("<octave-shift type=\"down\" size=\"22\"/>") + n("C5", 8, "whole", s: 1) + sign("<octave-shift type=\"continue\"/>"), n("C5", 4, "half", s: 1) + sign("<octave-shift type=\"up\"/>") + n("C4", 4, "half", s: 1), n("C5", 8, "whole", s: 1)])) },
        Made("repeats and endings") { file(part([
            head(1) + whole + "<barline location=\"right\"><bar-style>regular</bar-style></barline>", "<barline location=\"left\"><bar-style>heavy-light</bar-style><repeat direction=\"forward\"/></barline>" + whole, "<barline location=\"left\"><ending number=\"1,2\" type=\"start\">1., 2.</ending></barline>" + whole + "<barline location=\"right\"><ending number=\"1,2\" type=\"stop\"/><repeat direction=\"backward\" times=\"3\"/></barline>",
            "<barline location=\"left\"><ending number=\"3\" type=\"start\">a &amp; b</ending></barline>" + whole, "<barline location=\"left\"><bar-style>dotted</bar-style><ending number=\"2\" type=\"start\"/></barline>" + whole + "<barline location=\"middle\"><bar-style>dashed</bar-style></barline>", whole + "<barline location=\"right\"><ending number=\"2\" type=\"discontinue\"/><repeat direction=\"backward\" times=\"one\"/></barline>",
            whole + "<barline><ending number=\"7\" type=\"stop\"/></barline>", "<barline location=\"left\"><ending type=\"start\"/></barline>" + whole])) },
        Made("swung") { file(part([head(2) + sign(words("Swing!")) + whole.replacingOccurrences(of: ">4<", with: ">8<"), sign(words("Straight")) + sign(words("dolce")) + whole.replacingOccurrences(of: ">4<", with: ">8<")])) },
        Made("where a picture showed them") { file(part([head(1) + "<!--nothing here-->" + n("C5", 2, "half", s: 1).replacingOccurrences(of: "<note>", with: "<note><!--imgpos: 120, 340-->") + n("D5", 2, "half", s: 1).replacingOccurrences(of: "<note>", with: "<note><!--imgpos:-->")])) }]

    private static let signs: [Made] = [
        Made("signs in the bars") { file(part([
            head(2) + sign("<dynamics><mf/><other-dynamics>sff p</other-dynamics><other-dynamics>quasi f</other-dynamics></dynamics>", place: "above") + sign("<wedge type=\"crescendo\" number=\"2\"/>") + sign("<wedge type=\"continue\"/>") + n("C5", 4, "half", s: 1) + sign("<wedge type=\"stop\" number=\"2\"/><pedal type=\"start\"/><pedal type=\"continue\"/>") + n("D5", 4, "half", s: 1) + sign("<pedal type=\"change\"/>", staff: 2),
            sign("<segno/>") + sign("<coda/>") + sign("<rehearsal>B</rehearsal><rehearsal> </rehearsal>") + sign(words("Andante", "font-weight=\"bold\" font-size=\"18\"")) + sign(words("Second part", "font-weight=\"bold\" font-size=\"18\"")) + sign(words("below all", "font-weight=\"bold\" font-size=\"18\""), place: "below") + sign(words("loud", "font-weight=\"bold\""), place: "above") + sign(words("&lt;b&gt;dolce&lt;/b&gt; \u{E1D5} e  legato")) + n("C5", 8, "whole", s: 1),
            sign(words("quick"), "<sound tempo=\"140\"/>") + sign(words("quick") + "<metronome><beat-unit>quarter</beat-unit><per-minute>140</per-minute></metronome>", "<sound tempo=\"140\"/>") + sign(words("fast of 3"), "<sound tempo=\"3\"/>") + sign("<other-direction>as before</other-direction>") + n("C5", 8, "whole", s: 1) + sign(words(""), "<sound dacapo=\"yes\"/>") + sign(words(""), "<sound dalsegno=\"no\"/>") + sign(words("To Coda")) + sign("<symbol>x</symbol>", "<sound fine=\"yes\"/>"),
            sign("<metronome><beat-unit>half</beat-unit><beat-unit-dot/><per-minute>c. 50-60</per-minute></metronome>") + n("C5", 8, "whole", s: 1)])) },
        Made("marks at the notes") { file(part([
            head(2) + ["<articulations><staccato/><accent/><falloff/></articulations>", "<ornaments><trill-mark/><accidental-mark placement=\"above\">flat</accidental-mark><accidental-mark>none</accidental-mark><wavy-line type=\"start\"/></ornaments>", "<ornaments><wavy-line type=\"continue\"/></ornaments><fermata/>", "<ornaments><wavy-line type=\"stop\"/><tremolo>9</tremolo></ornaments>"].enumerated().map { n(["C5", "D5", "E5", "F5"][$0.offset], 2, "quarter", s: 1, "<notations>\($0.element)</notations>") }.joined(),
            ["<arpeggiate/>", "<arpeggiate direction=\"down\"/>", "<glissando type=\"start\"/>", "<glissando type=\"stop\"/><slide type=\"start\"/>"].enumerated().map { n(["C5", "D5", "E5", "F5"][$0.offset], 2, "quarter", s: 1, "<notations>\($0.element)</notations>") }.joined(),
            n("C5", 4, "half", s: 1, "<tie type=\"start\"/><accidental cautionary=\"yes\">natural</accidental><notations><technical><fingering placement=\"below\">1</fingering><fingering> 2 </fingering><fingering/><fret>3</fret></technical></notations>") + n("C5", 4, "half", s: 1, "<cue/><tie type=\"stop\"/><notations><technical><fingering>4</fingering></technical></notations>"),
            n("C5", 8, "whole", s: 1, "<notations><ornaments><tremolo type=\"start\">x</tremolo></ornaments></notations>")])) },
        Made("chord symbols") { file(part([head(4) + [
            "<root><root-step>C</root-step></root><kind>major</kind>", "<root><root-step>B</root-step><root-alter>-1</root-alter></root><kind text=\"m7\">minor-seventh</kind><bass><bass-step>E</bass-step><bass-alter>-1</bass-alter></bass>", "<root><root-step>G</root-step></root><kind>dominant</kind><degree><degree-value>9</degree-value><degree-alter>-1</degree-alter><degree-type>add</degree-type></degree>",
            "<root><root-step>F</root-step><root-alter>1</root-alter></root><kind>none</kind>", "<root><root-step>F</root-step></root><kind text=\"tacet\">none</kind>", "<root><root-step>H</root-step></root><kind>major</kind>", "<root><root-step>D</root-step></root><kind>suspended-fourth</kind><degree><degree-value>3</degree-value><degree-type>subtract</degree-type></degree><degree><degree-value>6</degree-value></degree>", "<function>I</function><kind>major</kind>", "<root><root-step>A</root-step></root><kind>unheard-of</kind><degree><degree-value>5</degree-value><degree-type>alter</degree-type><degree-alter>1</degree-alter></degree>"]
            .enumerated().map { "<harmony>\($0.element)</harmony>" + n(["C5", "D5", "E5"][$0.offset % 3], 1, "16th", s: 1) }.joined()])) }]

    private static let damaged: [Made] = [
        Made("nothing") { "" }, Made("no music") { "a letter" }, Made("cut off") { String(file(part([head(1) + whole])).dropLast(60)) }, Made("another kind of file") { "<svg/>" }, Made("without a part") { file() }, Made("a part without bars") { file(part([])) }, Made("without notes") { file(part([head(1) + n("R", 4, s: 1)])) },
        Made("a length that cannot be") { file(part([head(1) + n("C5", 4, "whole", s: 1) + n("D5", -4, "whole", s: 1)])) }, Made("a length that is no number") { file(part([head(1) + n("C5", 4, "whole", s: 1).replacingOccurrences(of: ">4<", with: ">nan<") + whole])) }, Made("a very long note") { file(part([head(1) + n("C5", 999_999, "whole", s: 1)])) },
        Made("no divisions") { file(part([head(0) + whole])) }, Made("a key that cannot be") { file(part([head(1, key: "40") + n("C5", 4, "whole", s: 1)])) }, Made("notes off the piano") { file(part([head(1) + n("C12", 2, "half", s: 1) + n("H5", 1, "quarter", s: 1) + n("Cbbbbb5", 1, "quarter", s: 1)])) },
        Made("packed, and damaged", data: { Data("PK".utf8) + Data(repeating: 7, count: 100) }),
        Made("packed", data: { pack([("META-INF/container.xml", "<container><rootfiles><rootfile full-path=\"own/score.xml\"/></rootfiles></container>"), ("own/score.xml", file(part([head(1) + whole]))), ("other.xml", "<svg/>")]) }),
        Made("packed without a list", data: { pack([("META-INF/other.xml", "<svg/>"), ("score.musicxml", file(part([head(1) + walk])))]) }), Made("packed without music", data: { pack([("picture.png", "none")]) }),
        Made("packed, its end cut off", data: { pack([("score.xml", file(part([head(1) + walk])))]).dropLast(30) }), Made("packed in a way that is not known", data: { var own = pack([("score.xml", file(part([head(1) + walk])))]); let at = own.range(of: Data([0x50, 0x4B, 1, 2]))!.lowerBound + 10; own[at] = 12; return own })]

    /// Files as they lie in an archive, not made smaller.
    static func pack(_ files: [(name: String, text: String)]) -> Data {
        func numbers(_ all: [(value: Int, size: Int)]) -> Data { var out = Data(); for own in all { for byte in 0..<own.size { out.append(UInt8(own.value >> (8 * byte) & 255)) } }; return out }
        var out = Data(), list = Data()
        for own in files {
            let text = Data(own.text.utf8), name = Data(own.name.utf8), sizes = [(text.count, 4), (text.count, 4), (name.count, 2), (0, 2)]
            list.append(numbers([(0x0201_4b50, 4), (20, 2), (20, 2), (0, 2), (0, 2), (0, 4), (0, 4)] + sizes + [(0, 2), (0, 2), (0, 2), (0, 4), (out.count, 4)]))
            list.append(name)
            out.append(numbers([(0x0403_4b50, 4), (20, 2), (0, 2), (0, 2), (0, 4), (0, 4)] + sizes))
            out.append(name)
            out.append(text)
        }
        return out + list + numbers([(0x0605_4b50, 4), (0, 4), (files.count, 2), (files.count, 2), (list.count, 4), (out.count, 4), (0, 2)])
    }

    // MARK: What only the printed page shows

    private static func credit(_ text: String, _ type: String? = nil, page: Int? = nil, justify: String? = nil) -> String { "<credit\(page.map { " page=\"\($0)\"" } ?? "")>\(type.map { "<credit-type>\($0)</credit-type>" } ?? "")<credit-words\(justify.map { " justify=\"\($0)\"" } ?? "")>\(text)</credit-words></credit>" }
    private static let pages: [Made] = [
        Made("a page with its names") { file(part([head(1) + walk, "<print new-system=\"yes\"/>" + whole]), head: "<work><work-title>Tune,  Op. 99</work-title></work><identification><creator type=\"composer\">Nobody</creator><source>Made up</source><rights>free</rights></identification><defaults/>" + credit("Tune, Op. 99") + credit("for the tests", "subtitle") + credit("by Somebody", "arranger") + credit("words of Somebody", "lyricist") + credit("under it") + credit("at the right", justify: "right") + credit("on page 2", page: 2) + credit(" ")) },
        Made("a page that names itself by its credits") { file(part([head(1) + walk]), head: credit("The name") + credit("Who made it", justify: "right") + credit("and who else", justify: "right") + credit("more", justify: "center") + credit("still more")) },
        Made("by bars, not by parts") { "<score-timewise version=\"3.1\"><part-list><score-part id=\"P1\"><part-name>A</part-name></score-part><score-part id=\"P2\"><part-name>B</part-name></score-part></part-list>" + (1...3).map { number in "<measure number=\"\(number)\"><part id=\"P1\">\(number == 1 ? head(1, clefs: ["G2"], staves: nil) : "")\(n("C5", 4, "whole"))</part><part id=\"P2\">\(number == 1 ? head(1, clefs: ["F4"], staves: nil) : "")\(n("C3", 4, "whole", "<notations><technical><fingering>5</fingering></technical></notations>"))</part></measure>" }.joined() + "</score-timewise>" },
        Made("words, colours and frets") { file(part([
            head(1, "<measure-style><multiple-rest>2</multiple-rest></measure-style>") + sign(words("rit. _ _ _ _ _ _ _ _ _", "color=\"#FF0000\" font-size=\"30\" font-family=\"Any\"")) + sign(words(String(repeating: "many words in a row ", count: 5))) + sign(words("f") + words("Allegro (") + "<metronome><beat-unit>quarter</beat-unit><per-minute>100</per-minute></metronome>" + words(")"), "<sound tempo=\"100\" dynamics=\"80\"/>")
                + n("C5", 1, "quarter", s: 1, "<lyric><text>mf</text></lyric><lyric number=\"2\"><text>sun</text></lyric><notations><technical><fret>2</fret><string>3</string><fingering>1</fingering><fingering>3</fingering></technical></notations><notations><fermata/></notations>") + n("+E5", 1, "quarter", s: 1, "<lyric><text>p</text></lyric>") + n("D5", 1, "quarter", s: 1, "<notations print-object=\"no\"><fermata/></notations>", at: "color=\"#00FF00\"") + n("E5", 2, "half", s: 1)
                + back(4) + n("C3", 4, "whole", v: "5", s: 2, "<notations><technical><fingering>5</fingering><fingering placement=\"above\">1</fingering></technical></notations>"),
            sign("<wedge type=\"crescendo\"/>") + sign("<pedal type=\"start\"/><octave-shift type=\"down\" size=\"8\"/>" + words("sim.") + "<dashes type=\"start\" number=\"1\"/>") + sign(words(" ")) + sign("<bracket type=\"start\" line-end=\"none\"/>", "<sound tempo=\"60\"/>") + sign(words("dolce"), "<sound tempo=\"61\" dynamics=\"33\"/>") + sign(words("Vivace"), "<sound tempo=\"62\"/>") + sign("<dynamics><p/></dynamics><metronome><beat-unit>half</beat-unit><per-minute>50</per-minute></metronome>", "<sound tempo=\"100\"/>") + sign("<dynamics><f/></dynamics>", "<sound dynamics=\"90\" tempo=\"9\"/>")
                + "<harmony><numeral><numeral-root>1</numeral-root></numeral><kind>major</kind></harmony><harmony><root><root-step>C</root-step></root><kind>major</kind></harmony>" + whole + sign("<octave-shift type=\"stop\" size=\"8\"/><dashes type=\"stop\" number=\"1\"/>") + sign("<wedge type=\"stop\"/>"),
            n("r", 1, "quarter", s: 1, slur("(1")) + n("C5", 1, "quarter", s: 1) + n("D5", 1, "quarter", s: 1, "<notations><accent/></notations>") + n("r", 1, "quarter", s: 1, slur(")1", "(2")), n("C5", 4, "whole", s: 1, slur(")2"))])) },
        Made("pedals at the beginning of lines") { file(part((0..<14).map { bar in
            (bar == 0 ? head(4) : "") + (bar % 2 == 1 ? sign("<pedal type=\"change\" line=\"no\"/>", staff: 2) : "") + (bar == 12 ? sign("<pedal type=\"stop\"/>", staff: 2, "<offset>2</offset>") : bar % 4 == 2 ? sign("<pedal type=\"stop\" line=\"no\"/>", staff: 2) : "") + (0..<16).map { n(["C5", "E5", "G5", "E5"][$0 % 4], 1, "16th", s: 1) }.joined() + back(16) + n("C3", 4, "quarter", v: "5", s: 2) + on(bar % 3 == 0 ? 0 : 8) + n("gC3", nil, "eighth", v: "5", s: 2) + (bar % 4 == 0 ? sign("<pedal type=\"start\"/>", staff: 2) : "")
        })) },
        Made("rests where a page can be turned") { file(part((0..<70).map { bar in (bar == 0 ? head(2) : "") + (bar % 9 == 8 ? n("r", 4, "half", s: 1) + n("C5", 4, "half", s: 1) : (0..<8).map { n(["C5", "D5", "E5", "F5"][($0 + bar) % 4], 1, "eighth", s: 1) }.joined()) + back(8) + (bar % 7 == 0 ? n("C3", 2, "quarter", v: "5", s: 2) + n("r", 6, "half.", v: "5", s: 2) : n("C3", 8, "whole", v: "5", s: 2)) })) }]

    // MARK: Editions in MEI

    private static func mei(_ bars: String, head: String = "<title>Little <i>tune</i></title>", score: String = "<scoreDef meter.count=\"4\" meter.unit=\"4\"><staffGrp><staffDef n=\"1\" lines=\"5\" clef.shape=\"G\" clef.line=\"2\"/><staffDef n=\"2\" lines=\"5\" clef.shape=\"F\" clef.line=\"4\"/></staffGrp></scoreDef>") -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><mei xmlns=\"http://www.music-encoding.org/ns/mei\" meiversion=\"5.0\"><meiHead><fileDesc><titleStmt>\(head)</titleStmt><pubStmt/></fileDesc></meiHead><music><body><mdiv><score>\(score)<section>\(bars)</section></score></mdiv></body></music></mei>"
    }
    private static func bar(_ name: String, _ upper: String, _ lower: String = "<note dur=\"1\" oct=\"3\" pname=\"c\"/>", _ more: String = "") -> String { "<measure n=\"\(name)\"><staff n=\"1\"><layer n=\"1\">\(upper)</layer></staff><staff n=\"2\"><layer n=\"1\">\(lower)</layer></staff>\(more)</measure>" }
    private static let four = ["c", "d", "e", "f"].map { "<note dur=\"4\" oct=\"5\" pname=\"\($0)\"/>" }.joined()
    private static let editions: [Made] = [
        Made("an edition") { mei(
            bar("1", "<note xml:id=\"first\" dur=\"4\" oct=\"5\" pname=\"c\"/><note dur=\"4\" oct=\"5\" pname=\"d\"/><chord dur=\"2\"><note oct=\"5\" pname=\"c\"/><note oct=\"5\" pname=\"e\" visible=\"false\"/></chord>", "<note xml:id=\"low\" dur=\"2\" oct=\"3\" pname=\"c\"/><rest dur=\"2\"/>", "<fing startid=\"#first\">3</fing><fing startid=\"#low\">5</fing><fing place=\"above\" startid=\"#low\">4</fing><mNum>1</mNum><mNum n=\"2\"/>")
                + "<sb n=\"2\"/><pb n=\"2\"/><scoreDef meter.count=\"4\" meter.unit=\"4\" meter.sym=\"common\"/>" + bar("2", "<tuplet num=\"3\" numbase=\"2\"><note dur=\"4\" oct=\"5\" pname=\"c\"/><note dur=\"4\" oct=\"5\" pname=\"d\"/><note dur=\"4\" oct=\"5\" pname=\"e\"/></tuplet><note dur=\"4\" dots=\"1\" oct=\"5\" pname=\"f\"/><note dur=\"8\" oct=\"5\" pname=\"g\" grace=\"acc\"/><note dur=\"8\" oct=\"5\" pname=\"g\"/>", "<space dur=\"2\"/><chord dur=\"8\" grace=\"unacc\"><note oct=\"3\" pname=\"d\"/></chord><note dur=\"2\" oct=\"3\" pname=\"c\"/>")
                + "<app><lem>" + bar("3", four) + "</lem><rdg>" + bar("3b", four) + "</rdg></app><choice><orig>" + bar("4", "<beam>" + four + "</beam>") + "</orig><reg>" + bar("4b", four) + "</reg></choice><app><rdg>" + bar("5", four) + "</rdg><lem>" + bar("5b", "<mRest/>") + "</lem></app><scoreDef meter.count=\"3\" meter.unit=\"4\"/><scoreDef key.sig=\"2s\"/>" + bar("6", "<app><lem><note dur=\"2\" dots=\"1\" oct=\"5\" pname=\"c\"/></lem><rdg><note dur=\"2\" oct=\"4\" pname=\"c\"/></rdg></app>", "<rest dur=\"2\" dots=\"1\"/>"),
            head: "<title>Little tune, Op. 98</title><title>second</title><respStmt><persName role=\"editor\">Somebody</persName><persName role=\"composer\">Nobody  at all</persName></respStmt><composer>Another</composer>") },
        Made("an edition by a composer") { mei(bar("1", four), head: "<title/><composer><persName>Nobody</persName></composer>") }, Made("an edition by a name alone") { mei(bar("1", four), head: "<composer>Nobody</composer>") }, Made("an edition that is damaged") { String(mei(bar("1", four)).dropLast(20)) },
        Made("an edition of many bars") { mei((1...40).map { bar("\($0)", four, $0 % 8 == 0 ? "<rest dur=\"1\"/>" : "<note dur=\"1\" oct=\"3\" pname=\"c\"/>") }.joined()) }]
}
