import Foundation

/// What can be found: a setting, an entry of a list, or a page.
struct Findable: Identifiable, Equatable, Sendable { let id: String, name: String, about: String?, place: [String], also: [String] }

/// Words that say the same here, of music and of practising: one of a line finds the others, in every setting there is and will be. "_" joins two that are typed apart or as one.
/// Those before ">" find those after it, and not the other way round. "=" begins a line of words for the very same thing.
private let sameWords = """
    = loud soft volume
    = metronome tick click beep
    = tempo speed bpm
    loud louder volume quiet quieter soft softer silent noise sound dynamics
    metronome tick click beep tock pulse clack
    tempo speed bpm pace fast faster slow slower quick rapid hurry
    color tint hue shade
    red green yellow blue orange > color
    wrong mistake error incorrect false bad miss slip fault fail
    right correct perfect
    pause wait delay gap silence break rest
    tired fatigue exhausted > break rest
    size big bigger large larger small smaller zoom tiny huge enlarge magnify shrink font
    finger fingering thumb
    staff stave score sheet notation
    question ask quiz
    begin start first initial launch
    countdown count_off count_in lead_in pre_roll > count
    turn_down turn_up > volume
    level difficulty hard easy grade simple challenge
    transpose transposition key
    key scale tonality
    dark night theme appearance background white border > paper color page
    remind reminder notification notify alert suggest announce
    length duration long short
    order sequence sort random shuffle chance
    early late behind ahead timing rush drag accuracy precise
    strict lenient tolerance tolerant forgiving leeway margin
    show display visible reveal see
    hide hidden invisible disappear conceal
    pedal foot damper sustain
    heart memory memorize
    exercise practice training drill lesson
    session practice training
    keyboard piano midi instrument
    piece song tune
    accompaniment backing band > plays chords bass
    legato smooth connected
    staccato detached
    crescendo diminuendo swell
    rhythm beat groove
    swing shuffle swung jazz triplet
    book library
    bar measure
    meter signature
    animation motion effect transition
    repeat again back review
    new introduce add
    scroll move follow
    cursor pointer playhead marker
    chosen choose select pick filter only
    most maximum limit
    least minimum
    subdivision offbeat > between ticks
    target goal aim
    even steady regular uneven
    statistics progress history results stats
    explain why reason
    listen hear ear
    default reset
    = 2 two second
    = 3 three
    = 4 four fourth
    = 5 five fifth
    = 6 six sixth
    = 7 seven seventh
    = 8 eight
    = 9 nine ninth
    = 11 eleven eleventh
    = 13 thirteen thirteenth
    = 3rds thirds
    = 7ths sevenths
    arpeggio arpeggiated > broken chords
    """

private let pairs = sameWords.split(whereSeparator: \.isWhitespace).filter { $0.contains("_") }.map { Letters($0.replacingOccurrences(of: "_", with: "")) }

/// The keys that a number of signs stands for: "E♭ major" finds "3 flats".
private let signatures = Dictionary(uniqueKeysWithValues: zip(1..., zip(["G", "D", "A", "E", "B", "F♯", "C♯"], ["E", "B", "F♯", "C♯", "G♯", "D♯", "A♯"])).flatMap { count, sharp in [("\(count) sharp\(count > 1 ? "s" : "")", ["\(sharp.0) major", "\(sharp.1) minor"])] }
    + zip(1..., zip(["F", "B♭", "E♭", "A♭", "D♭", "G♭", "C♭"], ["D", "G", "C", "F", "B♭", "E♭", "A♭"])).flatMap { count, flat in [("\(count) flat\(count > 1 ? "s" : "")", ["\(flat.0) major", "\(flat.1) minor"])] })

/// Words that say little: they help to rank and are not asked for.
private let small = Set("""
    a an the of to in on at is am are be it its i my me you your we for and or with do does how what when where which who can could would should want need make let get set
    change turn setting settings option options please up down so that this these there too very as by from if not no app take give have has while will
    """.split(whereSeparator: \.isWhitespace).map(String.init))

/// How words and signs are written, brought to one way for what is typed and for what is found.
private enum Spelling {
    /// American, as the app is: colour, favourite, memorise, practise, metre.
    static func american(_ word: String) -> String {
        guard word.utf8.count > 4 else { return word == "grey" ? "gray" : word }
        // Most words have none of it, which three letters in a row tell soonest.
        guard zip(word.utf8, zip(word.utf8.dropFirst(), word.utf8.dropFirst(2))).contains(where: { ($0, $1.0, $1.1) == (111, 117, 114) || ($0, $1.0) == (105, 115) || ($0, $1.0, $1.1) == (116, 114, 101) }) else { return word }
        var word = word
        if let our = word.range(of: "our", options: .backwards), word.distance(from: word.startIndex, to: our.lowerBound) > 1, ["", "s", "ed", "ing", "ful", "ite", "ites"].contains(word[our.upperBound...]) { word.replaceSubrange(our, with: "or") }
        for (british, own) in [("ise", "ize"), ("ised", "ized"), ("ising", "izing"), ("isation", "ization"), ("metre", "meter"), ("metres", "meters"), ("centre", "center")] where word.hasSuffix(british) { return word.dropLast(british.count) + own }
        return word
    }

