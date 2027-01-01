import Foundation
import Observation

/// What a piece trains, as counted in its score (work: the list's own tools). The names are those in the file.
enum Trained: String, Codable, CaseIterable, Identifiable {
    case dynamics, voicing, leaps, octaves, chords, doubleNotes = "double", runs, arpeggios, repeated, syncopation, cross, counterpoint, ornaments, pedal

    var id: Self { self }
    var name: String {
        switch self {
        case .dynamics: "Dynamic control"
        case .voicing: "Voicing"
        case .leaps: "Leaps"
        case .octaves: "Octaves"
        case .chords: "Chords"
        case .doubleNotes: "Double notes"
        case .runs: "Runs"
        case .arpeggios: "Arpeggios"
        case .repeated: "Repeated notes"
        case .syncopation: "Syncopation"
        case .cross: "Cross rhythms"
        case .counterpoint: "Counterpoint"
        case .ornaments: "Ornaments"
        case .pedal: "Pedal"
        }
    }

    /// The abilities of the record (SkillMap.swift) that say how well it goes: the ability itself, or what begins with it.
    var abilities: [String] {
        switch self {
        case .dynamics: ["t.loud"]
        case .voicing: ["t.form.sunk", "t.form.outer"]
        case .leaps: ["r.leap", "t.form.reach", "t.form.leaps", "t.form.stride"]
        case .octaves: ["t.form.octaves", "t.form.brokenOctaves", "t.form.heldOctaves"]
        case .chords: ["r.chords", "t.form.solid", "t.form.full"]
        case .doubleNotes: ["t.form.thirds", "t.form.fourths", "t.form.sixths"]
        case .runs: ["t.form.run", "r.sixteenths"]
        case .arpeggios: ["t.form.broken", "t.form.falling"]
        case .repeated: ["t.form.repeated"]
        case .syncopation: ["r.syncopes", "h.syncopes", "h.syncopes16", "r.offbeat"]
        case .cross: ["h.ratio", "r.against"]
        case .ornaments: ["t.form.trills", "t.form.turns"]
        case .counterpoint, .pedal: []
        }
    }
}

/// A piano piece of the list: a whole piece, a movement or one of a set.
struct ListedPiece: Decodable, Identifiable, Hashable {
    enum Era: Int, Decodable, CaseIterable, Identifiable {
        case baroque, classical, romantic, twentieth, modern
        var id: Self { self }
        var name: String { ["Baroque", "Classical", "Romantic", "20th century", "Modern"][rawValue] }
    }

    let id: String
    /// Its place among the composers.
    let c: Int
    /// Title, catalogue number, the set it belongs to.
    let t: String, n: String?, of: String?
    /// Other titles, for the search.
    let also: [String]?
    let era: Era?
    /// How hard it is to play and to read, on the scale of the app; `sure`: 0 by two graders and more, to 4, an estimate alone.
    let play: Double?, sure: Int?, read: Double?
    /// Of an estimate: the levels from which to which two of three such pieces lie.
    let span: [Int]?
    /// The place among the pieces that are listed most, and in how many lists it stands.
    let rank: Int?, lists: Int?, bars: Int?
    /// From 0 to 100: its place among all scores.
    let trains: [String: Int]?
    let tags: [String]?
    /// Where a score is: "typed" is in the app, "imslp" the title of the page there.
    let scores: [[String]]?

    static func == (a: ListedPiece, b: ListedPiece) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var title: String { [t, n ?? ""].filter { !$0.isEmpty }.joined(separator: ", ") }
    func strength(_ what: Trained) -> Int { trains?[what.rawValue] ?? 0 }
    var isTyped: Bool { scores?.contains { $0.first == "typed" || $0.first == "own" } ?? false }
    /// Its number among the user's own scores in the app.
    var mine: String? { scores?.first { $0.first == "own" }?.last }
    var page: String? { scores?.first { $0.first == "imslp" }?.last }
    /// The version at MuseScore that fits; empty where it was looked for and is not there, nothing where nobody looked.
    var museScore: String? { scores?.first { $0.first == "musescore" }?.last }
    var playing: String? { play.map { sure ?? 0 >= 4 ? Guess(level: $0, span: span).text : $0.formatted(.number.precision(.fractionLength(1))) } }
    var reading: String? { read.map { $0.formatted(.number.precision(.fractionLength(1))) } }
    var levels: String { [playing.map { "to play \($0)" }, reading.map { "to read \($0)" }].compactMap { $0 }.joined(separator: " · ") }
}

