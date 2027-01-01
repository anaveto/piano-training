import Foundation

/// The level of a piece nobody graded, from its composer and its title. The same rule as scripts/app/level_guess.py; the numbers stand in guess.json.
/// level = start + the composer + the features of the title + the composer's kinds + the composer's opus, held between 0 and 11.
struct LevelGuess: Decodable {
    /// What the list says of a composer: `born`, `lv`, `lk`, `ls`. All nil where the list does not hold the composer.
    struct Person: Decodable {
        var born: Int?
        var lv: Double?
        var lk: [String: Double]?
        var ls: [String: Double]?
    }

    let start: Double
    let unknown: Double
    let words: [String: Double]
    let kinds: [String: String]
    let small: Set<String>
    let numbers: [String: Int]
    /// From which to which level two of three pieces lie, for each level that the rule gives, from 0 to 12: "many" where ten or more pieces of the composer are graded, else "few".
    let spans: [String: [[Int]]]?
    let notes: LevelNotes?
    /// So many graded pieces of a composer tell more than the notes of one that is not graded.
    static let known = 10

    private static let manner: Set<String> = ["easy", "children", "grand", "album", "piece", "pedagogic", "transcription"]
    private static let letters: [String: Int] = ["c": 0, "g": 1, "d": 2, "a": 3, "e": 4, "b": 5, "h": 5, "f": -1]
    private static let major: Set<String> = ["major", "dur", "maj", "majeur", "mayor", "maggiore"]
    private static let minor: Set<String> = ["minor", "moll", "min", "mineur", "menor", "minore"]
    private static let flats: Set<String> = ["flat", "b", "es", "bemol", "bemolle"]
    private static let sharps: Set<String> = ["sharp", "#", "is", "diese", "diesis"]
    private static let catalogues: Set<String> = ["bwv", "k", "kv", "hob", "woo", "rv", "hwv", "wq", "sz", "d", "s", "h", "b", "l", "kk", "cd", "bv", "twv"]
    private static let folds: [Character: String] = ["ß": "ss", "ł": "l", "ø": "o", "æ": "ae", "œ": "oe", "đ": "d", "ı": "i", "♯": "#", "♭": "b", "ʹ": "", "’": "'", "‘": "'"]
    private static let number = try! NSRegularExpression(pattern: #"\b(op|opus|bwv|hwv|woo|sz|bb|wq|kv?|d|s|hob|rct|twv|l|b|z|jw|cd|kk)\b\.? ?(?:anh\.? ?)?([ivx]+[:/ ])?(\d+)[a-z]?(?:[ ,/]*(?:no\.? ?|nr\.? ?|/)(\d+))?"#)

    static func fold(_ text: String) -> String {
        let plain = text.lowercased().map { folds[$0] ?? String($0) }.joined()
        var out = String.UnicodeScalarView()
        out.append(contentsOf: plain.decomposedStringWithCompatibilityMapping.unicodeScalars.filter { $0.properties.canonicalCombiningClass == .notReordered })
        return String(out)
    }

    /// Runs of letters, runs of digits, and "#". An apostrophe before a last s goes: "children's" is "childrens".
    static func tokens(_ folded: String) -> [String] {
        let s = Array(folded.unicodeScalars)
        func letter(_ i: Int) -> Bool { s.indices.contains(i) && (97...122).contains(s[i].value) }
        func digit(_ i: Int) -> Bool { s.indices.contains(i) && (48...57).contains(s[i].value) }
        var out: [String] = [], run = "", isNumber = false
        func end() { if !run.isEmpty { out.append(run); run = "" } }
        for i in s.indices {
            if letter(i) || digit(i) {
                if digit(i) != isNumber { end() }
                isNumber = digit(i)
                run.unicodeScalars.append(s[i])
            } else if s[i] == "'", letter(i - 1), i + 1 < s.count, s[i + 1] == "s", !letter(i + 2), !digit(i + 2) {
                continue
            } else {
                end()
                if s[i] == "#" { out.append("#") }
            }
        }
        end()
        return out
    }

    /// `graded`: how many pieces of the composer somebody has graded.
    func guess(_ title: String, by person: Person, graded: Int) -> Guess {
        let level = level(of: title, by: person), all = spans?[graded >= Self.known ? "many" : "few"], place = Int(level.rounded())
        return Guess(level: level, span: all.flatMap { $0.indices.contains(place) ? $0[place] : nil })
    }

    func level(of title: String, by person: Person = Person()) -> Double {
        let folded = Self.fold(title), t = Self.tokens(folded)
        var words: Set<String> = [], kinds: Set<String> = [], f: [String: Double] = [:]
        var key: (Int, Bool)?, opus: Int?, number: Int?, lead: Int?, catalogue = false
        for (i, x) in t.enumerated() {
            let next = i + 1 < t.count ? Int(t[i + 1]) : nil, isMinor = Self.minor.contains(x)
            if isMinor || Self.major.contains(x) {
                var j = i - 1, shift = 0
                if j > 0, Self.flats.contains(t[j]), Self.letters[t[j - 1]] != nil { shift = -7; j -= 1 }
                else if j >= 0, Self.sharps.contains(t[j]) { shift = 7; j -= 1 }
                if j >= 0, let at = Self.letters[t[j]] {
                    var v = at + shift
                    if t[j] == "b", x == "dur" || x == "moll", shift == 0 { v = -2 }
                    if isMinor { v -= 3 }
                    key = (abs(v), isMinor)
                }
            }
            if x == "op" || x == "opus", let n = next { opus = n; catalogue = true }
            if x == "no" || x == "nr", let n = next { number = n }
            if Self.catalogues.contains(x), next != nil { catalogue = true }
            if let k = self.kinds[x] { kinds.insert(k) }
            else if x.count > 1, Int(x) == nil, !small.contains(x), !isMinor, !Self.major.contains(x), numbers[x] == nil {
                words.insert(x.count > 4 && x.hasSuffix("s") && !x.hasSuffix("ss") ? String(x.dropLast()) : x)
            }
        }
        if let first = t.first { lead = Int(first).flatMap { $0 < 200 ? $0 : nil } ?? numbers[first] }

        for w in words { f["w:" + w] = 1 }
        for k in kinds { f["k:" + k] = 1 }
        if kinds.isSubset(of: Self.manner) { f["no kind"] = 1 }
        if let key { f["key \(min(key.0, 7))"] = 1; f[key.1 ? "minor" : "major"] = 1 }
        if let opus { f["opus"] = 1; f["opus log"] = Foundation.log(1 + Double(min(opus, 400))) }
        if let number { f["number"] = 1; f["number log"] = Foundation.log(1 + Double(min(number, 100))) }
        if catalogue, opus == nil { f["catalogue"] = 1 }
        if let lead, lead > 0 { f["set"] = 1; f["set log"] = Foundation.log(Double(lead) + 1) }
        f["words"] = Double(min(words.count, 8))
        if !Set(t).isDisjoint(with: ["movement", "mvt", "mov", "movt", "satz", "mouvement"]) { f["movement"] = 1 }
        if !Set(t).isDisjoint(with: ["arr", "arranged", "arrangement"]) { f["arranged"] = 1 }
        if let born = person.born {
            let time = born < 1735 ? "old" : born < 1790 ? "classic" : born < 1870 ? "romantic" : "new"
            for k in kinds { f["k:\(k) \(time)"] = 1 }
        }

        var x = start + (person.lv ?? unknown)
        for (k, v) in f { x += (self.words[k] ?? 0) * v }
        for k in kinds { x += person.lk?[k] ?? 0 }
        if let sets = person.ls, let m = Self.number.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) {
            func part(_ i: Int) -> String { Range(m.range(at: i), in: folded).map { String(folded[$0]) } ?? "" }
            let name = part(1) == "opus" ? "op" : part(1) == "kv" ? "k" : part(1)
            x += sets[name + part(2).trimmingCharacters(in: CharacterSet(charactersIn: ":/ ")) + part(3)] ?? 0
        }
        return (min(max(x, 0), 11) * 10).rounded() / 10
    }
}