    /// Without its endings, so that louder, loudest and loudness are one, and fingerings and finger.
    static func stem(_ word: String) -> String {
        var word = word
        while let ending = ["ings", "ing", "ness", "est", "ers", "er", "ed", "es", "s", "ly"].first(where: { ending in
            if ending == "s", word.hasSuffix("ss") { return false }   // no fault: what is typed and what stands there would both lose it
            return word.hasSuffix(ending) && word.count - ending.count >= (ending == "s" ? 3 : 4)
        }) {
            word.removeLast(ending.count)
            if ending != "s", let last = word.last, word.dropLast().last == last, !"ls".contains(last) { word.removeLast() }
        }
        return word.count > 4 && word.hasSuffix("e") ? String(word.dropLast()) : word
    }

    /// Letters and numbers in small writing; "B♭", "b flat" and "B-flat" are "bb".
    static func words(_ text: String) -> [String] {
        var plain = ""
        if text.utf8.allSatisfy({ $0 < 128 && $0 != 39 }) { plain = text } else { for sign in text { switch sign { case "♭": plain += "b"; case "♯": plain += "#"; case "Δ": plain += "maj"; case "ø": plain += "m7b5"; case "°": plain += "dim"; case "'", "’": break; default: plain.append(sign) } } }
        var words: [String] = []
        // Plain letters need no table of all the writings there are.
        let parts = plain.utf8.allSatisfy { $0 < 128 } ? plain.lowercased().utf8.split { !($0 > 96 && $0 < 123 || $0 > 47 && $0 < 58 || $0 == 35) }.map { Substring($0) }
            : plain.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber && $0 != "#" }
        for part in parts {
            if let sign = part == "flat" ? "b" : part == "sharp" ? "#" : nil, let root = words.last, root.count == 1, "abcdefg".contains(root) { words[words.count - 1] += sign } else { words.append(american(String(part))) }
        }
        return words
    }

    private static let spoken = ["half": "half", "diminished": "dim", "dim": "dim", "augmented": "aug", "aug": "aug", "minor": "m", "min": "m", "mi": "m", "major": "maj", "maj": "maj", "ma": "maj", "dominant": "", "dom": "",
        "suspended": "sus", "sus": "sus", "added": "add", "add": "add", "flat": "b", "sharp": "#", "seventh": "7", "seven": "7", "ninth": "9", "nine": "9", "eleventh": "11", "eleven": "11", "thirteenth": "13", "thirteen": "13",
        "sixth": "6", "six": "6", "fifth": "5", "five": "5", "fourth": "4", "four": "4", "second": "2", "two": "2", "fully": "full", "altered": "alt", "alt": "alt", "chord": "", "chords": ""]
    private static let long = spoken.keys.filter { $0.count > 2 }.sorted().map { ($0, Letters($0)) }

    /// A chord or a key in one writing, whichever it is in: "B♭−7", "Bbm7" and "b flat minor seventh" are "bbm7". Nothing where it is something else. `mends`: which words may be one of these mistyped.
    static func sign(_ text: String, mends: (String) -> Bool = { _ in false }) -> String? {
        guard text.utf8.count < 60 else { return nil }
        let all = Array(text)
        var said: [String] = [], at = 0
        while at < all.count {
            let sign = all[at], before = at > 0 ? all[at - 1] : " ", after = at + 1 < all.count ? all[at + 1] : " "
            at += 1
            switch sign {
            case "♭": said.append("b")
            case "♯", "#": said.append("#")
            case "ø": said.append("half"); said.append("dim")
            case "°": said.append("dim")
            case "Δ": said.append(after.isNumber ? "maj" : "maj7")
            case "+": said.append(before.isNumber ? "#" : "aug")
            case "-", "−": if before.isNumber { if after.isNumber { said.append("b") } } else if !(before.isLetter && after.isLetter) { said.append("m") }
            case "/": if !before.isNumber || !after.isNumber { return nil }
            case " ", "(", ")", ",": break
            case _ where sign.isNumber: said.append(String(sign))
            case _ where sign.isLetter:
                var end = at
                while end < all.count, all[end].isLetter { end += 1 }
                let run = String(all[(at - 1)..<end]), low = run.lowercased()
                if before.isNumber, ["th", "nd"].contains(low) { at = end; continue }
                if low == "o", after.isNumber || end < all.count && all[end].isNumber { said.append("dim"); at = end; continue }
                if let word = spoken[low] { said.append(word); at = end; continue }
                if low.count > 2, mends(low), let near = long.map({ ($0.0, Letters(low).cost(to: $0.1, atMost: low.count > 6 ? 22 : low.count > 3 ? 13 : 8).whole) }).min(by: { $0.1 < $1.1 }), near.1 < 100 { said.append(spoken[near.0]!); at = end; continue }
                var rest = Substring(run)
                while let first = rest.first {
                    if let part = ["maj", "min", "dim", "aug", "sus", "add", "dom", "alt", "ma", "mi"].first(where: { rest.lowercased().hasPrefix($0) }) { said.append(spoken[part]!); rest = rest.dropFirst(part.count); continue }
                    // "Dmja9": two letters swapped.
                    if !said.isEmpty, rest.count > 2, let part = ["maj", "min", "dim", "aug", "sus", "add"].first(where: { Letters(rest.prefix(3).lowercased()).cost(to: Letters($0), atMost: 8).whole <= 8 }) { said.append(spoken[part]!); rest = rest.dropFirst(3); continue }
                    if said.isEmpty, "abcdefgABCDEFG".contains(first) { said.append(first.lowercased()) } else if first == "M" { said.append("maj") } else if first == "m" { said.append("m") } else if first == "b" { said.append("b") } else if first == "o", rest.count == 1, end < all.count, all[end].isNumber { said.append("dim") } else { return nil }
                    rest = rest.dropFirst()
                }
                at = end
            default: return nil
            }
        }
        let one = said.joined().replacingOccurrences(of: "fulldim7", with: "dim7").replacingOccurrences(of: "fulldim", with: "dim7").replacingOccurrences(of: "full", with: "").replacingOccurrences(of: "halfdim7", with: "m7b5").replacingOccurrences(of: "halfdim", with: "m7b5").replacingOccurrences(of: "79", with: "9")
        return one.contains("half") ? nil : one
    }

    /// The root of a sign, and what stands after it.
    static func root(_ sign: String) -> (String, String)? {
        guard let first = sign.first, "abcdefg".contains(first), !["dim", "aug", "add", "alt"].contains(where: sign.hasPrefix) else { return nil }
        let root = sign.dropFirst().first.map { "b#".contains($0) } == true ? 2 : 1
        return (String(sign.prefix(root)), String(sign.dropFirst(root)))
    }

    static let sameKey = ["c#": "db", "db": "c#", "d#": "eb", "eb": "d#", "f#": "gb", "gb": "f#", "g#": "ab", "ab": "g#", "a#": "bb", "bb": "a#"]
}