/// A level that nobody gave: what is shown is how far it can be trusted, "3 to 6". A single number would look like a grading.
struct Guess: Hashable {
    let level: Double
    /// From which to which level two of three pieces with such a guess lie, measured on graded ones; none in a list of before.
    let span: [Int]?
    var text: String { span.flatMap { $0.count == 2 && $0[0] < $0[1] ? "\($0[0]) to \($0[1])" : nil } ?? "about \(Int(level.rounded()))" }
    /// It says how far it can be trusted, and lies within that.
    var isSound: Bool { span.map { $0.count == 2 && (Double($0[0]) - 0.5...Double($0[1]) + 0.5).contains(level) } ?? false }
}

/// The list of piano pieces, and the search in it.
final class PieceList: Sendable {
    struct Composer: Decodable { let name: String, given: String?, born: Int?, died: Int?, also: [String]?
        /// As IMSLP writes the name: "Hahn, Reynaldo".
        let m: String?
        /// How hard the composer's pieces are beside others, by their kind and their opus: for a piece that nobody has graded (LevelGuess.swift).
        let lv: Double?, lk: [String: Double]?, ls: [String: Double]?
    }
    /// A title that nobody has graded, known by name only, and its page at IMSLP.
    struct Bare: Identifiable, Hashable { let c: Int, title: String, guess: Guess?, page: String?; var id: String { "\(c) \(title)" } }
    private struct File: Decodable {
        let composers: [Composer], works: [ListedPiece], titles: [Title]?
        /// Entries that went into another one: an id that was kept somewhere still finds its piece.
        let joined: [String: String]?
        struct Title: Decodable {
            let c: Int, t: String, guess: Guess?
            /// `isNamed`: the page is called by the title and the composer's name; `page`: it is called otherwise.
            var isNamed = false, page: String?
            init(from decoder: Decoder) throws {
                var parts = try decoder.unkeyedContainer()
                (c, t) = (try parts.decode(Int.self), try parts.decode(String.self))
                // 0 where only the page is known.
                let level = parts.isAtEnd ? 0 : try parts.decode(Double.self)
                if !parts.isAtEnd { if let own = try? parts.decode(Bool.self) { isNamed = own } else { page = try parts.decode(String.self) } }
                var span: [Int] = []
                while !parts.isAtEnd { span.append(try parts.decode(Int.self)) }
                guess = level > 0 ? Guess(level: level, span: span.count == 2 ? span : nil) : nil
            }
        }
    }

    private static let own = Bundle.main.url(forResource: "Repertoire", withExtension: "list")
    static let shared = PieceList(own)
    /// Without reading it.
    static let isThere = own != nil

    let composers: [Composer], works: [ListedPiece], bare: [Bare]
    private let places: [String: Int]
    /// The words of each composer's name.
    private let surnames: [Set<String>]
    /// How many pieces of each composer somebody has graded.
    private let graded: [Int: Int]
    /// Each word that stands anywhere, and where: the works first, then the bare titles.
    private let words: [String: [Int32]]
    private let sorted: [String]
    /// The words of letters by their length, for those that are almost right.
    private let lengths: [Int: [(word: String, letters: [UInt8])]]

    /// The checks give one of their own.
    private let rule: LevelGuess?

