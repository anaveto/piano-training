// The two comparisons of SameTune.swift against the numbers of the program with which they were tried (same-tune.txt: made-up tunes, each with itself,
// with slips, or with another one; bars and quarter notes in a bar | notes as beat,key,length | notes | opti3 | paired), and what they are for.
//   tools/session/build.sh OUT tools/check-sametune.swift -O; check-sametune same-tune.txt [MORE FILES OF THIS KIND]
import Foundation

typealias Note = SameTune.Note
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
func notes(_ text: Substring) -> [Note] {
    text.split(separator: " ").map { note in let parts = note.split(separator: ","); return Note(beat: Double(parts[0])!, key: Int(parts[1])!, length: Double(parts[2])!) }
}

for place in 1..<max(2, CommandLine.arguments.count) {
    let name = CommandLine.arguments[place]
    var most = (0.0, 0.0), count = 0, same = 0
    for line in CommandLine.text(place).split(separator: "\n") {
        let parts = line.split(separator: "|", omittingEmptySubsequences: false), size = parts[0].split(separator: " ")
        if parts.count != 5 || size.count != 2 { stop("\(name) holds no pairs of tunes") }
        let own = SameTune.likeness(notes(parts[1]), notes(parts[2]), bars: Int(size[0])!, beats: Double(size[1])!)
        func value(_ part: Int) -> Double { Double(parts[part].trimmingCharacters(in: .whitespaces))! }
        most = (max(most.0, abs(own.opti3 - value(3))), max(most.1, abs(own.paired - value(4))))
        (count, same) = (count + 1, same + (own.isSame(bars: Int(size[0])!) ? 1 : 0))
    }
    expect("\((name as NSString).lastPathComponent): \(count) pairs, \(same) of them the same tune; at most \(most.0) off in opti3, \(most.1) in the pairs", count > 0 && most.0 < 1e-9 && most.1 < 1e-9)
}

// A tune of eight bars in four, and what becomes of it.
let tune = [60, 62, 64, 67, 65, 64, 62, 64, 60, 57, 60, 62, 64, 65, 67, 69, 67, 64, 62, 60, 59, 62, 60].enumerated().map { place, key -> Note in
    let beat = Double(place) + (place % 3 == 2 ? 0.5 : 0)
    return Note(beat: beat, key: key, length: 0.5)
}
let other = [72, 72, 71, 69, 65, 65, 67, 74, 71, 67, 66, 71, 76, 72, 66, 60, 61, 70, 58].enumerated().map { Note(beat: Double($0.offset) * 1.5, key: $0.element, length: 1.5) }
func known(_ played: [Note]) -> [Bool] { SameTune.recognised(played, tune, bars: 8, beats: 4) }
expect("the tune itself", known(tune) == [true])
expect("an octave higher", known(tune.map { Note(beat: $0.beat, key: $0.key + 12, length: $0.length) }) == [true])
expect("each note a little early or late, and put on the grid", known(SameTune.onGrid(tune.enumerated().map { Note(beat: $1.beat + [0.07, -0.06, 0.04][$0 % 3], key: $1.key, length: $1.length) })) == [true])
expect("every fifth note another one", known(tune.enumerated().map { Note(beat: $1.beat, key: $1.key + ($0 % 5 == 4 ? 2 : 0), length: $1.length) }) == [true])
expect("another tune", known(other) == [false])
expect("nothing, and a single note", known([]) == [false] && known([tune[0]]) == [false])
expect("sixteen bars in two parts, the second one another tune", SameTune.recognised(tune + other.map { Note(beat: $0.beat + 32, key: $0.key, length: $0.length) }, tune + tune.map { Note(beat: $0.beat + 32, key: $0.key, length: $0.length) }, bars: 16, beats: 4) == [true, false])
expect("parts of 4, 7, 8, 12, 18 and 33 bars", [4, 7, 8, 12, 18, 33].map { SameTune.parts($0).map(\.count) } == [[4], [7], [8], [8, 4], [8, 8], [8, 8, 8, 8]])
let sparse = [SameTune.Note(beat: 0, key: 67, length: 4), SameTune.Note(beat: 8, key: 64, length: 4), SameTune.Note(beat: 16, key: 60, length: 4)]
expect("a tune of three notes in eight bars is known by them, and not by one", SameTune.recognised(sparse, sparse, bars: 8, beats: 4) == [true] && SameTune.recognised([sparse[0]], sparse, bars: 8, beats: 4) == [false])
expect("two bars are too short", SameTune.parts(2).isEmpty)
print(bad == 0 ? "all passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
