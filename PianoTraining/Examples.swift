import Foundation

/// A passage of a real piece that Theory asks about: which key, which chord, how it ends, where it goes, which note is foreign to its chord. What
/// is right comes from experts who named the harmony of whole pieces; tools/make-theory.py holds it against the notes and makes the file.
struct Example {
    /// The extract, as it is named in the library, with its number there; nothing for a passage of a tune. In this key it is written.
    let id: String, extract: Int?, key: MusicKey
    /// What is asked for, in ticks; nothing for the whole passage. `isNote`: only the highest note that begins there.
    let marked: Range<Int>?, isNote: Bool
    /// Where the music stops until the answer is there, and to where it is heard.
    var stop: Int?, end: Int?
    /// The drawing, once it is made, and its notes that are asked for.
    private(set) var piece: Piece?
    private(set) var chosen: Set<Int> = [], hidden: Set<Int> = []
    /// What is asked for has to be found: it gets its colour with the answer.
    var isSecret = false
    /// The notes of the chord that is marked, from the lowest one up, and those that may be missing.
    var tones: [Int] = [], free: Set<Int> = []
    /// Bars of a tune with its chord symbols (SongExamples.swift); and the drawing with those that wait for the answer.
    var song: SongPassage?
    private(set) var open: Piece?
    /// What sounds, one part after the other, where it is not what is asked for.
    var heard: [Range<Int>] = []
    /// An extract with its signs, which sound, too; and the notes that get the colour, those of one hand with these keys that begin where the marked part does.
    var sheet: Sheet?, only: (staff: Int, keys: Set<Int>)?
    /// Chords that sound in place of the left hand, from where the marked part begins.
    var under: [(ticks: Range<Int>, keys: [Int])] = []
    /// No chord is looked for in the coloured notes.
    var isFree = false
    /// Its title, where it is a passage of a whole piece, and the bars that begin a line in any case.
    var named: String?, stops: Set<Int> = []

    var title: String { extract.map { Library.shared.title($0) } ?? song.map { "“\($0.tune.title)”\($0.tune.by.isEmpty ? "" : ", " + $0.tune.by)" } ?? named ?? "" }

    /// With another part of it marked.
    func moved(to part: Range<Int>) -> Example {
        var out = Example(id: id, extract: extract, key: key, marked: part, isNote: isNote)
        (out.song, out.sheet, out.named, out.stops) = (song, sheet, named, stops)
        return out
    }

    /// Draws it, and gives what sounds: from what is asked for on, or all of it.
    mutating func engrave(tempo: Int) throws -> [Sheet.Sounding] {
        guard let piece = try sheet.flatMap({ sheet in try Library.shared.engraver.map { try sheet.engraved($0, flows: true, stops: stops).piece } }) ?? extract.map({ try Library.shared.piece($0, in: key) }) ?? song?.piece(in: key, until: stop) else { throw Music.Unfit("no passage") }
        open = stop == nil ? nil : try song?.piece(in: key)
        let notes = piece.notes
        let all = notes.indices.filter { notes[$0].key > 0 }
        // A note is heard with the two beats around it.
        var from = 0, to = piece.ticks
        chosen = []
        if let marked, let only {
            chosen = Set(all.filter { notes[$0].start == marked.lowerBound && notes[$0].staff == only.staff && only.keys.contains(notes[$0].key) })
            (from, to) = (max(0, marked.lowerBound - 960), end ?? marked.upperBound + 960)
        } else if let marked, isNote {
            let own = all.filter { notes[$0].start == marked.lowerBound && notes[$0].staff == 0 }
            if let top = own.max(by: { notes[$0].key < notes[$1].key }) { chosen = [top] }
            (from, to) = (max(0, marked.lowerBound - 960), marked.upperBound + 960)
        } else if let marked {
            chosen = Set(all.filter { notes[$0].start < marked.upperBound && notes[$0].end > marked.lowerBound })
            if !isSecret { (from, to) = (marked.lowerBound, end ?? marked.upperBound) }
        }
        hidden = []
        // With the rests: they would stand alone.
        if let stop { hidden = Set(notes.indices.filter { notes[$0].start >= stop }) }
        self.piece = piece
        if let sheet { return sheet.sounding(tempo: tempo) }
        let tick = 60 / Double(tempo) / 480
        var sounds: [Sheet.Sounding] = [], begun = 0.0
        for part in heard.isEmpty ? [from..<to] : heard {
            for (ticks, keys) in under { sounds += keys.map { Sheet.Sounding(key: $0, on: begun + Double(ticks.lowerBound - part.lowerBound) * tick, off: begun + Double(ticks.upperBound - part.lowerBound) * tick) } }
            for note in all.map({ notes[$0] }) where (under.isEmpty || note.staff == 0) && note.start < part.upperBound && note.end > part.lowerBound {
                let on = Double(max(note.start, part.lowerBound) - part.lowerBound) * tick, off = Double(min(note.end, part.upperBound) - part.lowerBound) * tick
                sounds.append(Sheet.Sounding(key: note.key, on: begun + on, off: begun + off))
            }
            begun += Double(part.count) * tick + 0.8
        }
        return sounds
    }
}