/// A word as its letters, with a mark for each letter in it that rules most others out at once.
struct Letters: Sendable {
    let codes: [UInt8], marks: UInt64
    /// With a number or a sharp in it: such a sign is right or wrong, never nearly right.
    let isSign: Bool

    init(_ word: String) {
        codes = Array(word.utf8)
        marks = codes.reduce(0) { $0 | 1 << UInt64($1 & 63) }
        isSign = codes.contains { $0 < 58 }
    }

    /// What is wrong between what is typed and a word: 10 for a letter missing, too many or another one, 8 for two swapped, 7 for one doubled, 3 more at the first letter. `begun`: the same for a word not yet typed to its end.
    func cost(to other: Letters, atMost limit: Int) -> (whole: Int, begun: Int) {
        let none = 1000, m = codes.count, n = other.codes.count, slips = limit / 7
        guard m <= n + slips, (marks & ~other.marks).nonzeroBitCount <= slips, m > 4 || n <= m + slips else { return (none, none) }
        let width = min(n, m + slips)
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: 3 * (width + 1)) { row in
            codes.withUnsafeBufferPointer { a in other.codes.withUnsafeBufferPointer { b in
                var last = 0, here = width + 1, old = 2 * (width + 1)
                row[0] = 0
                if width > 0 { for j in 1...width { row[j] = 10 * j + 3 } }
                for i in 1...max(m, 1) where m > 0 {
                    row[here] = 10 * i + 3
                    var best = row[here]
                    if width > 0 { for j in 1...width {
                        let first = i == 1 || j == 1 ? 3 : 0
                        var cost = a[i - 1] == b[j - 1] ? row[last + j - 1] : row[last + j - 1] + 10 + first
                        cost = min(cost, row[last + j] + (i > 1 && a[i - 1] == a[i - 2] ? 7 : 10 + first), row[here + j - 1] + (j > 1 && b[j - 1] == b[j - 2] ? 7 : 10 + first))
                        if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { cost = min(cost, row[old + j - 2] + 8) }
                        row[here + j] = cost
                        best = min(best, cost)
                    } }
                    if best > limit + 8 { return (none, none) }
                    (old, last, here) = (last, here, old)
                }
                let whole = width == n ? row[last + n] : none, begun = (0...width).map { row[last + $0] }.min()!
                return (whole <= limit ? whole : none, begun <= limit ? begun : none)
            } }
        }
    }
}

/// Finds by a name, a part of it, a word of the explanation or of the page, with letters wrong, and by other words for the same. Made once when a search begins; `find` answers at each letter typed.
/// Every word typed is held against every word there is, as SymSpell and Fuse.js do it; a name counts more than an explanation, the beginning of a word more than its middle, as in fzf. How it fits together is the app's own.
struct Finder: Sendable {
    /// Where a word stands: in which entry, and what it counts there.
    private struct Spot { let entry: Int32, weight: Float }

    private let all: [Findable]
    /// How many words that say something a name has.
    private let lengths: [Float]
    private let titles: [String]
    /// Every word there is, and after them those of `sameWords` that no entry has.
    private var words: [Letters] = [], spots: [[Spot]] = []
    /// The number of a word without its ending, the words that share it, and how long the first of two words is that stand here as one.
    private var stems: [Int] = [], families: [[Int]] = [], joints: [Int] = [], stemNumbers: [String: Int] = [:]
    /// For each word without its ending the lines of `sameWords` that it stands in, and for each line those found by it.
    private var lines: [[Int]] = [], others: [[Int]] = [], equal: [Bool] = []
    /// Chords and keys in one writing, by the alphabet, each with its entries.
    private let signs: [(sign: String, spots: [Spot])]
    /// What the texts mean, where there is a table for it: a row for each text that differs, and which rows an entry has.
    private let meaning: Meaning?
    private var texts: [Float] = [], rows: [[Int32]] = []
    /// And the rows of the searches that are known to mean it.
    private var asks: [[Int32]] = []
    /// The entries that each known search means.
    private let known: [String: [Int]]
    /// Which entries are one of a long list, and which have others under them.
    private let isListed: [Bool], isPage: [Bool]
    /// Which entries are a chord or a key.
    private let isSign: [Bool]

