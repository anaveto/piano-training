// Checks of the music rules and pictures of the sheet music, on the Mac without a simulator.
//   check OUTPUT_DIR     (Bravura.otf stands beside the program)
import os
import SwiftUI

let log = Logger(OSLog.disabled)

var failures = 0
func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAILED:", what) } }
func kind(_ name: String) -> ChordType { ChordType(rawValue: name)! }
func name(_ n: Written) -> String { "CDEFGAB".map(String.init)[n.step % 7] + ["𝄫", "♭", "", "♯", "𝄪"][n.alter + 2] }

for key in 21...108 { expect(Written(key: key).key == key, "key \(key)") }
expect(Written(key: 60) == Written(step: 28, alter: 0), "C4")

let spelled = ["Cm7": "C E♭ G B♭", "E♭m9": "E♭ G♭ B♭ D♭ F", "C♯m7♭5": "C♯ E G B", "F♯m": "F♯ A C♯", "B♭7": "B♭ D F A♭",
               "Baug": "B D♯ F𝄪", "Bdim7": "B D F A♭", "A♭maj7": "A♭ C E♭ G", "Dsus2": "D E A", "Gsus4": "G C D", "Am6": "A C E F♯"]
var found = 0
for root in 0..<12 {
    var line = ""
    for type in ChordType.allCases {
        let chord = Chord(root: root, type: type)
        expect(chord.notes.map { $0.key - chord.notes[0].key } == type.intervals.map(\.semitones), chord.symbol)
        expect(chord.notes[0].key % 12 == root && chord.notes.allSatisfy { abs($0.alter) <= 2 }, chord.symbol)
        let text = chord.notes.map(name).joined(separator: " ")
        if let right = spelled[chord.symbol] { found += 1; expect(right == text, "\(chord.symbol): \(text)") }
        line += "\(chord.symbol) = \(text) | "
        // Every inversion and doubling is written with the chord's own letters.
        let keys = Set(chord.notes.map { $0.key - 12 } + [chord.notes[0].key + 24])
        expect(chord.written(keys).map(\.key) == keys.sorted(), "written \(chord.symbol)")
    }
    print(line)
}
expect(found == spelled.count, "spelled chords found: \(found)")

for (notes, count) in [([60, 62, 64, 65, 67, 69, 71], 1), (Array(60...71), 3), ([60, 64], 1), ([60, 64, 67], 2)] {
    var previous: [Int] = []
    for _ in 0..<20000 {
        let question = nextQuestion(from: notes, count: count, after: previous)
        // In a row a note may follow itself, as in a tune; between two questions it does not.
        expect(question.count == count && question != previous && question.first != previous.last && (count < 3 || Set(question).count > 1), "\(previous) then \(question)")
        previous = question
    }
}
for (notes, count) in [([60], 1), ([60], 3), ([60, 64], 2), ([60, 64], 5)] {
    var previous: [Int] = []
    for _ in 0..<1000 {
        let question = nextQuestion(from: notes, count: count, after: previous)
        expect(question.count == count, "count"); if notes.count > 1 { expect(question != previous, "\(previous) again") }
        previous = question
    }
}

let old = #"{"duration":0.2,"low":60,"high":71,"keys":[0,2,4,5,7,9,11],"count":1}"#
let kept = try! Settings(saved: Data(old.utf8))
expect(Settings().duration == 0.2 && Settings().spacing == 0.2 && kept.spacing == 0.2, "0.2 s defaults")
expect(kept.duration == 0.2 && kept.keys == [0, 2, 4, 5, 7, 9, 11] && kept.repeatCorrect && kept.chords.count == ChordType.allCases.count, "settings of the first version")
expect(try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(kept)) == kept, "settings saved and read")

func keys(_ k: [Int]) -> [[Written]] { k.map { [Written(key: $0)] } }
let pictures: [(String, [[Written]])] = [
    ("C4", keys([60])), ("C♯4 C4 C♯4", keys([61, 60, 61])), ("B4 F♯5 A3", keys([71, 78, 57])), ("C2 E3", keys([36, 52])),
    ("A0 C8", keys([21, 108])), ("10 notes", keys([60, 62, 64, 66, 68, 70, 72, 74, 76, 78])),
    ("E♭m9", [Chord(root: 3, type: kind("m9")).notes]), ("Dsus2", [Chord(root: 2, type: kind("sus2")).notes]),
    ("C6 low", [Chord(root: 0, type: kind("6")).written([36, 48, 52, 55, 57])]), ("Cdim7", [Chord(root: 0, type: kind("dim7")).notes]),
    ("B♭m9 two hands", [Chord(root: 10, type: kind("m9")).written([46, 53, 61, 68, 72])]), ("Baug", [Chord(root: 11, type: kind("aug")).notes])]
