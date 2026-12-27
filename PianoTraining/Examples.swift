import Foundation

/// A passage of a real piece that Theory asks about: which key, which chord, how it ends, where it goes, which note is foreign to its chord. What
/// is right comes from experts who named the harmony of whole pieces; tools/make-theory.py holds it against the notes and makes the file.
struct Example {
    /// The extract, as it is named in the library, with its number there; in this key it is written.
    let id: String, extract: Int, key: MusicKey
    /// What is asked for, in ticks; nothing for the whole passage. `isNote`: only the highest note that begins there.
    let marked: Range<Int>?, isNote: Bool
    /// Where the music stops until the answer is there, and to where it is heard.
    var stop: Int?, end: Int?
    /// The drawing, once it is made, and its notes that are asked for.
    private(set) var piece: Piece?
    private(set) var chosen: Set<Int> = [], hidden: Set<Int> = []

    var title: String { Library.shared.title(extract) }

    /// Draws it, and gives what sounds: from what is asked for on, or all of it.
    mutating func engrave(tempo: Int) throws -> [Sheet.Sounding] {
        let piece = try Library.shared.piece(extract, in: key), all = piece.notes.indices.filter { piece.notes[$0].key > 0 }
        let own = marked.map { marked in all.filter { isNote ? piece.notes[$0].start == marked.lowerBound && piece.notes[$0].staff == 0 : piece.notes[$0].start < marked.upperBound && piece.notes[$0].end > marked.lowerBound } } ?? []
        chosen = isNote ? Set(own.max { piece.notes[$0].key < piece.notes[$1].key }.map { [$0] } ?? []) : Set(own)
        hidden = stop.map { stop in Set(all.filter { piece.notes[$0].start >= stop }) } ?? []
        self.piece = piece
        // A note is heard with the two beats around it.
        let whole = marked.map { isNote ? max(0, $0.lowerBound - 960)..<$0.upperBound + 960 : $0.lowerBound..<(end ?? $0.upperBound) } ?? 0..<piece.ticks, tick = 60 / Double(tempo) / 480
        return all.map { piece.notes[$0] }.filter { $0.start < whole.upperBound && $0.end > whole.lowerBound }.map {
            Sheet.Sounding(key: $0.key, on: Double(max($0.start, whole.lowerBound) - whole.lowerBound) * tick, off: Double(min($0.end, whole.upperBound) - whole.lowerBound) * tick)
        }
    }
}

/// The passages, by what is asked of them.
struct ExampleBook {
    struct Row { let id: String, level: Double, isMinor: Bool, from: Int, to: Int, more: [Any] }

    static let isThere = Bundle.main.urls(forResourcesWithExtension: "passages", subdirectory: nil)?.isEmpty == false
    static let shared = ExampleBook((Bundle.main.urls(forResourcesWithExtension: "passages", subdirectory: nil) ?? []))

    private var rows: [Quiz.Kind: [String: [Row]]] = [:]
    /// The number of each extract in the library.
    private var numbers: [String: Int] = [:]