    init(_ given: [Findable], meaning: Meaning? = Meaning.table, searches: [String: [Meaning.Searches]] = Meaning.searches) {
        let all = given.map { one in signatures[one.name].map { Findable(id: one.id, name: one.name, about: one.about, place: one.place, also: one.also + $0) } ?? one }
        self.all = all
        self.meaning = meaning
        var numbers: [String: Int] = [:], texts: [String] = [], spots: [[Spot]] = [], joints: [Int] = [], lengths: [Float] = [], titles: [String] = [], signs: [String: [Spot]] = [:], splits: [String: [String]] = [:], known: [String: [Int]] = [:]
        func split(_ text: String) -> [String] {
            if let words = splits[text] { return words }
            let words = Spelling.words(text)
            splits[text] = words
            return words
        }
        var pages: [[String]: Int] = [:], pageOf: [Int] = [], siblings: [Int] = [], placeNumbers: [[Int]?] = []
        for one in all {
            let page = pages[one.place] ?? pages.count
            if page == pages.count { pages[one.place] = page; siblings.append(0); placeNumbers.append(nil) }
            pageOf.append(page); siblings[page] += 1
        }
        /// A tune, a place in an order: one of a long list, which is looked for by its name.
        let isListed = all.indices.map { siblings[pageOf[$0]] > 60 && all[$0].about == nil && searches[all[$0].name] == nil }, ownSigns = all.map { Spelling.sign($0.name) }
        // The rows of a page, which say what it is about.
        var under: [[String]: [String]] = [:]
        for (entry, one) in all.enumerated() where !isListed[entry] && ownSigns[entry]?.isEmpty != false { under[one.place, default: []].append(one.name) }
        for (entry, one) in all.enumerated() {
            var weights: [Int: Float] = [:]
            func add(_ word: String, _ weight: Float, joint: Int = 0) {
                let number = numbers[word] ?? texts.count
                if number == texts.count { numbers[word] = number; texts.append(word); spots.append([]); joints.append(joint) } else if joint == 0 { joints[number] = 0 }
                weights[number] = max(weights[number] ?? 0, weight)
            }
            let name = split(one.name)
            for (words, weight) in [(name, 1)] + one.also.map({ (split($0), 0.85) }) + [(split(one.about ?? ""), 0.5)] + (isListed[entry] ? [] : under[one.place + [one.name]] ?? []).map({ (split($0), 0.3) }) as [([String], Float)] {
                for (at, word) in words.enumerated() { add(word, at == 0 && weight == 1 ? 1.05 : weight) }
                // Two words typed as one: "sightreading".
                if weight > 0.5, !isListed[entry] { for (a, b) in zip(words, words.dropFirst()) where a.count + b.count > 5 && !small.contains(a) && !small.contains(b) { add(a + b, weight * 0.95, joint: a.count) } }
            }
            if let numbers = placeNumbers[pageOf[entry]] { for number in numbers { weights[number] = max(weights[number] ?? 0, 0.45) } } else {
                for word in one.place.flatMap(split) { add(word, 0.45) }
                placeNumbers[pageOf[entry]] = one.place.flatMap(split).map { numbers[$0]! }
            }
            for (number, weight) in weights { spots[number].append(Spot(entry: Int32(entry), weight: weight)) }
            lengths.append(Float(max(name.filter { !small.contains($0) }.count, 1)))
            titles.append(name.joined(separator: " "))
            for (sign, weight) in [(ownSigns[entry], 1)] + one.also.map({ (Spelling.sign($0), 0.95) }) as [(String?, Float)] {
                guard let sign, !sign.isEmpty else { continue }
                signs[sign, default: []].append(Spot(entry: Int32(entry), weight: weight))
                // A kind of chord finds it on each root, after the kind itself.
                if let (_, kind) = Spelling.root(sign), kind.count > 1 { signs[kind, default: []].append(Spot(entry: Int32(entry), weight: weight * 0.6)) }
            }
        }
        // Of the known searches the words that neither the app nor the table has, "quavers", "semitone", as if they stood in the explanation.
        let own = texts.count
        var abouts: [String: Set<String>] = [:]
        for one in all where searches[one.name] != nil { abouts[one.name, default: []].insert(one.about ?? "") }
        for (entry, one) in all.enumerated() {
            guard let searches = searches[one.name] else { continue }
            var new: Set<Int> = []
            for words in Self.asked(one, searches, abouts[one.name]!).map(split) {
                known[words.joined(separator: " "), default: []].append(entry)
                for word in words where word.count > 2 && numbers[word] ?? own >= own && meaning?.rank(word) == nil {
                    if numbers[word] == nil { numbers[word] = texts.count; texts.append(word); spots.append([]); joints.append(0) }
                    if new.insert(numbers[word]!).inserted { spots[numbers[word]!].append(Spot(entry: Int32(entry), weight: 0.5)) }
                }
            }
        }
        self.known = known
        let equal = sameWords.split(separator: "\n").map { $0.hasPrefix("=") }
        let sides = sameWords.split(separator: "\n").map { $0.drop { $0 == "=" }.split(separator: ">").map { $0.split(separator: " ").map { Spelling.american($0.replacingOccurrences(of: "_", with: "")) } } }
        for word in sides.joined().joined() where numbers[word] == nil { numbers[word] = texts.count; texts.append(word); spots.append([]); joints.append(0) }
        var stems: [Int] = [], families: [[Int]] = [], stemNumbers: [String: Int] = [:]
        for (number, text) in texts.enumerated() {
            let stem = joints[number] > 0 ? text : Spelling.stem(text), family = stemNumbers[stem] ?? families.count
            if family == families.count { stemNumbers[stem] = family; families.append([]) }
            stems.append(family); families[family].append(number)
        }
        var lines = [[Int]](repeating: [], count: families.count), others: [[Int]] = []
        for side in sides {
            for stem in Set(side[0].map { stems[numbers[$0]!] }) { lines[stem].append(others.count) }
            others.append(Set(side.last!.map { stems[numbers[$0]!] }).sorted())
        }
        (self.lengths, self.titles, self.spots, self.joints, self.lines, self.others, self.equal) = (lengths, titles, spots, joints, lines, others, equal)
        (words, self.stems, self.families, self.stemNumbers) = (texts.map(Letters.init), stems, families, stemNumbers)
        self.isListed = isListed
        isSign = ownSigns.map { $0?.isEmpty == false }
        isPage = all.indices.map { !isListed[$0] && under[all[$0].place + [all[$0].name]] != nil }
        self.signs = signs.map { ($0.key, $0.value) }.sorted { $0.sign < $1.sign }
        guard let meaning else { return }
        var rowOf: [[String]: Int32] = [:]
        func row(_ words: [String]) -> [Int32] {
            if let row = rowOf[words] { return row < 0 ? [] : [row] }
            let vector = meaning.vector(words)
            rowOf[words] = vector == nil ? -1 : Int32(self.texts.count / meaning.size)
            self.texts += vector ?? []
            return vector == nil ? [] : [rowOf[words]!]
        }
        // A chord or a key is a sign, which no word is near to but those that people type for it.
        rows = all.enumerated().map { entry, one in
            if isListed[entry] || ownSigns[entry]?.isEmpty == false && searches[one.name] == nil { return [] }
            let name = split(one.name), about = split(one.about ?? ""), place = one.place.last.map(split) ?? []
            return row(name) + (about.isEmpty ? [] : row(name + about)) + row(place + name + one.also.flatMap(split) + about) + (under[one.place + [one.name]].map({ row(name + name + $0.prefix(12).flatMap(split)) }) ?? [])
        }
        asks = all.enumerated().map { entry, one in rows[entry].isEmpty ? [] : (searches[one.name].map { Self.asked(one, $0, abouts[one.name]!) } ?? []).flatMap { row(split($0)) } }
    }

