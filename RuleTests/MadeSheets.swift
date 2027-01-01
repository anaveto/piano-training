import Foundation
import Testing

/// Sheets made up for the whole runs: each thing that a page can have at least once, and the edges. Scales, chords and single bars, nothing by anybody.
enum MadeSheets {
    struct Made: Sendable, CustomTestStringConvertible {
        let name: String, make: @Sendable () -> Sheet
        var testDescription: String { name }
    }

    // MARK: How they are written

    static func pitch(_ text: Substring) -> Sheet.Pitch {
        let signs = text.dropFirst().prefix { "#bx".contains($0) }, letter = Array("CDEFGAB").firstIndex(of: text.first!)!
        return Sheet.Pitch(step: letter + 7 * Int(text.dropFirst(1 + signs.count))!, alter: signs.reduce(0) { $0 + ($1 == "#" ? 1 : $1 == "x" ? 2 : -1) })
    }

    /// "C5+E5:8." and after "/" what else there is at it: "~" tied, "g" small, "(1" and ")1" the ends of a slur, "f3" or "f1,-,5" the fingers from the first note on, "below" their place, "!" and "?" a sign that is to be there or not,
    /// "on" and "off" the beam, "^" on the other staff ("^1": only the first note), else a mark, with _ for a space. "s:240" is silence of 240 ticks, "r:0" a rest for the whole bar; "8t" is of a triplet, "16*5in4" five in the time of four.
    static func row(_ text: String) -> [Sheet.Event] {
        text.split(separator: " ").map { word in
            let at = word.firstIndex(of: ":")!, names = word[..<at], parts = word[word.index(after: at)...].split(separator: "/"), size = parts[0]
            var own = Sheet.Event()
            if names == "s" { own.gap = Int(size)!; return own }
            let group = size.firstIndex(of: "*").map { size[size.index(after: $0)...].components(separatedBy: "in").map { Int($0)! } } ?? (size.contains("t") ? [3, 2] : [1, 1])
            own.length = Sheet.Length(type: Int(size.prefix { $0.isNumber })!, dots: size.count { $0 == "." }, actual: group[0], normal: group[1])
            if names != "r" { own.pitches = names.split(separator: "+").map(pitch) }
            for part in parts.dropFirst() {
                switch part {
                case "~": for index in own.pitches.indices { own.pitches[index].isTied = true }
                case "g": own.isGrace = true
                case "below", "above": for index in own.pitches.indices { own.pitches[index].isFingerBelow = part == "below" }
                case "!", "?": for index in own.pitches.indices { own.pitches[index].sign = part == "!" }
                case "on", "off": own.beam = part == "on"
                case "^": for index in own.pitches.indices { own.pitches[index].isAcross = true }
                case "^1": own.pitches[0].isAcross = true
                default:
                    if part.first == "(" { own.slurs = (own.slurs ?? []) + [Sheet.SlurEnd(id: Int(part.dropFirst())!, begins: true)] }
                    else if part.first == ")" { own.slurs = (own.slurs ?? []) + [Sheet.SlurEnd(id: Int(part.dropFirst())!, begins: false)] }
                    else if part.first == "f", part.dropFirst().first?.isNumber == true || part.dropFirst().first == "-" { for (index, finger) in part.dropFirst().split(separator: ",").enumerated() where finger != "-" { own.pitches[index].finger = finger.replacingOccurrences(of: "_", with: "-") } }
                    else { own.marks.insert(part.replacingOccurrences(of: "_", with: " ")) }
                }
            }
            return own
        }
    }