    /// `file`: the list, packed with LZMA; nothing without it, as in the public copy.
    init(_ file: URL?, rule: LevelGuess? = nil) {
        self.rule = rule
        var own = File(composers: [], works: [], titles: nil, joined: nil)
        if let file {
            do { own = try JSONDecoder().decode(File.self, from: (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data) } catch { log.error("the list of pieces: \(error, privacy: .public)") }
        }
        (composers, works, bare) = (own.composers, own.works, (own.titles ?? []).map { one in Bare(c: one.c, title: one.t, guess: one.guess, page: one.page ?? (one.isNamed ? own.composers[one.c].m.map { "\(one.t) (\($0))" } : nil)) })
        var places = Dictionary(works.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
        for (old, new) in own.joined ?? [:] where places[old] == nil { places[old] = places[new] }
        self.places = places
        graded = works.reduce(into: [:]) { if $1.sure ?? 0 < 3 { $0[$1.c, default: 0] += 1 } }
        log.notice("list of pieces: \(own.works.count) works, \((own.titles ?? []).count) bare titles, \(own.works.filter(\.isTyped).count) with a score")
        let surnames = composers.map { Self.split($0.name) }
        self.surnames = surnames.map(Set.init)
        let names = zip(composers, surnames).map { one, own in Self.split(([one.name, one.given ?? ""] + (one.also ?? [])).joined(separator: " ")) + own.filter { $0.count > 4 }.map(Self.sound) }
        var words: [String: [Int32]] = [:]
        for (place, work) in works.enumerated() {
            for word in Set(names[work.c] + Self.split(([work.t, work.n ?? "", work.of ?? ""] + (work.also ?? [])).joined(separator: " "))) { words[word, default: []].append(Int32(place)) }
        }
        for (place, one) in bare.enumerated() { for word in Set(names[one.c] + Self.split(one.title)) { words[word, default: []].append(Int32(works.count + place)) } }
        (self.words, sorted) = (words, words.keys.filter { $0.first != "~" }.sorted())
        lengths = Dictionary(grouping: sorted.filter { $0.first!.isLetter && $0.utf8.count > 2 }.map { ($0, Array($0.utf8)) }) { $0.1.count }
    }

    subscript(_ id: String) -> ListedPiece? { places[id].map { works[$0] } }
    func composer(_ work: ListedPiece) -> String { name(work.c) }
    /// The rule for a piece that is not in the list; nothing in the public copy.
    private static let rule: LevelGuess? = Bundle.main.url(forResource: "Levels", withExtension: "list").flatMap { file in
        do { return try JSONDecoder().decode(LevelGuess.self, from: (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data) } catch { log.error("the rule for levels: \(error, privacy: .public)"); return nil }
    }
    /// The title that nobody has graded, by its whole name.
    private func bare(_ title: String, by composer: String) -> Bare? {
        Self.split(title).map { words[$0] ?? [] }.min { $0.count < $1.count }?.lazy.filter { $0 >= self.works.count }.map { self.bare[Int($0) - self.works.count] }.first { $0.title == title && self.name($0.c) == composer }
    }

    /// About how hard a piece is that the user adds by its name: as the list has it, or by the rule. `sheet`: its notes, where they are there; nothing where they tell no more than the name.
    func guess(_ title: String, by composer: String, _ sheet: Sheet? = nil) -> Guess? {
        let listed = bare(title, by: composer), place = listed?.c ?? place(of: composer, in: title), graded = place.flatMap { graded[$0] } ?? 0, rule = rule ?? Self.rule
        let person = place.map { let one = composers[$0]; return LevelGuess.Person(born: one.born, lv: one.lv, lk: one.lk, ls: one.ls) } ?? LevelGuess.Person()
        let named = listed?.guess ?? rule?.guess(title, by: person, graded: graded)
        guard let sheet else { return named }
        return graded < LevelGuess.known ? named.flatMap { rule?.notes?.guess(sheet, beside: $0) } : nil
    }
    private func place(of composer: String, in title: String) -> Int? {
        // Typed into the search in one go the composer stands in the title.
        let names = Set(Self.split(composer.isEmpty ? title : composer))
        return names.isEmpty ? nil : composers.indices.filter { let own = surnames[$0]; return !own.isEmpty && own.isSubset(of: names) && (!composer.isEmpty || composers[$0].lv != nil) }.max { a, b in
            func fits(_ one: Int) -> Int { Set(Self.split(composers[one].given ?? "")).intersection(names).count }
            return (fits(a), composers[a].lv == nil ? 0 : 1) < (fits(b), composers[b].lv == nil ? 0 : 1)
        }
    }

    func name(_ place: Int) -> String { [composers[place].given, composers[place].name].compactMap { $0 }.joined(separator: " ") }

    /// The page at IMSLP of a piece that is known by its name alone, as one on the user's list or out of "What is this piece?". Nothing where several pages have that name, or without a composer.
    func page(title: String, composer: String) -> String? {
        let asked = Self.split(title), names = Self.split(composer), by = Set(names.flatMap { [$0, Self.sound($0)] })
        // Every word has to stand there; the places of a word are in order.
        let there = asked.map { words[$0] ?? [] }.sorted { $0.count < $1.count }
        guard let least = there.first, !names.isEmpty else { return nil }
        /// "Au matin, Op. 83" without its number.
        func bare(_ words: [String]) -> [String] { Array(words.prefix { !$0.first!.isNumber }) }
        var exact: Set<String> = [], near: Set<String> = []
        for place in least where there.dropFirst().allSatisfy({ let at = $0.partitioningIndex { $0 >= place }; return at < $0.count && $0[at] == place }) {
            let work = place < works.count ? works[Int(place)] : nil, one = work == nil ? self.bare[Int(place) - works.count] : nil
            guard let page = work?.page ?? one?.page, let c = work?.c ?? one?.c else { continue }
            let own = composers[c], surnames = [own.name] + (own.also ?? []), given = Self.split(own.given ?? "")
            guard let surname = surnames.map(Self.split).first(where: { !$0.isEmpty && $0.allSatisfy { by.contains($0) || by.contains(Self.sound($0)) } }) else { continue }
            // Charlotte Blake is not Eubie Blake; "E. Blake" may be.
            let first = names.filter { word in !surname.contains { $0 == word || Self.sound($0) == Self.sound(word) } }
            guard first.isEmpty || given.isEmpty || first.contains(where: { word in given.contains { $0 == word || Self.sound($0) == Self.sound(word) || min($0.count, word.count) == 1 && $0.first == word.first } }) else { continue }
            // "Etude No. 22" of a set says nothing of the set.
            if work?.of != nil, asked.count < 3, asked.last!.first!.isNumber { continue }
            for name in work.map({ [$0.t, "\($0.t) \($0.n ?? "")"] + ($0.also ?? []) }) ?? [one!.title] {
                let words = Self.split(name)
                if words == asked { exact.insert(page) } else if bare(words) == asked { near.insert(page) }
            }
        }
        return exact.count == 1 ? exact.first : exact.isEmpty && near.count == 1 ? near.first : nil
    }

    // MARK: Search

    /// Small letters without signs, apart at everything that is neither letter nor number: "Op.9/2" is op 9 2.
    static func split(_ text: String) -> [String] {
        let plain = text.replacingOccurrences(of: "♭", with: " flat ").replacingOccurrences(of: "♯", with: " sharp ").replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "ł", with: "l")
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
        var out: [String] = [], now = "", wasNumber = false
        for sign in plain {
            let isNumber = sign.isNumber
            // "op9" and "k331" are two words.
            if !(sign.isLetter || isNumber) || !now.isEmpty && isNumber != wasNumber {
                if !now.isEmpty { out.append(now) }
                now = ""
            }
            if sign.isLetter || isNumber { now.append(sign) }
            wasNumber = isNumber
        }
        if !now.isEmpty { out.append(now) }
        return out.filter { !["the", "in", "from", "for", "and", "no", "nr", "opus", "op", "number"].contains($0) }
    }

    /// A name as it sounds, whatever language wrote it down: Schostakowitsch and Shostakovich, Tschaikowsky and Tchaikovsky, Rachmaninow and Rachmaninoff.
    static func sound(_ word: String) -> String {
        var out = word
        for (from, to) in [("tsch", "c"), ("tch", "c"), ("sch", "s"), ("sh", "s"), ("ch", "c"), ("kh", "c"), ("ff", "v"), ("w", "v"), ("ph", "f"), ("ck", "k"), ("zh", "z"), ("j", "i"), ("y", "i"), ("ii", "i"), ("tz", "z"), ("ts", "z")] {
            out = out.replacingOccurrences(of: from, with: to)
        }
        if out.hasSuffix("f") { out = String(out.dropLast()) + "v" }
        return "~" + out
    }

    /// Letters that are wrong, missing, too many or in the wrong order; more than `most` is not counted further.
    static func slips(_ a: [UInt8], _ b: [UInt8], most: Int) -> Int {
        guard abs(a.count - b.count) <= most else { return most + 1 }
        var before: [Int] = [], last = Array(0...b.count)
        for i in a.indices {
            var row = [i + 1]
            for j in b.indices {
                var least = min(last[j] + (a[i] == b[j] ? 0 : 1), last[j + 1] + 1, row[j] + 1)
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { least = min(least, before[j - 1] + 1) }
                row.append(least)
            }
            if row.min()! > most { return most + 1 }
            (before, last) = (last, row)
        }
        return last[b.count]
    }

    /// The works and the bare titles in which every word stands, the best first. Where none has them all, one word may be missing.
    /// `isSure`: one of them has all the words as they were typed, not only words like them.
    func search(_ text: String, most: Int = 60) -> (works: [ListedPiece], bare: [Bare], isSure: Bool) {
        let asked = Self.split(text)
        guard !asked.isEmpty, !words.isEmpty else { return ([], [], false) }
        var points: [Int32: Double] = [:], hits: [Int32: Int] = [:], sure: [Int32: Int] = [:]
        for (number, word) in asked.enumerated() {
            var own: [Int32: Double] = [:]
            func add(_ found: String, _ worth: Double) { for place in words[found] ?? [] { own[place] = max(own[place] ?? 0, worth) } }
            add(word, 1)
            if word.count > 4 { add(Self.sound(word), 0.8) }
            if word.first!.isLetter {
                // What begins with it, as while typing.
                if word.count > 1 || number == asked.count - 1 {
                    var at = sorted.partitioningIndex { $0 >= word }
                    while at < sorted.count, sorted[at].hasPrefix(word) { add(sorted[at], 0.85); at += 1 }
                }
                let most = word.count >= 7 ? 2 : word.count >= 4 ? 1 : 0
                if most > 0 {
                    let letters = Array(word.utf8)
                    // Hardly anybody gets the first two letters both wrong.
                    for length in letters.count - most...letters.count + most {
                        for (other, own) in lengths[length] ?? [] where own[0] == letters[0] || own[1] == letters[1] || own[0] == letters[1] {
                            let slips = Self.slips(letters, own, most: most)
                            if slips > 0, slips <= most { add(other, slips == 1 ? 0.7 : 0.5) }
                        }
                    }
                }
            }
            for (place, worth) in own {
                (points[place, default: 0], hits[place, default: 0]) = (points[place, default: 0] + worth, hits[place, default: 0] + 1)
                if worth >= 0.8 { sure[place, default: 0] += 1 }
            }
        }
        let need = hits.values.max() == asked.count ? asked.count : max(1, asked.count - 1)
        // Of equal ones those that are listed often come first, then the short titles.
        func rank(_ place: Int32) -> Double {
            guard place < works.count else { return -1 - Double(bare[Int(place) - works.count].title.count) / 1000 }
            let work = works[Int(place)]
            return (work.rank != nil ? 0.5 : 0) + min(0.4, 0.04 * Double(work.lists ?? 0)) - Double(work.title.count) / 1000
        }
        let found = hits.filter { $0.value >= need }.keys.map { ($0, points[$0]! + rank($0)) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
        return (found.lazy.filter { $0.0 < self.works.count }.prefix(most).map { self.works[Int($0.0)] }, found.lazy.filter { $0.0 >= self.works.count }.prefix(most).map { self.bare[Int($0.0) - self.works.count] }, sure.values.contains(asked.count))
    }

    /// The movements of a sonata, the pieces of a set, in their order.
    func parts(of id: String) -> [ListedPiece] {
        guard self[id] != nil else { return [] }
        // The prelude goes before its fugue.
        func place(_ work: ListedPiece) -> String { work.id.replacingOccurrences(of: "-fugue", with: "-q") }
        return works.filter { $0.id.hasPrefix(id + "-") }.sorted { place($0).compare(place($1), options: .numeric) == .orderedAscending }
    }

    /// Those that train the same, of the same time and about as hard, or at least half a level easier (-1) or harder (1); without scores by title and time alone.
    func like(_ work: ListedPiece, _ way: Int = 0, most: Int = 5) -> [ListedPiece] {
        let aim = (work.play ?? 0) + 1.2 * Double(way)
        func far(_ other: ListedPiece) -> Double {
            var sum = 1.2 * abs((other.play ?? 0) - aim) + (other.era == work.era ? 0 : 1) + (other.c == work.c ? 0.3 : 0)
            sum -= 0.8 * Double(Set(work.tags ?? []).intersection(other.tags ?? []).count)
            if work.trains != nil { sum += other.trains == nil ? 3 : Trained.allCases.map { Double(abs(work.strength($0) - other.strength($0))) }.reduce(0, +) / 250 }
            // Of two that are as near, the one that is known better, and the one that can be opened here.
            return sum - min(0.8, 0.06 * Double(other.lists ?? 0)) - (other.rank == nil ? 0 : 0.4) - (other.isTyped ? 0.5 : 0)
        }
        var perComposer: [Int: Int] = [:], out: [ListedPiece] = []
        for (_, other) in works.filter({ other in
            guard other.id != work.id, let play = other.play, other.of != work.t else { return false }
            return way == 0 || Double(way) * (play - (work.play ?? 0)) >= 0.5
        }).map({ (far($0), $0) }).sorted(by: { ($0.0, $0.1.id) < ($1.0, $1.1.id) }) where perComposer[other.c, default: 0] < 2 {
            perComposer[other.c, default: 0] += 1
            out.append(other)
            if out.count == most { break }
        }
        return out
    }
}

extension Array {
    /// The first place at which it holds, where it holds for all that follow.
    func partitioningIndex(_ holds: (Element) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high { let middle = (low + high) / 2; if holds(self[middle]) { high = middle } else { low = middle + 1 } }
        return low
    }
}

/// A piece that the user has something to do with: of the list, or written in by hand.
struct OwnPiece: Codable, Identifiable, Equatable {
    enum State: String, Codable, CaseIterable, Identifiable {
        case want = "Want to play", learning = "Learning", can = "Can play", once = "Once played"
        var id: Self { self }
    }

    var id: String
    var state = State.want
    /// As written in by hand, or as it stood in the list when it was added.
    var title: String, composer: String
    var level: Double?
    /// The level is the app's own estimate; what the user sets takes its place.
    var isGuessed: Bool?
    /// Of an estimate: the levels from which to which two of three such pieces lie.
    var span: [Int]?
    /// The estimate has looked at the notes, and took them (true) or left them.
    var byNotes: Bool?
    var added = Date()
    var begun: Date?, learned: Date?
    /// The days on which it was played.
    var played: [Date] = []
    var book = "", note = ""
    /// Of what is to stay ready: days until it comes back.
    var pause: Int?
    /// The piece in Pieces that it is worked on in.
    var work: String? { didSet { if work != oldValue { byNotes = nil } } }
    /// When it was last played from beginning to end.
    var through: Date?

    /// The level as it is shown: a number where the user set it.
    var playing: String? { level.map { isGuessed == true ? Guess(level: $0, span: span).text : $0.formatted(.number.precision(.fractionLength(1))) } }

    /// It comes back on this day.
    var due: Date? { guard state == .can, let pause, let last = through ?? learned else { return nil }; return Calendar.current.date(byAdding: .day, value: pause, to: last) }
}

/// The user's own list, one file.
@MainActor @Observable
final class Repertoire {
    /// The checks set another folder.
    static var shared = Repertoire()

    private(set) var all: [OwnPiece] = []
    /// Never suggested again.
    private(set) var unwanted: Set<String> = []
    /// Pieces that were read at sight: they are on no list, and another one comes.
    private(set) var seen: Set<String> = []
    /// How pieces were liked, on the list or not, and what the user set for the suggestions.
    private(set) var ratings: [String: Rating] = [:]
    var taste = Taste() { didSet { if taste != oldValue { save() } } }
    @ObservationIgnored private let file: URL
    @ObservationIgnored let list: PieceList
    private struct Saved: Codable { var version = 1, pieces: [OwnPiece], unwanted: Set<String>, books: [Book]? = nil, seen: Set<String>? = nil, ratings: [String: Rating]? = nil, taste: Taste? = nil }

    init(_ root: URL = .applicationSupportDirectory, _ list: PieceList = .shared) {
        file = root.appending(path: "repertoire.json")
        self.list = list
        guard let saved = Kept.read(Saved.self, file, "your repertoire") else { return }
        all = saved.pieces.map(levelled)
        unwanted = saved.unwanted
        seen = saved.seen ?? []
        ratings = saved.ratings ?? [:]
        taste = saved.taste ?? Taste()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(Saved(pieces: all, unwanted: unwanted, seen: seen, ratings: ratings, taste: taste)), to: file)
        } catch { log.error("repertoire not written: \(error, privacy: .public)") }
    }

    subscript(_ id: String) -> OwnPiece? { all.first { $0.id == id } }

    /// With an estimate where a piece is not in the list and has no level, and with the newer one after a better list. What the user set or took away stays so.
    private func levelled(_ piece: OwnPiece) -> OwnPiece {
        guard piece.isGuessed ?? (piece.level == nil), piece.byNotes != true, list[piece.id] == nil, let guess = list.guess(piece.title, by: piece.composer) else { return piece }
        var piece = piece
        (piece.level, piece.isGuessed, piece.span) = ((guess.level * 10).rounded() / 10, true, guess.span)
        return piece
    }

    /// The estimates once more, now that the notes of a piece are there.
    func weigh(_ sheet: (String) -> Sheet?) {
        for var own in all where own.isGuessed == true && own.byNotes == nil {
            guard let notes = own.work.flatMap(sheet) else { continue }
            let guess = list.guess(own.title, by: own.composer, notes)
            own.byNotes = guess != nil
            if let guess { (own.level, own.span) = ((guess.level * 10).rounded() / 10, guess.span) }
            log.notice("repertoire: \(own.id, privacy: .public) \(guess.map { "about \($0.level) by its notes" } ?? "keeps its guess", privacy: .public)")
            put(own)
        }
    }

    /// Changes one of them, or adds it.
    func put(_ piece: OwnPiece) {
        let piece = levelled(piece)
        if let place = all.firstIndex(where: { $0.id == piece.id }) { all[place] = piece } else { all.append(piece) }
        save()
    }

    @discardableResult func add(_ work: ListedPiece, _ state: OwnPiece.State = .want) -> OwnPiece {
        if var own = self[work.id] {
            if own.state != state { move(&own, state); put(own) }
            return own
        }
        var own = OwnPiece(id: work.id, title: work.title, composer: list.composer(work), level: work.play)
        move(&own, state)
        put(own)
        return own
    }

    func move(_ own: inout OwnPiece, _ state: OwnPiece.State) {
        let line = "repertoire: \(own.id) from \(own.state.rawValue) to \(state.rawValue)"
        log.notice("\(line, privacy: .public)")
        own.state = state
        if state == .learning, own.begun == nil { own.begun = .practice }
        if state == .can, own.learned == nil { own.learned = .practice }
    }

    func remove(_ id: String) { log.notice("repertoire: \(id, privacy: .public) taken off the list"); all.removeAll { $0.id == id }; save() }
    func refuse(_ id: String) { log.notice("repertoire: \(id, privacy: .public) not wanted"); unwanted.insert(id); save() }
    func readAtSight(_ id: String) { seen.insert(id); save() }
    func rate(_ id: String, _ rating: Rating?) { ratings[id] = rating; save() }
    /// For the suggestions and the colours.
    var liking: Liking { Liking(values: taste.values(Taste.learned(ratings, list)), hidden: taste.hidden, weight: taste.weight.points) }

    /// Played today; what is to stay ready comes back after a longer time than before when it was played from beginning to end.
    func played(_ id: String, isWhole: Bool = true) {
        guard var own = self[id] else { return }
        let isDue = own.due.map { $0 <= .practice } ?? false
        if !own.played.contains(where: { Calendar.current.isDate($0, inSameDayAs: .practice) }) { own.played.append(.practice) }
        if isWhole {
            if isDue, let pause = own.pause { own.pause = pause * 2 }
            own.through = .practice
        }
        put(own)
    }

    /// The piece was played in Pieces: that is a day on which it was played. `isWhole`: from beginning to end, right and near its tempo; then it is one that can be played.
    func worked(on work: String, isWhole: Bool) {
        guard let own = all.first(where: { $0.work == work }) else { return }
        log.notice("repertoire: \(own.id, privacy: .public) played in Pieces\(isWhole ? ", from beginning to end" : "")")
        played(own.id, isWhole: isWhole)
        if isWhole, var own = self[own.id], own.state != .can { move(&own, .can); put(own) }
    }

    /// Whether the piece of Pieces is one that is to stay ready and has come back.
    func isDue(work: String) -> Bool { all.contains { $0.work == work && $0.due.map { $0 <= .practice } ?? false } }

    /// What is to stay ready and comes back today, the longest overdue first.
    var due: [OwnPiece] { all.filter { $0.due.map { $0 <= .practice } ?? false }.sorted { $0.due! < $1.due! } }

    // MARK: Files

    private static let heads = ["Composer", "Title", "Status", "Level", "Added", "Begun", "Learned", "Last played", "Book", "Remarks", "Number in the list"]

    func table() -> String {
        func cell(_ text: String) -> String { text.contains(where: { ",\"\n\r".contains($0) }) ? "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : text }
        func day(_ date: Date?) -> String { date?.formatted(.iso8601.year().month().day()) ?? "" }
        let rows = all.map { [$0.composer, $0.title, $0.state.rawValue, $0.level.map { String(format: "%.1f", $0) } ?? "", day($0.added), day($0.begun), day($0.learned), day($0.played.max()), $0.book, $0.note, $0.id] }
        return ([Self.heads] + rows).map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }
    func whole() throws -> Data { try JSONEncoder().encode(Saved(pieces: all, unwanted: unwanted, books: Books.shared.all, seen: seen, ratings: ratings, taste: taste)) }

    /// A line of a file that fits several pieces or none.
    struct Unclear: Identifiable {
        let line: String, state: OwnPiece.State?, found: [ListedPiece]
        let id = UUID()
    }

    /// Takes in a file: the whole one, a table, or a list with a piece on each line. What is here already stays, with what the file adds.
    /// Gives back how many came in, and the lines that need a choice.
    func take(_ data: Data) -> (count: Int, unclear: [Unclear]) {
        if let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            for piece in saved.pieces where self[piece.id] == nil { all.append(piece) }
            unwanted.formUnion(saved.unwanted)
            seen.formUnion(saved.seen ?? [])
            // The later rating of a piece counts.
            ratings.merge(saved.ratings ?? [:]) { $0.day > $1.day ? $0 : $1 }
            if let other = saved.taste, taste == Taste() { taste = other }
            Books.shared.take(saved.books ?? [])
            save()
            return (saved.pieces.count, [])
        }
        let rows = Self.rows(String(decoding: data, as: UTF8.self)).filter { $0.contains { !$0.isEmpty } }
        guard let first = rows.first else { return (0, []) }
        let names = first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }, isTable = names.contains("title")
        func at(_ row: [String], _ name: String) -> String { names.firstIndex(of: name).flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? "" }
        func day(_ text: String) -> Date? { try? Date(text, strategy: .iso8601.year().month().day()) }
        var count = 0, unclear: [Unclear] = []
        for row in isTable ? Array(rows.dropFirst()) : rows {
            let line = isTable ? "\(at(row, "composer")) \(at(row, "title"))" : row.joined(separator: " "), state = isTable ? OwnPiece.State.allCases.first { $0.rawValue.lowercased() == at(row, "status").lowercased() } : nil
            var work = isTable ? list[at(row, "number in the list")] : nil
            if work == nil {
                let found = list.search(line, most: 8).works
                guard let best = found.first, isClear(line, best, found) else { unclear.append(Unclear(line: line, state: state, found: found)); continue }
                work = best
            }
            var own = add(work!, state ?? .once)
            if isTable {
                (own.begun, own.learned) = (day(at(row, "begun")) ?? own.begun, day(at(row, "learned")) ?? own.learned)
                if let last = day(at(row, "last played")), !own.played.contains(last) { own.played.append(last) }
                if !at(row, "book").isEmpty { own.book = at(row, "book") }
                if !at(row, "remarks").isEmpty { own.note = at(row, "remarks") }
                put(own)
            }
            count += 1
        }
        return (count, unclear)
    }

