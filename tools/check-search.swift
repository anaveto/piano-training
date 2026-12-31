// Checks the search (Search.swift): what it finds first for the words of tools/search-words-*.txt, what must hold for every list, and its time.
//   tools/session/build.sh OUT tools/check-search.swift -O
//   python3 -I tools/list-findables.py > build/findables.json; cp PianoTraining/Meaning.{vectors,words} build/; OUT build/findables.json tools/search-words-*.txt
// Better than that list is the one that the app writes of its own tree (tools/list-settings.sh): words for a setting that it does not have are left out. What must hold for every list is measured on that one.
import Foundation

struct Entry: Decodable { let id: String, name: String, about: String?, place: [String], also: [String] }
var bad = 0
func expect(_ name: String, _ ok: Bool) { if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", name) }

let paths = CommandLine.arguments.dropFirst()
guard let first = paths.first, let entries = try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: URL(fileURLWithPath: first))), paths.dropFirst().allSatisfy(FileManager.default.fileExists) else {
    print("BAD  started without its files: the first lines of check-search.swift name them"); exit(1)
}
let all = entries.map { Findable(id: $0.id, name: $0.name, about: $0.about, place: $0.place, also: $0.also) }
let finder = Finder(all), there = Set(all.map(\.name))

/// Words and the setting that they mean; a setting that stands on several pages is right on any of them.
for path in paths.dropFirst() {
    var name = "", counts: [String: [Int]] = [:], misses: [String] = [], rows = 0, wrong = 0
    for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
        if line.hasPrefix("= ") { name = String(line.dropFirst(2)); continue }
        guard there.contains(name) else { continue }
        for (kind, words) in zip(["as meant", "mistyped"], line.components(separatedBy: " | ")) {
            let found = finder.find(words), place = found.firstIndex { $0.name == name }
            let group = place.map { $0 == 0 ? 0 : $0 < 3 ? 1 : $0 < 10 ? 2 : 3 } ?? 3
            counts[kind, default: [0, 0, 0, 0]][group] += 1
            rows += found.count; wrong += 1
            if group > 0 { misses.append("    \(place.map { "\($0 + 1)" } ?? "none") “\(words)” for \(name); first: \(found.prefix(2).map(\.name).joined(separator: " / "))") }
        }
    }
    print("\(path): first, 2 to 3, 4 to 10, not among ten; \(rows / max(wrong, 1)) rows on average")
    for (kind, four) in counts.sorted(by: { $0.key < $1.key }) { print("    \(kind): \(four.map(String.init).joined(separator: ", ")) of \(four.reduce(0, +))") }
    print(misses.joined(separator: "\n"))
}