    /// The voices, each with its staff and its bars: an empty one rests, in one with "-" this voice is not there.
    static func sheet(_ voices: [(Int, String)], time: (Int, Int)? = (4, 4), groups: [Int]? = nil, sharps: Int? = 0, pickup: Int? = nil, title: String = "Made up", _ change: (inout Sheet) -> Void = { _ in }) -> Sheet {
        var out = Sheet()
        out.title = title
        let rows = voices.map { ($0.0, $0.1.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }) }
        for number in 0..<rows.map({ $0.1.count }).max()! {
            var bar = Sheet.Bar()
            bar.voices = rows.compactMap { staff, bars in
                let text = number < bars.count ? bars[number] : ""
                return text == "-" ? nil : Sheet.Voice(staff: staff, events: text.isEmpty ? [Sheet.Event(length: .init(type: 0))] : row(text))
            }
            for staff in 0...1 where !bar.voices.contains(where: { $0.staff == staff }) { bar.voices.append(Sheet.Voice(staff: staff, events: [Sheet.Event(length: .init(type: 0))])) }
            out.bars.append(bar)
        }
        out.bars[0].time = time.map { Sheet.Time(beats: $0.0, unit: $0.1, groups: groups) }
        (out.bars[0].sharps, out.bars[0].ticks) = (sharps, pickup)
        change(&out)
        return out
    }

    static func sign(_ name: String, _ tick: Int = 0, staff: Int = 0, _ text: String? = nil, number: Int = 1, above: Bool? = nil) -> Sheet.Sign { Sheet.Sign(name: name, number: number, staff: staff, tick: tick, text: text, isAbove: above) }
    private static func times(_ count: Int, _ text: String) -> String { Array(repeating: text, count: count).joined(separator: " | ") }
    private static let walk = "C5:4 D5:4 E5:4 F5:4", under = "C3:2 G3:2"

    // MARK: The sheets

    static let all: [Made] = notes + times + places + signs + ways + edges

    private static let notes: [Made] = [
        Made(name: "signs at notes") { sheet([
            (0, "D5:4/staccato E5:4/tenuto F#5:4/accent G5:4/strong-accent | A5:8/staccatissimo G5:8/spiccato F#5:8/detached-legato E5:8/stress D5:4/unstress/breath-mark E5:4/caesura/staccato | F#5:2/fermata D5+F#5+A5:4/arpeggiate D5+F#5+A5:4/arpeggiate-down | D5+F#5+A5:4/non-arpeggiate/f1,3,5 D5:4/f1_2 E5:4/f2/below F#5:4/f3/above/staccato/tenuto | C#5:4/! C5:4/? F5:4 F#5:4/! | C5:4/cue D5:4/cue C#5:2 | D5:4/(1/staccato E5:4/staccato F#5:4/)1/staccato G5:4/(2 | A5:2/)2/accent/fermata D5:2/~/fermata | D5:1/fermata"),
            (1, "D3:2/f5 A3:2/f1 | D3+A3:2/f5,1/above F#3:2/accent | D3+F#3+A3:1/arpeggiate | G3:4/mordent A3:4/strong-accent D3:2 | A2+A3:2/f5,-/stem-up G3:2/stem-down | D3:1/tenuto/staccato | r:4 D3:4/staccatissimo r:2/fermata | D3:2/caesura r:2 | D3:1")], sharps: 2) },
        Made(name: "ornaments") { sheet([
            (0, "C5:4/trill-mark D5:4/mordent E5:4/inverted-mordent F5:4/turn | G5:4/inverted-turn A5:4/delayed-turn B5:4/delayed-inverted-turn C6:4/schleifer | B4:4/trill-mark/above_sharp C5:4/mordent/below_natural D5:4/turn/above_flat/below_sharp E5:4/turn/above_double-sharp | F#5:4 G5:4/trill-mark/~ G5:4 A5:4/trill-mark/mordent | C5:4/wavy-line D5:4 E5:4 F5:4/wavy-line-end | C5+E5+G5:4/trill-mark C5+E5:4/mordent/f1,3 G5:4/wavy-line/wavy-line-end Bb5:4/trill-mark | A5:4/trill-mark Bb5:4 B5:4 A5:4/mordent | C5:8/inverted-mordent/staccato D5:16/trill-mark E5:16 F5:4/inverted-turn/trill-mark E5:4/inverted-turn/turn r:4"),
            (1, "C4:2/mordent B3:2/trill-mark | C3:4/trill-mark G3:4/delayed-turn C4:2/mordent | G3:1/wavy-line | G3:1/wavy-line-end | C3:2/turn/below_flat F3:2/inverted-turn/above_natural | C3:1/trill-mark/fermata | F3:1 | C3:2/schleifer/accent C3:2")], sharps: -1) },
        Made(name: "tremolos, glissandos and small notes") { sheet([
            (0, "C5:2/tremolo-1 D5:4/tremolo-2 E5:4/tremolo-3 | C5+E5:2/tremolo-to-3 G5:2 | C5:4/tremolo-to-2 E5:4 G5:8t/tremolo-to-1 E5:8t C5:8t r:4 | C5:2/glissando C6:2 | C6:4/glissando A5:4 G5:4/slide C6:4 | C5:2/glissando D5:2/glissando | C5:8/g/slash D5:4 E5:8/g/long F5:4 G5:16/g A5:16/g B5:2 | C5:16/g/long D5:16/g/long E5:4/accent D5+F5:8/g E5+G5:4 C5:2 E5:8/g D5:8/g | C5:1/tremolo-4 | C6:1/tremolo-to-4 | C5:2 C5:2"),
            (1, "C3:1/tremolo-2 | C3+C4:1/tremolo-3 | G3:2/tremolo-to-3 B3:2 | C3:2/slide C4:2 | C4:4/glissando r:4 C3:2/glissando | G3:8/g/slash G3:1 | C3:2 D3:8/g/(1 E3:8/g F3:2/)1 | C3:1 | C3:2/tremolo-to-2 r:2 | C3:2 C3:2 | ")]) },
        Made(name: "ties and slurs") { sheet([
            (0, "C5:4/(1 D5:4 E5:4 F5:4/)1 | G5:2/(2/(3 A5:2/)3 | B5:4 C6:4/)2 r:2 | C5+E5:2/~ C5+E5:2/~ | C5+E5:4 D5:4/~ D5:2/~ | D5:1/~ | D5:4 E5:2./~ | E5:2 E5:2/(4 | F5:4 G5:4/)4/(5 A5:4 B5:4 | C6:2 B5:4/)5 G5:4/~ | G5:4/(6 A5:2/)6 G5:4/~ | G5:2/~ G5:2"),
            (0, "- | - | - | - | - | G4:2/~ G4:2 | G4:1/(7 | C5:2/~ G4:2/)7 | C4:1/~ | C4:2 E4:2/~ | E4:1 | -"),
            (1, "C3:1/(8 | E3:1/)8 | G3+C4:1/~ | G3+C4:2 C3:2/~ | C3:1/~ | C3:1/~ | C3:2 r:2 | C4:1/~ | C4:2/(9 D4:2 | E4:1 | F4:2/)9 C4:2 | C4:1")], title: "Ties & \"slurs\" <all>") },
        Made(name: "several voices") { sheet([
            (0, "G5:4 A5:4 B5:4 C6:4 | G5:2 r:2 | r:0 | G5:1 | G5:8 A5:8 B5:8 C6:8 D6:2 | E5:4/^ F5:4 G5:2 | C4+E5:2/^1 D5:2 | G5:4/hidden F5:2."),
            (0, "E5:2 D5:2 | s:960 C5:4 B4:4 | C5:2 E5:2 | s:480 E5:4 s:480 F5:4 | C5:1 | - | F4:1 | r:0"),
            (0, "- | r:0 | G4:1 | B4:4 s:1440 | - | - | - | -"),
            (0, "- | - | - | D4:1 | - | - | - | -"),
            (0, "- | - | - | A3:1 | - | - | - | -"),
            (1, "C3:1 | E3:4 F3:4 G3:2 | C3:2 C3:2 | C3:1 | C4:4/^ E4:4/^ G3:4 C4:4/^ | r:0 | C3:1 | C3:1"),
            (1, "- | C3:1 | r:0 | G2:2 s:960 | - | - | - | C2:4 r:2.")]) },
        Made(name: "signs of the key") { sheet([
            (0, "F5:4 F#5:4 F5:4 F5:4 | F#5:4 C5:4/! C#5:4 C5:4 | Cb5:4 Bx4:4 Ebb5:4 D5:4 | F5+F#5:2 F#5:2 | F5:4 F4:4 F#4:4 F#5:4 | E#5:2/~ E#5:2/~ | E#5:4 E5:4 E5:4/? G#5:4 | Gx5:4 G#5:4 G5:4 G5:8/g G#5:4 | B4:2 Bb4:2 | B4:1"),
            (1, "F3:2 F#3:2 | F3+F#3+A3:1 | C3:4 C#3:4/? C3:2 | Bb2:1/~ | Bb2:2 B2:2 | G3:1 | G#3:1 | G3:1 | Bb3+B3:2 Bb3:2 | Bb3:1")], sharps: 0) { $0.isMinor = true } }]

    private static let times: [Made] = [
        Made(name: "neighbouring notes") { sheet([
            (0, "C5+D5:4 F4+G4:4 C5+D5+E5:4 E4+F4+G4:4 | C#5+D#5:4 Eb5+F5:4. F#4+G#4+A4:8 B4+C5+G5:4 | C5+D5:2. G4+A4+B4+C5:4/f1,2,3,4 | C5:4 D5:4 E5+F5:2 | C5:2 C5:4. D5:8 | G4+A4+D5+E5:1 | C5+D5:8 D5+E5:8 E5+F5:8 F5+G5:8 C5+C#5:4 E5+Eb5:4 | C5+D5:2/~ C5+D5:2"),
            (0, "- | - | - | B4:4 C5:4 D5+G4:2 | C5:4 C5:4 C5:4. C5:8 | F4+G4:1 | - | -"),
            (1, "C3+D3:2 A3+B3:2 | G3+A3+B3:1 | C3+D3+G3+A3:2./f5,4,2,1 r:4 | F3+G3:4 G3+A3:4 C3+D3:2 | C3+D3:1 | C3+D3+E3+F3:1 | B2+C3:8 C3+D3:8 D3+E3:8 E3+F3:8 F#3+G3:4 Ab3+B3:4 | G3+A3:1")]) },
        Made(name: "groups of notes") { sheet([
            (0, "C5:8t D5:8t E5:8t F5:4t E5:8t D5:4 r:4 | C5:16*5in4 D5:16*5in4 E5:16*5in4 F5:16*5in4 G5:16*5in4 A5:8*7in4 B5:8*7in4 A5:8*7in4 G5:8*7in4 F5:8*7in4 E5:8*7in4 D5:8*7in4 C5:4 | r:8t C5:8t D5:8t E5:8t F5:8t r:8t G5:2 | C5:8t D5:8t r:8 E5:4 r:4 C5:8 | C5:4t E5:4t G5:4t C5:8*5in4 D5:8*5in4 E5:8*5in4 F5:8*5in4 G5:8*5in4 | C5:8t D5:8/g E5:8t F5:8t C5:16t D5:16t E5:16t D5:8 C5:2 | s:160 D5:8t E5:8t C5:8t s:320 G5:2 | C5:8t D5:16t E5:16t F5:8t C5:2. | C5:16*6in4 D5:16*6in4 E5:16*6in4 D5:16*6in4 E5:16*6in4 F5:16*6in4 G5:2. | C5:32*9in8 D5:32*9in8 C5:32*9in8 D5:32*9in8 C5:32*9in8 D5:32*9in8 C5:32*9in8 D5:32*9in8 C5:32*9in8 G5:2. | C5:8t/off D5:8t/on E5:8t r:4t C5:8t r:2"),
            (1, "C3:4 C3:8t E3:8t G3:8t C3:2 | C3:1 | C3:2t D3:2t E3:2t | C3:4*3in2 D3:4*3in2 E3:4*3in2 C3:2 | C3:2 C3:2 | C3:1 | G3:8t A3:8t B3:8t C3:2. | r:4t C3:8t C3:2. | C3:1 | C3:1 | r:8t r:8t C3:8t C3:2.")]) },
        Made(name: "beams as they are asked for") { sheet([
            (0, "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8 | C5:8 D5:8/off E5:8 F5:8/on G5:8/on F5:8/on E5:8 D5:8/off | C5:16 D5:16 E5:8 F5:8 G5:16 A5:16 G5:8 F5:8 E5:8 D5:8 | C5:8. D5:16 E5:16 F5:8. G5:8 r:8 A5:8 B5:8 | C5:8 D5:4 E5:8 F5:8 G5:4 A5:8 | C5:32 D5:32 E5:16 F5:8 G5:64 F5:64 E5:32 D5:16 C5:8 D5:8/on E5:16/on D5:16/on E5:8/on D5:8 C5:8 | C5:16/g D5:16/g E5:4 D5:16/g/off E5:16/g F5:4/~ F5:8 C5:8/g G5:8 r:4 | C5:8/on D5:8/on E5:8/on F5:8/on G5:8/on F5:8/on E5:8/on D5:8/on"),
            (1, "C3:4 C3:8 D3:8 E3:4. F3:8 | C3:8 r:8 C3:8 r:8 C3:16 r:16 C3:16 r:16 C3:4 | C3:2 C3:8 D3:8 E3:8 F3:8 | C3:1 | r:8 C3:8 D3:8 r:8 C3:8. r:16 C3:4 | C3:1 | C3:2 C3:128 D3:128 E3:64 F3:32 G3:16 C3:8 C3:4 | C3:1")]) },
        Made(name: "an upbeat and bars that are not whole") { sheet([
            (0, "G4:8 | C5:4 D5:8 E5:8 C5:4 | C5:4 D5:8 | E5:8 F5:4 G5:8 | C5:4 C5:4 | C5:2. C5:4 | C5:4. C5:8 C5:4"), (1, "r:8 | C3:2. | C3:4. | C3:2 | C3:2 | C3:1 | C3:2.")], time: (3, 4), sharps: 1, pickup: 240) { $0.bars[2].ticks = 720; $0.bars[3].ticks = 960; $0.bars[5].ticks = 1920 } },
        Made(name: "other metres and keys on the way") { sheet([
            (0, "C5:4 D5:4 E5:4 F5:4 | C5:4 D5:4 E5:4 | C5:4. D5:4. | C5:8 D5:8 E5:4 F5:8 G5:8 A5:8 | C5:2 D5:2 | C5:2 D5:2 E5:2 | C5:8 D5:8 E5:8 F5:8 G5:8 | C5:16 D5:16 E5:16 | C5:4 D5:4 E5:4 F5:4 G5:4 | C5:4. D5:4. E5:4. F5:4. | C5:4 | C5:1"),
            (1, "C3:1 | C3:2. | C3:2. | C3:2 C3:4. | C3:1 | C3:1. | C3:4. C3:4 | C3:8. | C3:2. C3:2 | C3:2. C3:2. | C3:4 | C3:1")]) { own in
                let metres: [(Int, Int)] = [(4, 4), (3, 4), (6, 8), (7, 8), (2, 2), (3, 2), (5, 8), (3, 16), (5, 4), (12, 8), (1, 4), (4, 4)], keys = [0, 7, -7, 3, 3, -4, 6, -6, 1, 5, -1, 0]
                for bar in own.bars.indices { (own.bars[bar].time, own.bars[bar].sharps) = (Sheet.Time(beats: metres[bar].0, unit: metres[bar].1), keys[bar]) }
                own.bars[3].time!.groups = [2, 2, 3]
                own.bars[6].time!.groups = [3, 2]
                own.bars[4].time!.counted = Metre([2, 2], 4).halved
                for bar in [0, 3, 6, 9] { own.bars[bar].signs = [sign("harmony", 0, "C#m7/G#"), sign("harmony", 480, "B♭maj7"), sign("harmony", 720, "F𝄪dim/E𝄫")] }
            } },
        Made(name: "cut time") { sheet([(0, "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8 | C5:2 G5:2 | C5:1"), (1, "C3:2 G3:2 | C3:1 | C3:1")], time: (2, 2)) { $0.bars[0].time!.counted = Metre(2, 2).halved } },
        Made(name: "four four in halves") { sheet([(0, "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8 | C5:2 G5:2 | C5:1 | C5:1"), (1, "C3:2 G3:2 | C3:1 | C3:1 | C3:1")]) { $0.bars[0].time!.counted = Metre(4, 4).halved; $0.bars[2].time = Sheet.Time(beats: 4, unit: 4) } },
        Made(name: "swing") { sheet([
            (0, "C5:8 D5:8 E5:8 F5:8 G5:4 E5:4 | C5:8t D5:8t E5:8t F5:8 G5:8 A5:2 | C5:16 D5:16 E5:16 F5:16 G5:2. | C5:16 D5:16 E5:16 F5:16 G5:8 A5:8 G5:2 | C5:8 D5:8 E5:2. | C5:8 D5:8 C5:2."),
            (1, "C3:4 E3:4 G3:4 E3:4 | C3:8 C3:8 G3:8 G3:8 C3:2 | C3:1 | C3:1 | C3:1 | C3:1")]) { $0.bars[0].swing = 8; $0.bars[2].swing = 0; $0.bars[3].swing = 16; $0.bars[5].swing = 8 } },
        Made(name: "even or swung") { sheet([(0, "C5:8 D5:8 E5:8 F5:8 G5:2 | C5:1"), (1, "C3:1 | C3:1")]) { $0.either = true } },
        Made(name: "swing, and metres in eighths") { sheet([
            (0, "C5:8 D5:8 E5:8 F5:8 G5:2 | C5:8 D5:8 E5:8 F5:4. | C5:8 D5:8 E5:8 F5:8 | r:8 C5:8 r:4 r:8 | C5:8 D5:8 E5:8 F5:8 G5:2"), (1, "C3:1 | C3:2. | C3:2 | r:4 C3:8 r:4 | C3:1")]) { own in
                own.bars[0].swing = 8
                for (bar, metre) in [(1, (6, 8)), (2, (4, 8)), (3, (5, 8)), (4, (4, 4))] { own.bars[bar].time = Sheet.Time(beats: metre.0, unit: metre.1) }
            } },
        Made(name: "a staff that only has the other hand's notes") { sheet([
            (0, "C4:4/^ E4:4/^ G4:2 | C4:4/^ E4:4/^ G4:2 | C5:2 C4:2/^"), (1, "r:0 | r:0 | r:2 r:2"), (1, "- | - | r:0")]) { $0.bars[1].clefs = [Sheet.Clef(staff: 1, tick: 960, sign: "G", line: 2)]; $0.bars[2].clefs = [Sheet.Clef(staff: 1, tick: 0, sign: "F", line: 4)] } }]

    private static let places: [Made] = [
        Made(name: "clefs") { sheet([
            (0, "C5:4 D5:4 C4:4 B3:4 | C3:2 E3:2 | C4:8t D4:8t E4:8t F4:4 G5:2 | C5:1 | C4:4 D4:4 E4:4 F4:4 | C5:2. C4:4 | C5:1 | C5:1 | s:480 C5:2."),
            (0, "- | - | - | E4:1 | - | - | - | - | C4:1"),
            (1, "C3:4 D4:4 E4:4 F4:4 | C5:2 G4:2 | C3:1 | G3:4 A3:4 B3:4 C4:4 | C3:1 | r:0 | C4:4/^ E4:4/^ G4:2/^ | C3:8 D3:8 C4:4 D4:2 | C3:1")]) { own in
                func clef(_ staff: Int, _ tick: Int, _ sign: String, _ line: Int) -> Sheet.Clef { Sheet.Clef(staff: staff, tick: tick, sign: sign, line: line) }
                own.bars[0].clefs = [clef(0, 0, "G", 2), clef(0, 960, "F", 4), clef(1, 480, "G", 2)]
                own.bars[2].clefs = [clef(0, 160, "C", 3), clef(0, 960, "G", 2), clef(1, 0, "F", 4)]
                own.bars[3].clefs = [clef(0, 960, "G", 1), clef(1, 960, "C", 4)]
                own.bars[4].clefs = [clef(0, 0, "G", 2), clef(1, 0, "F", 3), clef(1, 480, "F", 4)]
                own.bars[5].clefs = [clef(0, 1440, "C", 4), clef(1, 700, "G", 2), clef(1, 1200, "F", 4)]
                own.bars[6].clefs = [clef(0, 0, "G", 2), clef(1, 960, "G", 2), clef(1, 1920, "F", 4)]
                own.bars[7].clefs = [clef(1, 480, "C", 1), clef(1, 1100, "F", 5)]
                own.bars[8].clefs = [clef(1, 1, "F", 4), clef(0, 240, "G", 2)]
            } },
        Made(name: "far above and far below") { sheet([
            (0, "C7:4 D7:4 E7:4 F7:4 | G7:4 A7:4 B7:4 C8:4 | C5:4 C7:4 C5:4 C7:4 | C5+C7:2 C7:2 | C7:2/~ C7:2 | C8:1 | C5:2 G7:4 A7:4 | B7:4 A7:4 C5:2 | C3:4 D3:4 C4:2 | B7:4. A7:8 G7:4 F7:4 | C5:1 | F7:1"),
            (1, "C2:4 B1:4 A1:4 G1:4 | F1:4 E1:4 C1:4 A0:4 | C3:2 A0:2 | C1+C2:1 | C3:1 | A0+A1:1 | C1:4 C3:2. | C3:1 | G4:4 A4:4 B5:2 | C3:1 | A0:1 | C2:1")]) },
        Made(name: "octave lines of the page") { sheet([
            (0, "C6:4 D6:4 E6:4 F6:4 | G6:4 C5:4 C6:2 | C4:4 D4:4 C5:2 | C6:1 | C7:1 | C5:4 E6:4 G6:4 C5:4 | C6:1"),
            (1, "C2:4 D2:4 E2:2 | C2:1 | C3:1 | C4:4 D4:4 E4:2 | C1:1 | C3:1 | C2:1")]) { own in
                own.bars[0].octaves = [Sheet.Octaves(staff: 0, to: nil, up: 1), Sheet.Octaves(staff: 1, from: 480, to: nil, up: -1)]
                own.bars[1].octaves = [Sheet.Octaves(staff: 0, from: 0, to: 480, up: 1), Sheet.Octaves(staff: 1, from: 0, to: 960, up: -1)]
                own.bars[2].octaves = [Sheet.Octaves(staff: 0, from: 0, to: 960, up: -1)]
                own.bars[3].octaves = [Sheet.Octaves(staff: 1, from: 0, to: 1440, up: 1)]
                own.bars[4].octaves = [Sheet.Octaves(staff: 0, to: nil, up: 2), Sheet.Octaves(staff: 1, from: 0, to: 1900, up: -2)]
                own.bars[5].octaves = [Sheet.Octaves(staff: 0, from: 480, to: 1440, up: 1), Sheet.Octaves(staff: 0, from: 2400, to: nil, up: 1)]
                own.bars[6].octaves = [Sheet.Octaves(staff: 0, to: nil, up: 1)]
            } },
        Made(name: "a bar with more notes than a line has room for") { sheet([
            (0, "C5:4 D5:4 E5:2 | " + (0..<128).map { "\(["C5", "D5", "E5", "F5"][$0 % 4]):128\($0 == 0 ? "/(1" : $0 == 90 ? "/)1" : "")" }.joined(separator: " ") + " C5:2/~ C5:4 C5:4/(2 | " + (0..<40).map { "\(["C5", "D5", "E5"][$0 % 3]):32/g" }.joined(separator: " ") + " C5:1/)2 | C5:1"),
            (1, "C3:1 | C3:1/(3 | C3:2 r:2 | C3:1/)3")]) { own in
                own.bars[1].signs = [sign("crescendo", 0), sign("f", 480, staff: 1), sign("stop", 960), sign("pedal start", 0, staff: 1), sign("pedal change", 960, staff: 1), sign("pedal stop", 1900, staff: 1)]
                own.bars[1].clefs = [Sheet.Clef(staff: 1, tick: 960, sign: "G", line: 2)]
                own.bars[1].octaves = [Sheet.Octaves(staff: 1, from: 0, to: 480, up: -1)]
                (own.bars[1].opens, own.bars[1].closes) = (true, 2)
            } }]

    private static let signs: [Made] = [
        Made(name: "loud and soft") { sheet([(0, times(10, "C5:8 D5:8 E5:8 F5:8 G5:4/accent F5:4")), (1, times(10, under))]) { own in
            own.bars[0].signs = [sign("p"), sign("crescendo", 480), sign("stop", 1440), sign("f", 1440)]
            own.bars[1].signs = [sign("diminuendo", 0), sign("sfz", 960), sign("pp", 960, staff: 1)]
            own.bars[3].signs = [sign("crescendo", 0, number: 2), sign("stop", 960)]
            own.bars[5].signs = [sign("stop", 1920, number: 2), sign("ff", 0, above: true), sign("mfp", 960), sign("sffz", 1440, staff: 1)]
            own.bars[6].signs = [sign("stop", 0), sign("crescendo", 960, staff: 1, above: true), sign("mp", 960, staff: 1)]
            own.bars[7].signs = [sign("stop", 0, staff: 1), sign("ppppp"), sign("diminuendo", 1900, number: 3)]
            own.bars[8].signs = [sign("fffff", 480), sign("fp", 960), sign("sf", 1440)]
        } },
        Made(name: "pedals") { sheet([(0, times(9, walk)), (1, times(9, under))]) { own in
            own.bars[0].signs = [sign("pedal start", 0, staff: 1), sign("pedal change", 960, staff: 1)]
            own.bars[1].signs = [sign("pedal change", 0, staff: 1), sign("pedal stop", 1440, staff: 1)]
            own.bars[3].signs = [sign("pedal start", 480, staff: 1)]
            own.bars[4].signs = [sign("pedal change", 0, staff: 1), sign("mf", 0)]
            own.bars[7].signs = [sign("pedal start", 0, staff: 1)]
            own.bars[8].signs = [sign("pedal stop", 0, staff: 1), sign("pedal start", 480, staff: 1), sign("pedal stop", 1920, staff: 1)]
        } },
        Made(name: "words and tempo") { sheet([(0, times(8, walk)), (1, times(8, under))]) { own in
            own.tempo = 96
            own.composer = "Nobody"
            own.bars[0].signs = [sign("tempo", 0, "Allegro", number: 132), sign("metronome", 0, "quarter", number: 120), sign("words", 480, staff: 1, "legato"), sign("harmony", 0, "C"), sign("harmony", 960, "D♭m7♭5/F♯"), sign("harmony", 1440, "no chord")]
            own.bars[1].signs = [sign("words", 0, "sotto voce", above: true), sign("tempo", 960, "rit."), sign("metronome", 1440, "eighth..", number: 90)]
            own.bars[2].signs = [sign("rehearsal", 0, "A"), sign("tempo", 0, "a tempo", above: false), sign("words", 0, String(repeating: "very long words ", count: 9))]
            own.bars[3].signs = [sign("metronome", 0, "half.", number: 40), sign("segno", 0), sign("words", 1919, "near its end of the line of it")]
            own.bars[4].signs = [sign("words", 2500, "behind the end"), sign("coda", 960), sign("jump", 1920, "To Coda")]
            own.bars[5].signs = [sign("metronome", 480, "whole", number: 30), sign("metronome", 960, "16th", number: 400), sign("harmony", 0, staff: 1, "G7sus"), sign("harmony", 480, "Em7/")]
            own.bars[7].signs = [sign("jump", 1920, "Fine")]
        } }]

    /// Bars that are told apart by their first note.
    private static func way(_ count: Int, _ change: (inout Sheet) -> Void) -> Sheet {
        sheet([(0, (0..<count).map { "\("CDEFGAB".map(String.init)[$0 % 7])5:2 C5:2" }.joined(separator: " | ")), (1, times(count, "C3:1"))], change)
    }
    private static let ways: [Made] = [
        Made(name: "a repeat") { way(4) { $0.bars[1].opens = true; $0.bars[2].closes = 2; $0.bars[3].edge = "light-heavy" } },
        Made(name: "a repeat from the beginning, three times") { way(3) { $0.bars[1].closes = 3; $0.bars[2].edge = "light-light" } },
        Made(name: "first and second ending") { way(8) { $0.bars[0].opens = true; $0.bars[2].ending = "1"; $0.bars[3].ending = "1"; $0.bars[3].closes = 2; $0.bars[4].ending = "2"; $0.bars[5].opens = true; $0.bars[7].closes = 2; $0.bars[7].edge = "dashed" } },
        Made(name: "endings for several times") { way(7) { $0.bars[1].ending = "1., 3."; $0.bars[1].closes = 2; $0.bars[2].ending = "2."; $0.bars[2].closes = 4; $0.bars[3].ending = "4"; $0.bars[5].ending = "1.-3."; $0.bars[5].closes = 4; $0.bars[6].ending = "4" } },
        Made(name: "da capo al fine") { way(6) { $0.bars[0].opens = true; $0.bars[1].closes = 2; $0.bars[2].signs = [sign("jump", 1920, "Fine")]; $0.bars[2].edge = "light-heavy"; $0.bars[5].signs = [sign("jump", 1920, "D.C. al Fine")] } },
        Made(name: "dal segno and coda") { way(9) { $0.bars[1].signs = [sign("segno")]; $0.bars[3].signs = [sign("jump", 1920, "To Coda")]; $0.bars[5].signs = [sign("jump", 1920, "D.S. al Coda")]; $0.bars[6].signs = [sign("coda")]; $0.bars[2].ending = "1"; $0.bars[2].closes = 2; $0.bars[3].ending = "2" } },
        Made(name: "a dance and its trio") { way(8) { $0.title = "Menuetto"; $0.bars[3].closes = 2; $0.bars[4].signs = [sign("words", 0, "Trio")]; $0.bars[4].opens = true; $0.bars[7].closes = 2; $0.bars[7].signs = [sign("jump", 1920, "Menuetto da capo")] } },
        Made(name: "movements") { way(12) { own in
            own.bars[0].signs = [sign("movement", 0, "First dance")]
            own.bars[3].edge = "light-heavy"
            own.bars[4].signs = [sign("movement", 0, "SECOND DANCE"), sign("tempo", 0, "Presto", number: 160)]
            (own.bars[4].sharps, own.bars[4].time) = (2, Sheet.Time(beats: 2, unit: 2))
            own.bars[6].closes = 2
            own.bars[7].signs = [sign("words", 0, "3. Romance")]
            own.bars[9].isFirst = true
            own.bars[9].signs = [sign("tempo", 0, "Adagio.")]
            own.bars[11].isFirst = true
            own.bars[11].signs = [sign("jump", 1920, "D.C.")]
        } },
        Made(name: "two dances, the first one again") { way(8) { $0.bars[0].signs = [sign("movement", 0, "Bourrée I")]; $0.bars[3].edge = "light-heavy"; $0.bars[4].signs = [sign("movement", 0, "Bourrée II")]; $0.bars[4].isFirst = true; $0.bars[7].signs = [sign("jump", 1920, "Bourrée I da capo")] } },
        Made(name: "a jump that leads nowhere") { way(4) { $0.bars[1].signs = [sign("jump", 1920, "D.S.")]; $0.bars[2].signs = [sign("jump", 960, "Gavotte D.C."), sign("segno")]; $0.bars[3].signs = [sign("jump", 0, "play repeats after D.C. al Fine")] } }]

    private static let edges: [Made] = [
        Made(name: "one bar") { sheet([(0, "C5:1"), (1, "C3:1")]) },
        Made(name: "one short bar") { sheet([(0, "C5:4"), (1, "")], pickup: 480) },
        Made(name: "nothing but rests") { sheet([(0, " | r:2 r:2 | "), (1, " | | r:4 r:2.")]) },
        Made(name: "long rests between notes") { sheet([(0, "C5:1 | | | | | C5:4 r:2. | r:4 r:8 C5:8 r:2 | "), (1, " | | | C3:1 | | | | C3:2 r:2")]) },
        Made(name: "sixty bars") { sheet([(0, times(20, "C5:4 D5:4 E5:4 F5:4 | G5:8 F5:8 E5:8 D5:8 C5:2 | E5:2 r:2")), (1, times(20, "C3:2 G3:2 | C3:1 | r:4 C3:4 G3:2"))], sharps: 4, title: "Nocturne, Op. 99 No. 3") },
        Made(name: "a bar that is too long") { sheet([(0, "C5:1 | C5:1 D5:2 | C5:1"), (1, "C3:1 | C3:1 | C3:1 C3:4")]) { $0.bars[1].isRepaired = true; $0.bars[1].repair = "a half note too many" } },
        Made(name: "a bar that is too short") { sheet([(0, "C5:2 | C5:2. | C5:1"), (1, "C3:4 | C3:1 | C3:2")]) },
        Made(name: "without key and metre") { sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C3:1 | C3:1")], time: nil, sharps: nil, title: "") }]

    /// Each metre with each kind of rhythm, a bar for each.
    static let metres: [(Int, Int, [Int]?)] = [(1, 4, nil), (2, 4, nil), (3, 4, nil), (4, 4, nil), (5, 4, nil), (5, 4, [3, 2]), (6, 4, nil), (2, 2, nil), (3, 2, nil), (4, 2, nil), (3, 8, nil), (4, 8, nil), (5, 8, [2, 3]), (5, 8, nil), (6, 8, nil), (7, 8, [3, 2, 2]), (7, 8, nil), (8, 8, [3, 3, 2]), (9, 8, nil), (9, 8, [2, 2, 2, 3]), (12, 8, nil), (3, 16, nil), (6, 16, nil), (4, 1, nil)]
    static let rhythms = ["8", "16", "8 16 16", "16 16 8", "8. 16", "16 8 16", "8t 8t 8t", "8 8t 8t 8t 8", "4. 8", "32 32 16 8", "16*5in4 16*5in4 16*5in4 16*5in4 16*5in4 8", "4 8 8 8"]
    static func metre(_ own: (Int, Int, [Int]?), pickup: Int? = nil) -> Sheet {
        let whole = own.0 * 1920 / own.1
        let bars = rhythms.enumerated().map { number, rhythm -> String in
            let lengths = rhythm.split(separator: " ").map { row("C5:" + $0)[0].length }
            var left = Double(number == 0 ? pickup ?? whole : whole), words: [String] = [], at = 0
            while left > 2 {
                var length = lengths[at % lengths.count]
                if length.ticks > left + 1 { length = Sheet.Length.filling(Int(left.rounded())) }
                words.append("\(["C5", "D5", "E5"][at % 3]):\(length.type)\(String(repeating: ".", count: length.dots))" + (length.isTuplet ? "*\(length.actual)in\(length.normal)" : ""))
                (left, at) = (left - length.ticks, at + 1)
            }
            return words.joined(separator: " ")
        }
        return sheet([(0, bars.joined(separator: " | ")), (1, "")], time: (own.0, own.1), groups: own.2, pickup: pickup, title: "\(own.0)/\(own.1)")
    }
}

// MARK: - In words

extension Sheet.Event {
    /// Everything that it holds.
    var inFull: String {
        if let gap { return "s\(gap)" + (slurs.map { " \($0.map { "\($0.begins ? "(" : ")")\($0.id)" }.joined())" } ?? "") }
        let notes = pitches.map { own in
            Music.letters[(own.step % 7 + 7) % 7] + (own.alter == 0 ? "" : String(repeating: own.alter > 0 ? "#" : "b", count: abs(own.alter))) + "\(own.step / 7)" + (own.isTied ? "~" : "") + (own.isAcross ? "^" : "") + (own.finger.map { "'" + $0 } ?? "")
                + (own.isFingerBelow.map { $0 ? "v" : "o" } ?? "") + (own.sign.map { $0 ? "!" : "?" } ?? "")
        }
        return (notes.isEmpty ? "r" : notes.joined(separator: "+")) + ":\(length.type)" + String(repeating: ".", count: length.dots) + (length.isTuplet ? "*\(length.actual)/\(length.normal)" : "") + (isGrace ? "g" : "") + marks.sorted().map { "/" + $0 }.joined()
            + (slurs ?? []).map { "/\($0.begins ? "(" : ")")\($0.id)" }.joined() + (slurBegins > 0 ? "/begins \(slurBegins)" : "") + (slurEnds > 0 ? "/ends \(slurEnds)" : "") + (beam.map { $0 ? "/on" : "/off" } ?? "") + (spot.map { "@\(Int($0.x)),\(Int($0.y))" } ?? "")
    }
}

extension Sheet.Bar {
    /// Everything that it holds, in lines.
    var inFull: [String] {
        var out: [String] = []
        if let time { out.append("metre \(time.beats)/\(time.unit)\(time.groups.map { " \($0)" } ?? "")\(time.counted.map { " counted \($0.name)" } ?? "")") }
        if let sharps { out.append("key \(sharps)") }
        if let ticks { out.append("\(ticks) long") }
        out += clefs.map { "clef \($0.sign)\($0.line) of \($0.staff) at \($0.tick)" } + (octaves ?? []).map { "octaves \($0.up) of \($0.staff) from \($0.from) to \($0.to.map(String.init) ?? "the end")" }
        out += (signs ?? []).map { "\($0.name)\($0.number == 1 ? "" : " \($0.number)")\($0.text.map { " \"\($0)\"" } ?? "") of \($0.staff) at \($0.tick)\($0.isAbove.map { $0 ? " above" : " below" } ?? "")" }
        if let opens { out.append("opens \(opens)") }
        if let closes { out.append("closes \(closes)") }
        if let ending { out.append("ending \(ending)") }
        if let edge { out.append("edge \(edge)") }
        if let swing { out.append("swing \(swing)") }
        if let isFirst { out.append("first \(isFirst)") }
        if isRepaired { out.append("repaired") }
        if let repair { out.append("repair \(repair)") }
        return (out.isEmpty ? [] : [out.joined(separator: ", ")]) + voices.map { "  \($0.staff): " + $0.events.map(\.inFull).joined(separator: " ") }
    }
}

extension Sheet {
    var inFull: [String] { ["\"\(title)\" by \"\(composer)\", \(tempo) a minute\(isMinor ? ", minor" : "")\(either.map { ", either \($0)" } ?? "")"] + bars.enumerated().flatMap { number, bar in ["bar \(number)"] + bar.inFull } }
}

extension Node {
    /// On one line, without the brackets of XML.
    var short: String {
        name + (attributes.isEmpty ? "" : "[" + attributes.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ") + "]") + (text.isEmpty ? "" : "=" + text.replacingOccurrences(of: "\n", with: "¶"))
            + (children.isEmpty ? "" : "(" + children.map(\.short).joined(separator: " ") + ")")
    }
}