    /// All words of the line stand in it, and no other piece has them all just as well.
    private func isClear(_ line: String, _ best: ListedPiece, _ found: [ListedPiece]) -> Bool {
        let asked = Set(PieceList.split(line)), text = { (work: ListedPiece) in Set(PieceList.split([self.list.composer(work), work.title, work.of ?? ""].joined(separator: " "))) }
        guard asked.isSubset(of: text(best)) else { return false }
        return found.dropFirst().allSatisfy { !asked.isSubset(of: text($0)) || $0.of == best.id || $0.of == best.t }
    }

    /// Cells between commas, semicolons or tabs, with quotation marks as other apps write them; a line without a head is one cell.
    static func rows(_ text: String) -> [[String]] {
        let first = text.prefix { !$0.isNewline }.lowercased(), isTable = first.contains("title")
        let apart: Character = [",", ";", "\t"].max { a, b in first.filter { $0 == a }.count < first.filter { $0 == b }.count }!
        var rows: [[String]] = [], row: [String] = [], cell = "", isQuoted = false, signs = text.makeIterator(), next = signs.next()
        while let sign = next {
            next = signs.next()
            if isQuoted {
                if sign == "\"" { if next == "\"" { cell.append(sign); next = signs.next() } else { isQuoted = false } } else { cell.append(sign) }
            } else if isTable, sign == "\"", cell.isEmpty { isQuoted = true } else if isTable, sign == apart { row.append(cell); cell = "" } else if sign.isNewline {
                rows.append(row + [cell]); (row, cell) = ([], "")
            } else { cell.append(sign) }
        }
        return cell.isEmpty && row.isEmpty ? rows : rows + [row + [cell]]
    }
}