/// What must hold for any list that has these entries.
func names(_ typed: String) -> [String] { finder.find(typed).map(\.name) }
let siblings = Dictionary(all.map { ($0.place, 1) }, uniquingKeysWith: +)
let later = all.enumerated().filter { ($1.about != nil || siblings[$1.place]! <= 60 || $0 % 50 == 0) && names($1.name).first != $1.name }.map(\.element.name)
expect("every name, and each fiftieth one of the long lists, typed as it stands, is found first \(later)", later.isEmpty)
for typed in ["xylophone", "banana", "qwrtz", "", " ", "?"] { expect("“\(typed)” finds nothing", names(typed).isEmpty) }
expect("the table of meanings is there", Meaning.table != nil)
for typed in "pizza giraffe passport invoice football toothbrush elephant spaghetti dentist tractor broccoli mortgage".split(separator: " ").map(String.init) where !all.contains(where: { $0.name.localizedCaseInsensitiveContains(typed) }) { expect("“\(typed)” finds nothing", names(typed).isEmpty) }
// Eight other names have "loudness" in them, and come before a name that says it with another word; "metronome" or "ticks" stand in some thirty, so that "click" alone cannot mean the volume.
for (typed, most) in [("loudness", 10), ("click volume", 5), ("click too loud", 5), ("quieter beep", 5), ("volume", 5), ("loud", 10), ("soft", 10), ("metrnome volum", 10)] {
    let place = names(typed).firstIndex(of: "Beat volume")
    expect("“\(typed)” finds the metronome's volume among \(most): place \(place.map { "\($0 + 1)" } ?? "none")", place ?? 99 < most)
}
expect("“where am I in the scoer” finds no chord on A first", names("where am I in the scoer").first == names("where am I in the score").first)
for (typed, name) in [("Bb", "B♭"), ("b flat", "B♭"), ("C#", "D♭"), ("half diminished", "m7♭5"), ("m7b5", "m7♭5"), ("-7", "m7"), ("maj7", "maj7"), ("M7", "maj7"), ("m7", "m7"), ("altered", "7alt"), ("stacatto", "Staccato: held for at most"), ("colour of wrong notes", "Color of wrong notes"), ("wrong notes red", "Color of wrong notes")] {
    // The tree of the app has each kind of chord on C, and some with their names in words. The color of wrong notes may be third.
    let same = ["m7♭5": "Half-diminished seventh", "7alt": "Altered", "D♭": "C♯", "m7": "Minor seventh", "maj7": "Major seventh"][name], first = names(typed).prefix(typed == "wrong notes red" ? 3 : 1)
    expect("“\(typed)” finds \(name) first: \(first.first ?? "nothing")", first.contains { [name, "C" + name, name + " chord", same].contains($0) })
}
let pages = Finder([("1", "Ahead of or behind the beat", "Rhythm"), ("2", "Timing", "Sight reading"), ("3", "Timing", "Rhythm"), ("4", "Rhythms", "Rhythm")].map { Findable(id: $0.0, name: $0.1, about: nil, place: [$0.2], also: []) })
expect("“rhythm timing” finds Timing of the page Rhythm first", pages.find("rhythm timing").first?.id == "3")
expect("“speed” finds the tempo", names("speed").prefix(3).contains("Tempo"))
expect("a word that nothing fits leaves what the other finds", names("asdf metronome").first == names("metronome").first)
expect("no more than asked for", finder.find("e", limit: 7).count == 7)

/// A player does not know the name of a setting, "bigger notes" for "Size of the music": the words that they type for it stand in PianoTraining/Meaning.words, a line for each setting.
let silent = Set(all.filter { $0.about != nil && Meaning.searches[$0.name] == nil }.map(\.name)).sorted()
expect("every setting with an explanation has words that people type for it; without: \(silent)", silent.isEmpty)
let known = Meaning.searches.filter { there.contains($0.key) }.sorted { $0.key < $1.key }.flatMap { one in one.value.flatMap(\.words).map { (one.key, $0) } }
let lost = known.filter { name, words in !names(words).prefix(10).contains(name) }
print("    known words that do not find their setting among ten: \(lost.count) of \(known.count)"); print(lost.map { "    “\($0.1)” for \($0.0)" }.joined(separator: "\n"))
expect("of the known words at most one in 200 does not find its setting among ten", lost.count * 200 <= known.count)

/// What a letter typed may take, in a list as long as all settings, chords and places in orders together; an iPad of 2018 is taken as five times slower than an M4 Pro.
var many = all
var copy = 0
while many.count < 5000 { copy += 1; many += all.map { Findable(id: "\(copy) \($0.id)", name: $0.name, about: $0.about, place: $0.place + ["Order \(copy)"], also: $0.also) } }
/// By the clock of the processor, which goes on only while this runs, whatever else the Mac does.
func seconds(_ work: () -> Void) -> Double { let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID); work(); return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e9 }
var large = finder
let making = (0..<5).map { _ in seconds { large = Finder(many) } }.min()!
expect("made of \(many.count) entries in \(Int(making * 1000)) ms, less than 300", making < 0.3)
var times: [(Double, String)] = []
for text in ["metrnome volum", "how loud is the metronome", "half diminshed sevnth chrod", "b flat minor", "colour of misstakes", "practice in b flat minor"] {
    for count in 1...text.count { let typed = String(text.prefix(count)); times.append(((0..<5).map { _ in seconds { _ = large.find(typed) } }.min()!, typed)) }
}
times.sort { $0.0 < $1.0 }
func ms(_ time: Double) -> String { String(format: "%.1f", time * 1000) }
expect("a letter typed takes \(ms(times[times.count / 2].0)) ms, at most \(ms(times.last!.0)) (“\(times.last!.1)”): five times that is less than 16", times.last!.0 * 5 < 0.016)
exit(bad == 0 ? 0 : 1)
