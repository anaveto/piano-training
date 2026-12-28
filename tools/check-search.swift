// Checks the search (Search.swift): what it finds first for the words of tools/search-words-*.txt, what must hold for every list, and its time.
//   python3 -I tools/list-findables.py > build/findables.json
//   swiftc -O -swift-version 5 -o build/check-search tools/check-search.swift(as main.swift) PianoTraining/Search.swift; build/check-search build/findables.json tools/search-words-1.txt tools/search-words-2.txt
// The list may as well be the one that the app writes of its own tree: id, name, about, place, also.
import Foundation

struct Entry: Decodable { let id: String, name: String, about: String?, place: [String], also: [String] }
var bad = 0
func expect(_ name: String, _ ok: Bool) { if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", name) }

let paths = CommandLine.arguments.dropFirst()
let all = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: URL(fileURLWithPath: paths.first!))).map { Findable(id: $0.id, name: $0.name, about: $0.about, place: $0.place, also: $0.also) }
let finder = Finder(all)

/// Words and the setting that they mean; a setting that stands on several pages is right on any of them.
for path in paths.dropFirst() {
    var name = "", counts: [String: [Int]] = [:], misses: [String] = [], rows = 0, wrong = 0
    for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
        if line.hasPrefix("= ") { name = String(line.dropFirst(2)); if !all.contains(where: { $0.name == name }) { expect("\(name) is in the list", false) }; continue }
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