    init(_ files: [URL], _ library: Library = .shared) {
        for url in files {
            guard let data = try? (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data, let all = try? JSONSerialization.jsonObject(with: data) as? [String: [[Any]]] else { log.error("passages not read: \(url.lastPathComponent, privacy: .public)"); continue }
            for (name, own) in all {
                guard let kind = ["chord": Quiz.Kind.made, "lead": .leads, "key": .home, "cadence": .ending, "note": .foreign, "move": .moved][name] else { continue }
                for row in own {
                    guard row.count > 5, let id = row[0] as? String, let level = (row[1] as? NSNumber)?.doubleValue, let isMinor = (row[2] as? NSNumber)?.boolValue, let from = row[3] as? Int, let to = row[4] as? Int else { continue }
                    let read = Row(id: id, level: level, isMinor: isMinor, from: from, to: to, more: Array(row[5...]))
                    rows[kind, default: [:]][Self.group(kind, read), default: []].append(read)
                }
            }
        }
        let wanted = Set(rows.values.flatMap { $0.values.joined().map(\.id) })
        for index in library.extracts.indices where library.extracts[index].layout == .two {
            let id = library.id(index)
            if wanted.contains(id) { numbers[id] = index }
        }
    }

    /// What the row belongs to, as it stands behind the kind in the name of an item: "major:V7", "minor:away", "half", "passing", "major:♭III".
    private static func group(_ kind: Quiz.Kind, _ row: Row) -> String {
        let more = row.more, isMinor = { (place: Int) in more[place] as? Int == 1 }
        switch kind {
        case .made: return "\(isMinor(9) ? "minor" : "major"):\(more[4])"
        case .leads:
            let own = Quiz.parts(more[3] as? String ?? "")
            return (isMinor(8) ? "minor:" : "major:") + own.chord + (own.goal.map { "/" + $0 } ?? "")
        case .home: return (isMinor(2) ? "minor" : "major") + (isMinor(3) ? ":away" : "")
        case .ending: return ["PAC": "perfect", "IAC": "imperfect", "HC": "half", "DC": "deceptive", "PC": "plagal"][more[3] as? String ?? ""] ?? ""
        case .foreign: return more[0] as? String ?? ""
        case .moved:
            let to = Self.tonic(more, 0), from = Self.tonic(more, 4), letters = (to.letter - from.letter + 7) % 7, semitones = (to.semitones - from.semitones + 12) % 12
            let off = (semitones - [0, 2, 4, 5, 7, 9, 11][letters] + 18) % 12 - 6, name = ["I", "II", "III", "IV", "V", "VI", "VII"][letters]
            return (isMinor(6) ? "minor:" : "major:") + String(repeating: off < 0 ? "♭" : "♯", count: abs(off)) + (isMinor(2) ? name.lowercased() : name)
        default: return ""
        }
    }

    /// Letters and half steps from the tonic of the major key with the signature.
    static func tonic(_ more: [Any], _ place: Int) -> (letter: Int, semitones: Int) { (more[place] as? Int ?? 0, more[place + 1] as? Int ?? 0) }

    /// One of the group, at most this hard; where there is none so easy, one of the easiest. `sharps`: the signature that it has when the question comes in its key.
    func row(_ kind: Quiz.Kind, _ group: String, most level: Double, sharps: (Row) -> Int) -> (row: Row, extract: Int, sharps: Int)? {
        let all = (rows[kind]?[group] ?? []).filter { abs(sharps($0)) <= 7 && numbers[$0.id] != nil }, easy = all.filter { $0.level <= level }
        guard let row = easy.count >= 6 ? easy.randomElement() : all.sorted(by: { $0.level < $1.level }).prefix(6).randomElement() else { return nil }
        return (row, numbers[row.id]!, sharps(row))
    }

    func count(_ item: String) -> Int { Quiz.kind(item).flatMap { rows[$0]?[Quiz.rest(item)]?.count } ?? 0 }
}

extension Question {
    /// Of the choices, the one with this number is right; it is tapped, or played on C, D, E, F or G.
    static let keys = [60, 62, 64, 65, 67]