/// The passages, by what is asked of them.
struct ExampleBook {
    struct Row { let id: String, level: Double, isMinor: Bool, from: Int, to: Int, more: [Any] }

    static let isThere = Bundle.main.urls(forResourcesWithExtension: "passages", subdirectory: nil)?.isEmpty == false
    /// Passages of tunes, and the tunes.
    static let hasSongs = LeadBook.isThere && Bundle.main.url(forResource: "Songs", withExtension: "passages") != nil
    static let shared = ExampleBook((Bundle.main.urls(forResourcesWithExtension: "passages", subdirectory: nil) ?? []))

    private var rows: [Quiz.Kind: [String: [Row]]] = [:]
    /// The number of each extract in the library.
    private var numbers: [String: Int] = [:]

    init(_ files: [URL], _ library: Library = .shared) {
        for url in files {
            guard let data = try? (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data, let all = try? JSONSerialization.jsonObject(with: data) as? [String: [[Any]]] else { log.error("passages not read: \(url.lastPathComponent, privacy: .public)"); continue }
            for (name, own) in all {
                guard let kind = ["chord": Quiz.Kind.made, "lead": .leads, "key": .home, "cadence": .ending, "note": .foreign, "move": .moved, "chart": .chart, "aims": .aims, "suits": .suits, "returns": .returns, "built": .built, "part": .section, "repeats": .repeats, "onward": .onward, "between": .between, "goes": .goes, "ornament": .ornament, "sign": .sign, "word": .word, "chain": .chain, "pattern": .pattern, "swap": .swap, "modal": .modal, "modern": .modern, "subject": .subject, "long": .long][name] else { continue }
                for row in own {
                    guard row.count > 5, let id = row[0] as? String, let level = (row[1] as? NSNumber)?.doubleValue, let isMinor = (row[2] as? NSNumber)?.boolValue, let from = row[3] as? Int, let to = row[4] as? Int else { continue }
                    let read = Row(id: id, level: level, isMinor: isMinor, from: from, to: to, more: Array(row[5...]))
                    rows[kind, default: [:]][Self.group(kind, read), default: []].append(read)
                    // Two chords in turns need no question how they go on.
                    if kind == .pattern || kind == .chain, Self.group(kind, read) != "between" { rows[.carry, default: [:]][Self.group(kind, read), default: []].append(read) }
                }
            }
        }
        numbers = library.named(Set(rows.values.flatMap { $0.values.joined().map(\.id) }))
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
        case .foreign, .returns, .built, .section, .repeats, .goes, .ornament, .sign, .word, .chain, .carry, .pattern, .swap, .modal, .modern, .subject, .long: return more[0] as? String ?? ""
        case .chart, .aims, .suits, .onward, .between: return (row.isMinor ? "minor:" : "major:") + (more[[.onward, .between].contains(kind) ? 0 : 3] as? String ?? "")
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
    func row(_ kind: Quiz.Kind, _ group: String, most level: Double, sharps: (Row) -> Int, where fits: (Row) -> Bool = { _ in true }) -> (row: Row, extract: Int?, sharps: Int)? {
        let all = (rows[kind]?[group] ?? []).filter { abs(sharps($0)) <= 7 && (numbers[$0.id] != nil || SongPassage.isTune($0.id) && LeadBook.isThere || ReadyScores.isThere($0.id)) && fits($0) }, easy = all.filter { $0.level <= level }
        guard let row = easy.count >= 6 ? easy.randomElement() : all.sorted(by: { $0.level < $1.level }).prefix(6).randomElement() else { return nil }
        return (row, numbers[row.id], sharps(row))
    }

    /// Whether the chord that comes is the one that is named: ii in C major is D minor, not D.
    static func reaches(_ row: Row, _ name: String) -> Bool {
        guard row.more.count > 2, let type = (row.more[2] as? String ?? (row.more[2] as? [[Any]])?.last?[2] as? String).flatMap(ChordType.init) else { return false }
        return (type.intervals[1].semitones == 3) == name.first { !"♭♯".contains($0) }?.isLowercase
    }

    /// The chords that the experts name before the end and at it bear out the words of the answer: V, then I on its root, in the key that is named. A chord of another
    /// key, "V7/IV", ends in that one; vii° before I is no V.
    static func bearsOut(_ ending: String, _ before: String, _ last: String) -> Bool {
        func degree(_ name: String) -> String { String(name.drop { "♭♯".contains($0) }.prefix { "ivIV".contains($0) }) }
        // What comes before a V on which the music stops may be its own dominant.
        guard Quiz.parts(last).goal == nil, ending == "half" || Quiz.parts(before).goal == nil else { return false }
        let isHome = last == "I" || last == "i"
        return switch ending {
        // The strongest ending has both chords on their roots.
        case "perfect": degree(before) == "V" && isHome && Quiz.parts(before).figure.isEmpty
        case "imperfect": degree(before) == "V" && isHome
        case "plagal": degree(before).uppercased() == "IV" && isHome
        case "deceptive": degree(before) == "V" && !["", "I"].contains(degree(last).uppercased())
        case "half": degree(last) == "V"
        default: true
        }
    }

    /// The chord that comes is the one that the numeral leads to, major or minor: V7 in A♭ major may be followed by A♭m, and the page would name I. `item`: "major:V7/ii".
    static func isGoal(_ type: ChordType, of item: String) -> Bool {
        let goal = item.split(separator: ":").last.flatMap { Quiz.parts(String($0)).goal } ?? (item.hasPrefix("minor") ? "i" : "I")
        return type.intervals.contains { $0.letters == 2 && $0.semitones == 3 } == (goal.first { "iIvV".contains($0) }?.isLowercase == true)
    }

    /// What the page shows bears out which note is on top: the highest one that sounds when the tonic comes in the bass, after the chord before, which begins at `from`.
    /// `tonic`: 0 to 11.
    static func shows(_ ending: String, tonic: Int, from: Int, _ notes: [(key: Int, start: Int, end: Int)]) -> Bool {
        guard ending == "perfect" || ending == "imperfect" else { return true }
        let last = Set(notes.map(\.start)).filter { $0 > from }.sorted().lazy.map { at in notes.filter { $0.start <= at && at < $0.end }.map(\.key) }.first { $0.min()! % 12 == tonic }
        return last.map { ($0.max()! % 12 == tonic) == (ending == "perfect") } ?? false
    }

    func count(_ item: String) -> Int { Quiz.kind(item).flatMap { rows[$0]?[Quiz.rest(item)]?.count } ?? 0 }
}

extension Quiz {
    /// Four other chords of the key to choose from: two that are much like this one, by their notes, their root or their lowest note, and two that are not; of those that occur most.
    /// `isExact`: every marked note belongs to the chord; else none comes that has the same notes and more, or fewer.
    static func lookalikes(_ name: String, isMinor: Bool, isExact: Bool) -> [String] {
        func notes(_ text: String) -> (root: Int, low: Int, all: Set<Int>) {
            let own = chord(text), all = own.type.intervals.map { (own.semitones + $0.semitones) % 12 }
            let low = own.bass.flatMap { bass in own.type.intervals.first { $0.letters == bass - 1 } }.map { (own.semitones + $0.semitones) % 12 } ?? all[0]
            return (all[0], low, Set(all))
        }
        let own = notes(name), start = "numeral:\(isMinor ? "minor" : "major"):", names = theory.filter { $0.hasPrefix(start) && !$0.contains("+") }.map { String($0.dropFirst(start.count)) }
        let place = names.firstIndex(of: name) ?? 0
        var others: [(name: String, likeness: Int)] = []
        for other in names.prefix(max(16, place + 6)) where other != name {
            let next = notes(other)
            // The same chord over another note is told by its lowest one; one that has all of these notes is never wrong.
            if next.all == own.all ? next.low == own.low : next.all.isSuperset(of: own.all) || !isExact && next.all.isSubset(of: own.all) { continue }
            others.append((other, 2 * next.all.intersection(own.all).count + (next.root == own.root ? 2 : 0) + (next.low == own.low ? 1 : 0)))
        }
        let near = others.sorted { $0.likeness > $1.likeness }.prefix(6).shuffled().prefix(2).map(\.name)
        return near + others.map(\.name).filter { !near.contains($0) }.shuffled().prefix(2)
    }
}

extension Question {
    /// Of the choices, the one with this number is right; it is tapped, or played on C, D, E, F or G.
    static let keys = [60, 62, 64, 65, 67]

    /// A question on a passage of a real piece; it is drawn by `engrave`. `met`: something new, whose coloured notes are played before it is asked for.
    static func example(_ item: String, in key: MusicKey, met: Bool = false, most level: Double) -> Question? {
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
            case .goes: (row.more[7] as? Int == 1) == key.isMinor ? signature(ExampleBook.tonic(row.more, 5)) : 99
            case .foreign, .chart, .aims, .suits, .onward, .between, .ornament, .sign, .word: row.isMinor == key.isMinor ? key.sharps : 99
            // A tune in minor stands in the key with the same signs.
            case .returns, .built, .section, .repeats, .chain, .carry, .pattern, .swap, .modal, .modern, .subject, .long: key.sharps
            default: signature(ExampleBook.tonic(row.more, 0))
            }
        }
        // The help goes step by step: its notes are gathered, then it is named, then it is to be found in a passage without any mark.
        func bar(_ row: ExampleBook.Row) -> Int { row.more.count > 11 ? row.more[11] as? Int ?? 0 : 0 }
        let sought = kind == .made && level >= 7 ? ExampleBook.shared.row(kind, rest, most: level, sharps: sharps) { bar($0) > 0 } : nil
        func fits(_ row: ExampleBook.Row) -> Bool {
            switch kind {
            case .ending: row.more.count > 6 && ExampleBook.bearsOut(rest, row.more[5] as? String ?? "", row.more[6] as? String ?? "")
            case .leads: (row.more[2] as? String).flatMap(ChordType.init).map { ExampleBook.isGoal($0, of: rest) } ?? false
            case .suits: SongPassage(row.id).map { suits(row, $0, in: key) } ?? false
            case .aims, .between: ExampleBook.reaches(row, parts.last ?? "")
            // Over a chord on the leading note it is the fifth.
            case .goes: !rest.hasSuffix("seventh") || (row.more.last as? String)?.hasPrefix("V") == true
            case .carry: row.goesOnInKey
            default: true
            }
        }
        guard let (row, extract, signs) = sought ?? ExampleBook.shared.row(kind, rest, most: level, sharps: sharps, where: fits) else { return nil }
        let isWhole = kind == .home || kind == .moved || kind == .modal
        out.example = Example(id: row.id, extract: extract, key: MusicKey(rawValue: signs + (row.isMinor ? 22 : 7)), marked: isWhole ? nil : row.from..<row.to, isNote: kind == .foreign)
        let isOfKind = [.chain, .carry, .pattern, .swap, .modal, .modern, .subject, .long].contains(kind)
        if ReadyScores.isThere(row.id) {
            guard let passage = PiecePassage(row.id), var sheet = try? passage.sheet.transposed(to: signs) else { return nil }
            sheet.isMinor = row.isMinor
            (out.example!.sheet, out.example!.stops, out.example!.named) = (sheet, passage.stops, passage.title)
            if isOfKind { return out.ask(row) ? out : nil }
        } else if extract == nil {
            guard var song = SongPassage(row.id) else { return nil }
            if kind == .repeats { song.page = SongPassage.Page(row.more) }
            if [.returns, .built, .section, .repeats].contains(kind) {
                song.first = kind == .repeats ? 0 : row.more[1] as? Int
                out.example = Example(id: row.id, extract: nil, key: out.example!.key, marked: row.from - song.silent..<row.to - song.silent, isNote: false)
            }
            out.example!.song = song
            if isOfKind { return out.ask(row) ? out : nil }
            if kind != .leads { return out.ask(row, song) ? out : nil }
        }
        if let extract, [.goes, .ornament, .sign, .word].contains(kind) { return out.ask(row, extract) ? out : nil }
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
            let major = MusicKey(rawValue: signs + 7), all = chord(letter, semitones, type), name = parts.last!
            out.answer = [all[turn...] + all[..<turn].map { Written(step: $0.step + 7, alter: $0.alter) }]
            // A chord with a seventh is often without its fifth in the music, too.
            if type.intervals.count == 4, turn != 2, type.intervals[2].semitones == 7 { out.lacks = [[all[2].key % 12]] }
            if turn > 0 { own.bass = type.intervals[turn].letters + 1 }
            (out.example!.tones, out.example!.free) = (out.answer[0].map { $0.key % 12 }, out.lacks.first ?? [])
            (out.turned, out.asks) = (true, "Play the coloured notes as one chord")
            out.says = "\(name) in \(key.full): \(own.symbol(in: major))"
            if met { break }
            // From here on nothing of the answer is seen.
            (out.turned, out.lacks) = (false, [])
            if sought != nil {
                (out.choices, out.answer) = (["First bar", "Second bar", "Third bar", "Fourth bar", "Fifth bar"], [[Written(key: keys[bar(row) - 1])]])
                (out.asks, out.example!.isSecret) = ("In which bar is \(name)? The key is \(key.full)", true)
            } else {
                let all = (Quiz.lookalikes(name, isMinor: parts[0] == "minor", isExact: row.more[6] as? Int == 0) + [name]).shuffled()
                (out.choices, out.answer, out.asks) = (all, [[Written(key: keys[all.firstIndex(of: name)!])]], "Which chord is coloured? The key is \(key.full)")
            }
        case .leads:
            guard let letter = row.more[0] as? Int, let semitones = row.more[1] as? Int, let type = (row.more[2] as? String).flatMap(ChordType.init), let end = row.more[5] as? Int else { return nil }
            let goal = chord(letter, semitones, type)
            (out.example!.stop, out.example!.end, out.example!.tones) = (row.to, end, goal.map { $0.key % 12 })
            // With its seventh, too. And V may go to the sixth degree instead of the first.
            out.lead(to: goal)
            func symbol(_ numeral: Numeral) -> String { numeral.symbol(in: MusicKey(rawValue: signs + 7)) }
            out.asks = "Which chord comes next?"
            out.says = "\(parts[1]) leads to \(Quiz.parts(parts[1]).goal ?? (key.isMinor ? "i" : "I")) in \(key.full): \(symbol(Numeral(letter: letter, semitones: semitones, type: type)))"
            if parts[1] == "V" || parts[1] == "V7" {
                let sixth = Numeral(letter: (letter + 5) % 7, semitones: (semitones + (key.isMinor ? 8 : 9)) % 12, type: key.isMinor ? .major : .minor)
                out.others = [0: [Question.Other(notes: chord(sixth.letter, sixth.semitones, sixth.type), lacks: [], name: key.isMinor ? "♭VI" : "vi", says: "After \(parts[1]) \(key.isMinor ? "♭VI" : "vi") is right, too: \(symbol(sixth)). Here \(out.says)")] + (out.others[0] ?? [])]
            }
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
        guard let example, let piece = example.piece, let marked = example.marked else { return example != nil }
        // The lines are counted.
        if let song = example.song, song.first != nil { return piece.lines.count == song.lines }
        let keys = example.chosen.map { piece.notes[$0].key }
        guard let low = keys.min() else { return false }
        if kind == .ending { return ExampleBook.shows(Quiz.rest(item), tonic: Question.tonic(self.key, from: 60).key % 12, from: marked.lowerBound, example.chosen.map { (piece.notes[$0].key, piece.notes[$0].start, piece.notes[$0].end) }) }
        // And what follows a dominant begins with a note of its goal.
        if let stop = example.stop { return piece.notes.contains { $0.start == stop && $0.key > 0 && example.tones.contains($0.key % 12) } }
        return kind != .made || low % 12 == example.tones[0] && Set(example.tones).subtracting(example.free).isSubset(of: Set(keys.map { $0 % 12 }))
    }
}