    /// What someone typed who meant this entry: of those that are called the same, what goes with its explanation, and what goes with none of theirs.
    private static func asked(_ one: Findable, _ searches: [Meaning.Searches], _ abouts: Set<String>) -> [String] {
        searches.filter { $0.about == one.about ?? "" || !abouts.contains($0.about) }.flatMap(\.words)
    }

    /// A word as it is meant to be: itself where it is one, else the word that it begins, else the nearest one, of the app or of the language, the frequent before the rare.
    private func mended(_ typed: String) -> String {
        guard let meaning, typed.count > 2, stemNumbers[Spelling.stem(typed)] == nil else { return typed }
        let own = Letters(typed), length = own.codes.count
        guard !own.isSign else { return typed }
        var best: (cost: Float, codes: [UInt8])?
        // A word as rare as "jaz" is more likely one mistyped.
        if let rank = meaning.rank(typed) { if rank < 12000 { return typed }; best = (9, own.codes) }
        let limit = length < 4 ? 10 : length < 7 ? 13 : length < 11 ? 22 : 30
        for (number, word) in words.enumerated() where joints[number] == 0 && !word.isSign && word.codes.count > 2 {
            if word.codes.count > length,   // no fault: one as long that begins so is the same, and that one went back before
               word.codes.starts(with: own.codes) { return typed }
            let cost = Float(own.cost(to: word, atMost: limit).whole)
            if cost < 1000, cost < best?.cost ?? 1000 { best = (cost, word.codes) }
        }
        for (word, rank) in meaning.words {
            let cost = Float(own.cost(to: word, atMost: limit).whole) + 2.5 * Float(rank) / 30000
            if cost < best?.cost ?? 1000 { best = (cost, word.codes) }
        }
        return best.map { String(decoding: $0.codes, as: UTF8.self) } ?? typed
    }

    /// How near each entry is to what is typed, by what the words mean.
    private func near(_ typed: [String]) -> [Float]? {
        guard let vector = meaning?.vector(typed) else { return nil }
        let near = products(vector, texts)
        return rows.indices.map { entry in
            guard let name = rows[entry].first else { return 0 }
            let own = 0.32 * near[Int(name)] + 0.68 * rows[entry].dropFirst().reduce(-1) { max($0, near[Int($1)]) }
            // By how much a known search counts less than the name and its explanation: tried from 0.6 to 1 on the words of tools/search-words-*.txt.
            return max(own, 0.8 * asks[entry].reduce(-1) { max($0, near[Int($1)]) })
        }
    }