    /// A question on a passage of a real piece; it is drawn by `engrave`.
    static func example(_ item: String, in key: MusicKey, most level: Double) -> Question? {
        guard let kind = Quiz.kind(item) else { return nil }
        var out = Question(item: item, kind: kind, key: key)
        let rest = Quiz.rest(item), parts = rest.split(separator: ":").map(String.init)
        /// The signature under which a key so far from its tonic is this one: fifths by letter and half steps.
        func signature(_ tonic: (letter: Int, semitones: Int)) -> Int {
            let fifths = (-7...7).first { (number: Int) -> Bool in
                let semitones = (number * 7 + 84) % 12, letter = (number * 4 + 28) % 7
                return semitones == tonic.semitones && letter == tonic.letter
            } ?? 99
            return key.sharps - fifths + (key.isMinor ? 3 : 0)
        }
        func sharps(_ row: ExampleBook.Row) -> Int {
            switch kind {
            case .made: signature(ExampleBook.tonic(row.more, 7))
            case .moved: signature(ExampleBook.tonic(row.more, 4))
            case .leads: signature(ExampleBook.tonic(row.more, 6))
            case .foreign: row.isMinor == key.isMinor ? key.sharps : 99
            default: signature(ExampleBook.tonic(row.more, 0))
            }
        }
        guard let (row, extract, signs) = ExampleBook.shared.row(kind, rest, most: level, sharps: sharps) else { return nil }
        let isWhole = kind == .home || kind == .moved
        out.example = Example(id: row.id, extract: extract, key: MusicKey(rawValue: signs + (row.isMinor ? 22 : 7)), marked: isWhole ? nil : row.from..<row.to, isNote: kind == .foreign)
        /// A chord by its root, from the tonic of the major key with this signature.
        func chord(_ letter: Int, _ semitones: Int, _ type: ChordType) -> [Written] {
            let root = Numeral(letter: letter, semitones: semitones, type: type).root(in: MusicKey(rawValue: signs + 7))
            var low = Written(step: root.letter, alter: root.alter)
            while low.key < 52 { low.step += 7 }
            return type.intervals.map { above(low, $0.letters, $0.semitones) }
        }
        /// The kinds of answers, and the one that is right.
        func choose(_ all: [(id: String, name: String)], _ says: String) {
            let right = all.firstIndex { $0.id == rest } ?? 0
            (out.choices, out.answer, out.says) = (all.map(\.name), [[Written(key: keys[right])]], says)
        }
        switch kind {
        case .made:
            guard let letter = row.more[0] as? Int, let semitones = row.more[1] as? Int, let type = (row.more[2] as? String).flatMap(ChordType.init), let turn = row.more[3] as? Int, turn < type.intervals.count else { return nil }
            var own = Numeral(letter: letter, semitones: semitones, type: type)
            let major = MusicKey(rawValue: signs + 7), all = chord(letter, semitones, type)
            out.answer = [all[turn...] + all[..<turn].map { Written(step: $0.step + 7, alter: $0.alter) }]
            // A chord with a seventh is often without its fifth in the music, too.
            if type.intervals.count == 4, turn != 2, type.intervals[2].semitones == 7 { out.lacks = [[all[2].key % 12]] }
            if turn > 0 { own.bass = type.intervals[turn].letters + 1 }
            (out.turned, out.asks) = (true, "Which chord do the coloured notes make?")
            out.says = "\(parts.last!) in \(key.full): \(own.symbol(in: major))"
        case .leads:
            guard let letter = row.more[0] as? Int, let semitones = row.more[1] as? Int, let type = (row.more[2] as? String).flatMap(ChordType.init), let end = row.more[5] as? Int else { return nil }
            (out.example!.stop, out.example!.end) = (row.to, end)
            let goal = chord(letter, semitones, type)
            // With its seventh, too. And V may go to the sixth degree instead of the first.
            (out.answer, out.may) = ([goal], [type == .minor ? [(goal[0].key + 10) % 12] : [(goal[0].key + 10) % 12, (goal[0].key + 11) % 12]])
            if parts[1] == "V" || parts[1] == "V7" { out.others = [0: [key.isMinor ? chord((letter + 5) % 7, (semitones + 8) % 12, .major) : chord((letter + 5) % 7, (semitones + 9) % 12, .minor)]] }
            out.asks = "Which chord comes next?"
            out.says = "\(parts[1]) leads to \(Quiz.parts(parts[1]).goal ?? (key.isMinor ? "i" : "I")) in \(key.full): \(Numeral(letter: letter, semitones: semitones, type: type).symbol(in: MusicKey(rawValue: signs + 7)))"
        case .home:
            (out.answer, out.asks, out.says) = ([[tonic(key, from: 57)]], "Which key is this in? Play its tonic", key.full)
        case .moved:
            let goal = ExampleBook.tonic(row.more, 0), isMinor = row.more[2] as? Int == 1, major = MusicKey(rawValue: signs + 7), root = Numeral(letter: goal.letter, semitones: goal.semitones, type: .major).root(in: major)
            var note = Written(step: root.letter, alter: root.alter)
            while note.key < 57 { note.step += 7 }
            (out.answer, out.asks) = ([[note]], "It begins in \(key.full). In which key does it end? Play the tonic")
            out.says = "\(Chord.name(note)) \(isMinor ? "minor" : "major"), the key of \(parts.last!)"
        case .ending:
            out.asks = "How does it end where the notes are coloured?"
            choose([("perfect", "V–I, tonic on top"), ("imperfect", "V–I, another note on top"), ("half", "It stops on V"), ("deceptive", "V, then not I"), ("plagal", "IV–I")],
                   ["perfect": "Perfect cadence", "imperfect": "V–I, but the tune is not on the tonic: a weaker ending", "half": "Half cadence", "deceptive": "Deceptive cadence", "plagal": "Plagal cadence"][rest]! + " in \(key.full)")
        case .foreign:
            out.asks = "The coloured note is not in its chord. What does it do?"
            choose([("passing", "It passes by step"), ("neighbour", "It steps away and back"), ("suspension", "It is held over, then falls"), ("appoggiatura", "It leaps in and leans"), ("anticipation", "It comes too early")],
                   ["passing": "Passing note", "neighbour": "Neighbour note", "suspension": "Suspension", "appoggiatura": "Appoggiatura", "anticipation": "Anticipation"][rest]!)
        default: return nil
        }
        return out
    }

    /// Draws its passage and takes from it what sounds.
    mutating func engrave(tempo: Int) -> Bool {
        guard example != nil else { return true }
        do { sounds = try example!.engrave(tempo: tempo) } catch {
            let id = example!.id
            log.error("passage \(id, privacy: .public) not drawn: \(error, privacy: .public)")
            return false
        }
        return isAsked
    }

    /// What is asked for is there: the note, or a chord with all its notes and the right one at the bottom.
    private var isAsked: Bool {
        guard let example, let piece = example.piece, example.marked != nil else { return example != nil }
        let keys = example.chosen.map { piece.notes[$0].key }
        guard let low = keys.min() else { return false }
        return kind != .made || low % 12 == answer[0][0].key % 12 && Set(answer[0].map { $0.key % 12 }).subtracting(lacks.first ?? []).isSubset(of: Set(keys.map { $0 % 12 }))
    }
}