// Ear training: the staves stand still, whatever is asked, and every note has its place inside.
func room(_ notes: [Int], _ count: Int) -> StaffLayout.Room {
    let steps = notes.map { Written(key: $0).step }
    return .init(steps: steps.min()!...steps.max()!, count: count)
}
func parts(_ path: Path) -> Set<String> { Set(path.description.components(separatedBy: " h").map { $0.trimmingCharacters(in: .whitespaces) }) }
for (notes, count) in [(Array(60...71), 1), (Array(60...71), 3), (Array(48...72), 2), (Array(21...108), 4), (Array(36...50), 1), (Array(40...80), 11), ([61], 1)] {
    let empty = StaffLayout(moments: [], room: room(notes, count))
    let sheet = CGRect(x: -0.01, y: -0.01, width: empty.width + 0.02, height: empty.height + 0.02)
    var previous: [Int] = []
    for _ in 0..<300 {
        previous = nextQuestion(from: notes, count: count, after: previous)
        let full = StaffLayout(moments: keys(previous), room: room(notes, count))
        expect(full.width == empty.width && full.height == empty.height, "size with \(previous)")
        expect(sheet.contains(full.glyphs.boundingRect) && sheet.contains(full.lines.boundingRect), "\(previous) outside \(sheet) \(full.glyphs.boundingRect) \(full.lines.boundingRect)")
        expect(parts(full.lines).isSuperset(of: parts(empty.lines)), "lines with \(previous)")
        expect(parts(full.glyphs).isSuperset(of: parts(empty.glyphs)), "clefs with \(previous)")
    }
}
// What the staves were not made for still stands on them whole, in the size of the iPad's pages, one row where there is room.
let wide = CGSize(width: 1100, height: 420), tall = CGSize(width: 760, height: 640)
var odd: [(String, [[Written]], StaffLayout.Room?)] = [
    ("C3", keys([48]), room(Array(60...78), 1)), ("eight notes", keys([60, 67, 60, 67, 60, 67, 64, 67]), room(Array(60...78), 3)),
    ("half-whole", keys([61, 62, 64, 65, 67, 68, 70, 71, 73]), .init(steps: 28...38, count: 9)), ("fourteen", keys(Array(60...73)), nil),
    ("high", keys([84, 103, 105, 107, 86]), nil), ("low", keys([21, 24, 60, 23]), nil), ("both", keys([22, 108, 60, 30, 100]), room(Array(60...71), 1)), ("15ma beside 8va", keys([105, 96, 108]), nil),
    ("wide chord", [[36, 48, 64, 103].map(Written.init), [21, 33, 72, 76].map(Written.init), [84, 88, 103].map(Written.init)], nil)]
for _ in 0..<2000 { odd.append(("by chance", keys((0..<Int.random(in: 1...14)).map { _ in Int.random(in: 21...108) }), Bool.random() ? nil : room([Int.random(in: 40...60), Int.random(in: 60...80)], Int.random(in: 1...9)))) }
for (name, moments, room) in odd {
    for area in [wide, tall] {
        let full = StaffLayout.fitting(moments, room, 0, nil, in: area), sheet = CGRect(x: -0.01, y: -0.01, width: full.width + 0.02, height: full.height + 0.02), marks = full.glyphs.boundingRect
        let all = "\(name) \(moments.map { $0.map(\.key) }) in \(Int(area.width))"
        expect(sheet.contains(marks) && sheet.contains(full.lines.boundingRect), "\(all) outside \(sheet) \(marks) \(full.lines.boundingRect)")
        expect(marks.maxX <= full.lines.boundingRect.maxX, "\(all): notes beyond the lines")
        expect(full.scale(in: area) >= 8, "\(all): \(full.scale(in: area)) points a space")
        if area == wide { expect(full.width == StaffLayout(moments: moments, room: room).width, "\(all): broken into rows") }
    }
}
MainActor.assumeIsolated {
    let page = VStack(alignment: .leading) {
        ForEach(0..<8) { index in
            HStack {
                Text(odd[index].0).frame(width: 90)
                NotationView(moments: odd[index].1, room: odd[index].2).frame(width: 1100, height: 300).border(.gray.opacity(0.4))
            }
        }
    }.padding().background(.white).foregroundStyle(.black)
    let renderer = ImageRenderer(content: page); renderer.scale = 1
    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/odd.png"))
}
MainActor.assumeIsolated {
    let still = VStack(alignment: .leading) {
        ForEach([[60...71, 1], [60...71, 3], [21...108, 4]] as [[Any]], id: \.description) { set in
            let notes = Array(set[0] as! ClosedRange<Int>), count = set[1] as! Int
            HStack { ForEach(0..<4) { index in
                NotationView(moments: index == 0 ? [] : keys(nextQuestion(from: notes, count: count, after: [])), room: room(notes, count))
                    .frame(width: 300, height: 220).border(.gray.opacity(0.4))
            } }
        }
    }.padding().background(.white).foregroundStyle(.black)
    let renderer = ImageRenderer(content: still); renderer.scale = 1.4
    let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/still.png"))
}
MainActor.assumeIsolated {
    let sheet = VStack(alignment: .leading) {
        ForEach(0..<3) { row in
            HStack { ForEach(0..<4) { column in
                let picture = pictures[row * 4 + column]
                VStack { Text(picture.0); NotationView(moments: picture.1).frame(width: 300, height: 220) }.border(.gray.opacity(0.4))
            } }
        }
    }.padding().background(.white).foregroundStyle(.black)
    let renderer = ImageRenderer(content: sheet); renderer.scale = 1.4
    let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/notation.png"))
}
print(failures == 0 ? "all checks passed" : "\(failures) failures")
exit(failures == 0 ? 0 : 1)