    private func products(_ one: [Float], _ all: [Float]) -> [Float] {
        let size = one.count
        return one.withUnsafeBufferPointer { a in all.withUnsafeBufferPointer { b in
            (0..<(all.count / size)).map { row in
                var sum = SIMD8<Float>.zero
                for at in stride(from: 0, to: size, by: 8) { sum += UnsafeRawPointer(a.baseAddress! + at).loadUnaligned(as: SIMD8<Float>.self) * UnsafeRawPointer(b.baseAddress! + row * size + at).loadUnaligned(as: SIMD8<Float>.self) }
                return sum.sum()
            }
        } }
    }

    /// The words that one typed word may mean, each with how sure that is, from 0 to 1.
    private func meant(_ typed: String) -> [(word: Int, sure: Float)] {
        let own = Letters(typed), stem = stemNumbers[Spelling.stem(typed)], length = own.codes.count
        var sure = [Float](repeating: 0, count: words.count), found: [Int] = [], isKnown = false, isBegun = false
        func add(_ word: Int, _ value: Float) { if sure[word] == 0 { found.append(word) }; sure[word] = max(sure[word], value) }
        for (number, word) in words.enumerated() {
            let codes = word.codes
            if codes == own.codes { add(number, 1); isKnown = true; continue }
            if !own.isSign, stems[number] == stem { add(number, 0.92); isKnown = true; continue }
            if codes.count > length {
                guard own.marks & ~word.marks == 0, length > joints[number] else { continue }
                if codes.starts(with: own.codes) { add(number, 0.75 + 0.2 * Float(length) / Float(codes.count)); isBegun = true } else if length > 2, joints[number] == 0, !word.isSign, codes.indices.dropLast(length - 1).contains(where: { codes[$0...].starts(with: own.codes) }) { add(number, 0.6) }
            } else if codes.count > 3, 5 * codes.count >= 3 * length, !word.isSign, own.codes.starts(with: codes) { add(number, 0.7 * Float(codes.count) / Float(length)) }
        }
        // A word that is one is not another one mistyped.
        if !isKnown, !own.isSign, length > 2 {
            // "weather" is no "weaker"; "cord" may be a chord.
            let limit = length < 4 ? 8 : meaning?.rank(typed) != nil ? 10 : length < 7 ? 13 : length < 11 ? 22 : 30
            var near: [(word: Int, cost: Int)] = [], least = 1000
            for (number, word) in words.enumerated() where !word.isSign && word.codes.count > 2 {
                let (whole, begun) = own.cost(to: word, atMost: limit), cost = min(whole, length > 4 ? begun + 4 : 1000)
                if cost < 1000 { near.append((number, cost)); least = min(least, cost) }
            }
            for (number, cost) in near where cost <= least + 3 { for one in families[stems[number]] { add(one, (isBegun ? 0.65 : 0.8) - 0.015 * Float(cost)) } }
        }
        // Another word for it.
        var also: [Int: Float] = [:]
        for number in found where sure[number] > (length < 4 ? 0.9 : 0.6) || !isKnown && !isBegun && sure[number] > 0.4 {
            for line in lines[stems[number]] { for other in others[line] { also[other] = max(also[other] ?? 0, (equal[line] ? 0.96 : 0.6) * sure[number]) } }
        }
        for (stem, value) in also { for number in families[stem] { add(number, value) } }
        return found.map { ($0, sure[$0]) }
    }

    /// The entries that a chord or a key means, each with how sure that is.
    private func signed(_ typed: String) -> [Spot] {
        // "sixe" by itself is a size, not a six, and "red" is no word of a chord mistyped.
        let isAlone = !typed.contains { $0 == " " || $0 == "-" || $0.isNumber }, mends = { !isAlone && !small.contains($0) && stemNumbers[Spelling.stem($0)] == nil }
        var found: [Spot] = []
        func add(_ sign: String, _ sure: Float, begins: Bool = false) {
            var low = 0, high = signs.count
            while low < high { let middle = (low + high) / 2; if signs[middle].sign < sign { low = middle + 1 } else { high = middle } }
            while low < signs.count, begins ? signs[low].sign.hasPrefix(sign) : signs[low].sign == sign {
                let part = signs[low].sign == sign ? 1 : 0.8 * Float(sign.count) / Float(signs[low].sign.count)
                found += signs[low].spots.map { Spot(entry: $0.entry, weight: $0.weight * sure * part) }
                low += 1
            }
        }
        for (text, sure) in [(typed, 1), (typed.lowercased(), 0.8)] as [(String, Float)] {
            guard let sign = Spelling.sign(text) ?? Spelling.sign(text, mends: mends), typed.count > 2 || sign.count > 1 else { continue }
            add(sign, sure, begins: sign.count > 1 && sign.contains { $0.isNumber || $0 == "#" })
            guard let (root, kind) = Spelling.root(sign) else { continue }
            // A root alone may be a key.
            if kind.isEmpty { add(root + "maj", sure * 0.95); add(root + "m", sure * 0.8) }
            if let same = Spelling.sameKey[root] { add(same + kind, sure * 0.9) }
            if kind.count > 1 { add(kind, sure * 0.7) }
        }
        return found
    }

    func find(_ typed: String, limit: Int = 60) -> [Findable] {
        // Each word with the piece of what is typed that it comes from: "b flat" is one word of two pieces.
        let pieces = typed.split(whereSeparator: \.isWhitespace).map(String.init)
        var asked = Spelling.words(typed)
        guard !asked.isEmpty || !pieces.isEmpty else { return [] }
        var title = asked.joined(separator: " ")

        // The longest run of pieces that is a chord or a key.
        var chord: [Spot] = [], together: String?
        search: for count in stride(from: min(pieces.count, 7), to: 0, by: -1) {
            for start in 0...(pieces.count - count) {
                let run = pieces[start..<(start + count)].joined(separator: " ")
                if count == 1, pieces.count > 1, small.contains(run.lowercased()) { continue }
                chord = signed(run)
                guard !chord.isEmpty else { continue }
                // Its words are asked for as one.
                let inside = Spelling.words(run)
                together = inside.joined(separator: " ")
                if let first = asked.indices.first(where: { asked[$0...].starts(with: inside) }) { asked.replaceSubrange(first..<(first + inside.count), with: [together!]) }
                break search
            }
        }
        // "chagne" and "teh" say as little as what they are meant to be.
        for (at, word) in asked.enumerated() where word != together && word.count > 2 && !small.contains(word) && stemNumbers[Spelling.stem(word)] == nil {
            if let meant = small.first(where: { $0.count > 2 && Letters(word).cost(to: Letters($0), atMost: 8).whole <= 8 }) { asked[at] = meant }
        }
        // Two words that are written as one elsewhere: "count off", "pre-roll", and "cont off" too.
        for at in asked.indices.dropLast().reversed() where at + 1 < asked.count && asked[at].count > 1 && asked[at] != together && asked[at + 1] != together {
            let both = asked[at] + asked[at + 1], own = Letters(both)
            // "am I" is no A minor, written "ami".
            if !(small.contains(asked[at]) && small.contains(asked[at + 1])), stemNumbers[Spelling.stem(both)].map({ families[$0].contains { joints[$0] == 0 && words[$0].codes == own.codes } }) == true { asked.replaceSubrange(at...(at + 1), with: [both]) } else if both.count > 5, let pair = pairs.first(where: { own.cost(to: $0, atMost: 10).whole <= 10 }) { asked.replaceSubrange(at...(at + 1), with: [String(decoding: pair.codes, as: UTF8.self)]) }
        }
        for (at, word) in asked.enumerated() where word != together { asked[at] = mended(word) }
        // A word that neither the app nor the language has, "asdf", and that no word is near to, leaves what the others find.
        let told = asked.filter { $0 == together || $0.count < 3 || small.contains($0) || meaning?.rank($0) != nil || Letters($0).isSign || !meant($0).isEmpty }
        if told.count < asked.count, told.contains(where: { !small.contains($0) }) { asked = told; title = told.joined(separator: " ") }
        let run = together.flatMap { asked.firstIndex(of: $0) }
        var near = near(asked)
        // A sign alone, "C#", means itself: no other chord or key is near to it.
        if together != nil, asked.count == 1 { for entry in all.indices where isSign[entry] { near?[entry] = 0 } }

        let meantSigns = Set(chord.lazy.filter { $0.weight >= 0.95 }.map { Int($0.entry) })
        var score = [Float](repeating: 0, count: all.count), named = score, matched = score, total: Float = 0, words: Float = 0
        let onlySmall = asked.allSatisfy(small.contains)
        // The one word typed stands in the name itself: before a name that says the same with another word. The fewer names have it, the more it tells.
        var stands = [Bool](repeating: false, count: asked.count == 1 ? all.count : 0)
        for (place, word) in asked.enumerated() {
            // `told`: a single word that the explanation has as well.
            var best = [Float](repeating: 0, count: all.count), inName = best, told = asked.count == 1 ? best : []
            func add(_ spots: [Spot], _ sure: Float) {
                for spot in spots {
                    let entry = Int(spot.entry), worth = spot.weight * sure
                    if worth > best[entry] { best[entry] = worth }
                    if !told.isEmpty, spot.weight == 0.5, sure > told[entry] { told[entry] = sure }
                    if spot.weight >= 0.95, sure > inName[entry] { inName[entry] = sure }
                    if sure == 1, spot.weight >= 1, !stands.isEmpty { stands[entry] = true }
                }
            }
            if place == run {
                add(chord, 1)
                for spot in chord where spot.weight >= 0.95 { inName[Int(spot.entry)] = lengths[Int(spot.entry)] }
            }
            // The single words of a chord count too, less than the chord: "minor" for whatever else is so called.
            let parts = word.split(separator: " ").map(String.init)
            // "B diminished seventh" stands in "B diminished seventh, tremolo" with all its words.
            var whole = [Float](repeating: 0, count: place == run && parts.count > 1 ? all.count : 0)
            for part in parts {
                var own = whole.isEmpty ? [] : [Float](repeating: 0, count: all.count)
                defer { for entry in whole.indices { whole[entry] += own[entry] / Float(parts.count) } }
                for (number, sure) in meant(part) {
                    if whole.isEmpty { add(spots[number], place == run ? sure * 0.9 : sure) } else { for spot in spots[number] { own[Int(spot.entry)] = max(own[Int(spot.entry)], spot.weight * sure) } }
                    // "B♭ minor" before "B♭m" where it is typed so.
                    if place == run { for spot in spots[number] where spot.weight >= 1 { score[Int(spot.entry)] += 0.02 * sure } }
                }
            }
            // All of them count nearly as the chord itself, some of them little.
            for entry in whole.indices where whole[entry] > 0 { best[entry] = max(best[entry], whole[entry] > 0.85 ? 0.95 * whole[entry] : 0.5 * whole[entry]) }
            if !onlySmall, small.contains(word) {
                for entry in all.indices where inName[entry] > 0.9 { named[entry] += 0.05 }
                continue
            }
            // A rare word says more than one that stands everywhere, and one that nothing fits lowers all alike; a number does not.
            let most = best.max() ?? 0, count = best.reduce(0) { $1 > 0.9 * most ? $0 + 1 : $0 }
            if most == 0, Letters(word).isSign, asked.count > 1 { continue }
            let weight = most == 0 ? 0.4 : max(0.5, min(1, Foundation.log(Float(all.count + 1) / Float(count)) / Foundation.log(Float(all.count + 1)) + 0.2))
            total += weight; words += 1
            for entry in all.indices where best[entry] > 0 { score[entry] += weight * (best[entry] + (told.isEmpty ? 0 : 0.24 * told[entry])); matched[entry] += 1; named[entry] += inName[entry] }
        }
        let known = known[title] ?? []
        guard total > 0 || near != nil || !known.isEmpty else { return [] }
        var found: [(entry: Int, score: Float)] = []
        // Half of the words have to fit, or as many as fit anywhere.
        let needed = min(words / 2, matched.max() ?? 0)
        for entry in all.indices where matched[entry] > 0 && matched[entry] >= needed || words == 0 {
            // What all the words fit is before what some of them fit well.
            let share = words == 0 ? 1 : matched[entry] / words
            found.append((entry, (score[entry] / max(total, 0.1) + 0.29 * min(1, named[entry] / lengths[entry])) * (0.45 + 0.55 * share) + (titles[entry] == title && (run == nil || meantSigns.contains(entry)) ? 1 : 0) + (all[entry].name == typed ? 1 : 0)))
        }
        let bonus = min(0.25, 0.5 / Float(max(1, stands.count { $0 })))
        if !stands.isEmpty { for at in found.indices where stands[found[at].entry] { found[at].score += bonus } }
        // What is typed as it is known: after what is called so, before what has it among other words.
        for entry in Set(known) { if let at = found.firstIndex(where: { $0.entry == entry }) { found[at].score = max(found[at].score, 1.5) } else { found.append((entry, 1.5)) } }
        let least = 0.4 * min(1, found.reduce(0) { max($0, $1.score) })
        found.removeAll { $0.score < least }
        guard let near else { return found.sorted { ($0.score, $1.entry) > ($1.score, $0.entry) }.prefix(limit).map { all[$0.entry] } }
        // One word says little of what is meant: its letters count more, and what they miss has to be nearer.
        // Of those with one word in common the setting that stands nearer to the first page is likelier meant.
        let isOne = asked.count == 1, gain: Float = isOne ? 0 : 3.7, enough: Float = isOne ? 0.5 : 0.24
        // What the letters find gains by what it means; what they miss comes in where it means nearly the same.
        var sum = [Float](repeating: 0, count: all.count)
        for one in found { sum[one.entry] = one.score * (isOne && all[one.entry].name != typed ? 1 - 0.06 * Float(min(2, max(0, all[one.entry].place.count - 1))) : 1) }
        // A tune, a chord, a place in an order has no meaning in the table. Where its letters hold all that is typed, it is as near as the nearest setting.
        let nearest = max(0, near.max() ?? 0)
        if !isOne { for one in found where rows[one.entry].isEmpty { sum[one.entry] += gain * nearest * 0.96 * pow(min(1, score[one.entry] / max(total, 0.1)), 0.4) } }
        for entry in all.indices where sum[entry] > 0 || near[entry] > enough { sum[entry] += isOne && sum[entry] == 0 ? near[entry] : gain * max(0, near[entry]) }
        // What is far behind the best is left out; of a word that thousands have, the best few hundred are put in order.
        // A tune that is called as what was typed, "Countdown", hides no setting.
        let most = all.indices.reduce(Float(0)) { isListed[$1] ? $0 : max($0, sum[$1]) }, bar = 0.45 * (most > 0 ? most : sum.max() ?? 0)
        var order: [(entry: Int, sum: Float)] = []
        for entry in all.indices where sum[entry] > 0 && sum[entry] >= bar { 
            // A setting before a page, and before a tune or a place in an order.
            if all[entry].name != typed, !meantSigns.contains(entry) { sum[entry] *= isListed[entry] ? 0.68 : isPage[entry] ? 0.86 : 1 }; order.append((entry, sum[entry])) }
        if order.count > 600 {
            var steps = [Int](repeating: 0, count: 257)
            let most = sum.max()!
            for one in order { steps[Int(256 * one.sum / most)] += 1 }
            var kept = 0, step = 256
            while step > 0, kept + steps[step] < 600 || kept == 0 { kept += steps[step]; step -= 1 }
            order.removeAll { Int(256 * $0.sum / most) <= step }
        }
        order.sort { ($0.sum, $1.entry) > ($1.sum, $0.entry) }
        // One name on many pages leaves room for others: each further one counts less.
        var times: [String: Int] = [:]
        for at in order.indices { order[at].sum *= pow(0.55, Float(times[titles[order[at].entry], default: 0])); times[titles[order[at].entry], default: 0] += 1 }
        order.sort { ($0.sum, $1.entry) > ($1.sum, $0.entry) }
        return order.prefix(limit).map { all[$0.entry] }
    }
}
