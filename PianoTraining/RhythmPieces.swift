import Foundation

/// Extracts of real pieces with a rhythm in it, or with one number of notes against another: tools/make-rhythm.py finds them.
struct RhythmBook {
    /// `isPlain`: nothing stands beside it that music has less often.
    /// `hands`: which have it, 1 the right one, 2 the left one, 3 both.
    /// `density`: how many notes one hand has in a beat at most. `isUneven`: 9/8 with beats of two and of three eighths; `changes`: where the tempo changes, "rit.", "accel."
    /// or "a tempo", and at last the end of the extract.
    /// Of Fingering `hands` are those that play; besides the bars of the extract that come, and the fingers printed there (`Fingering.numbers`).
    struct Row {
        let id: String, extract: Int, level: Double, hands: Int, isPlain: Bool, key: MusicKey, metre: String, reach: Int, density: Int
        var isUneven = false, changes: [(tick: Int, name: String)] = [], from = 0, bars = 0, printed = ""
    }

    private static let files = Bundle.main.urls(forResourcesWithExtension: "rhythms", subdirectory: nil) ?? []
    /// What there are extracts for, by the name of the rhythm or of the ratio.
    static let things = files.isEmpty ? [] : rhythmsInPieces
    static let shared = RhythmBook(files)

    private var rows: [String: [Row]] = [:]

    init(_ files: [URL], _ library: Library = .shared) {
        var read: [String: [[Any]]] = [:]
        for url in files {
            guard let data = try? (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data, let all = try? JSONSerialization.jsonObject(with: data) as? [String: [[Any]]] else { log.error("rhythms not read: \(url.lastPathComponent, privacy: .public)"); continue }
            read.merge(all) { $0 + $1 }
        }
        let wanted = Set(read.values.joined().compactMap { $0.first as? String })
        var numbers: [String: Int] = [:]
        for index in library.extracts.indices where library.extracts[index].layout == .two {
            let id = library.id(index)
            if wanted.contains(id) { numbers[id] = index }
        }
        for (thing, all) in read {
            rows[thing] = all.compactMap { row in
                guard row.count > 5, let id = row[0] as? String, let number = numbers[id], let level = (row[1] as? NSNumber)?.doubleValue, let hands = row[2] as? Int, let sharps = row[4] as? Int, let density = row[5] as? Int else { return nil }
                var out = Row(id: id, extract: number, level: level, hands: hands, isPlain: row[3] as? Int == 1, key: MusicKey(rawValue: sharps + (library.extracts[number].isMinor ? 22 : 7)), metre: library.extracts[number].metre, reach: library.extracts[number].reach, density: density)
                if row.count > 8, let from = row[6] as? Int, let bars = row[7] as? Int, let printed = row[8] as? String { (out.from, out.bars, out.printed) = (from, bars, printed) } else {
                    out.isUneven = row.count > 6 && row[6] as? Int == 240
                    out.changes = (row.count > 7 ? row[7] as? [[Any]] : nil)?.compactMap { own in (own.first as? Int).map { (tick: $0, name: own.count > 1 ? own[1] as? String ?? "" : "") } } ?? []
                }
                return out
            }.sorted { $0.level < $1.level }
        }
    }

    func all(_ thing: String) -> [Row] { rows[thing]?.filter { $0.reach <= Library.shared.reach } ?? [] }

    /// One about as hard as `level`, with little beside the rhythm as long as there are such; where all are harder, one of the easiest. In one of the metres and one of
    /// the keys, if there is any. `hand`: with the rhythm in this hand.
    func row(_ thing: String, _ level: Double, in keys: Set<MusicKey> = [], hand: Int? = nil, metres: Set<Metre> = [], not last: String? = nil, fits: ((Row) -> Bool)? = nil) -> Row? {
        func some(_ rows: [Row], _ fits: (Row) -> Bool) -> [Row] { let own = rows.filter(fits); return own.isEmpty ? rows : own }
        let names = Set(metres.map { "\($0.beats)/\($0.unit)" }), every = some(all(thing).filter { row in (hand.map { row.hands & 1 << $0 != 0 } ?? true) && fits?(row) != false }) { $0.id != last }
        let all = some(some(every) { names.contains($0.metre) }) { keys.contains($0.key) }, near = all.filter { $0.level <= level && $0.level > level - 2 }, plain = near.filter(\.isPlain)
        return (plain.count >= 6 ? plain : near.count >= 6 ? near : Array((all.filter { $0.level <= level }.suffix(6) + all.prefix(6)).prefix(6))).randomElement()
    }
}

extension Rhythm {
    /// Ways to play a rhythm: one hand, the beat in the other hand, both hands with rhythms of their own, in real pieces, and as the second one on simple notes; a ratio on any key, on simple
    /// notes, and in real pieces.
    static let piece = 4, notes = 5
    /// The kinds of simple notes, in the order in which they come: two hands against each other begin on broken chords, C E G C E G against C E C E.
    static func simple(_ isRatio: Bool) -> [On] { isRatio ? [.broken, .one, .five, .scale] : [.one, .five, .broken, .scale] }

    /// How many of 1,000 pieces have it.
    static let uses: [String: Double] = Dictionary(rhythmUses.split(separator: ";").compactMap { row in
        let words = row.split(whereSeparator: \.isWhitespace)
        return words.count == 2 ? Double(words[1]).map { (String(words[0]), $0) } : nil
    }) { first, _ in first }

    /// An extract with it, in the key in which it was written, about as hard as `level`. `tempo`: beats a minute where a beat has three notes at most; slower where it has more, down to half,
    /// but for `isExact`. `hand`: this hand has the rhythm and plays alone, the app plays the other one.
    static func exercise(_ item: String, level: Double, in keys: Set<MusicKey> = [], hand: Int? = nil, metres: Set<Metre> = [], not last: String? = nil, tempo: Double, isExact: Bool = false, bending: Bending = Bending(), on room: Room = .whole, _ library: Library = .shared, _ book: RhythmBook = .shared) -> RhythmExercise? {
        // Until all extracts are measured, once for each edition of the music, each one is unpacked to be measured: some of them are enough.
        var open = 40
        func fits(_ row: RhythmBook.Row) -> Bool {
            if !library.knows(row.extract) {
                guard open > 0 else { return false }
                open -= 1
            }
            return library.reach(row.extract).fits(room, sharps: row.key.sharps, hand: hand)
        }
        guard let (skill, ratio, _) = split(item), let row = book.row(skill?.id ?? ratio!.id, level, in: keys, hand: hand, metres: metres, not: last,
                                                                              fits: room.isWhole ? nil : fits) else { return nil }
        let extract = library.extracts[row.extract], metre = extract.metre.split(separator: "/").compactMap { Int($0) }
        guard metre.count == 2 else { return nil }
        // As on simple notes: quarters, but dotted ones in 6/8, also where a page is counted in halves; quarters where beats of two and of three eighths follow each other.
        let share = row.isUneven ? 1 : Piece.quarters(metre[0], metre[1]), tempo = isExact ? tempo : tempo * min(1, max(0.5, 3.2 / Double(row.density)))
        var sheet = Sheet()
        sheet.tempo = max(10, Int((share * tempo).rounded()))
        var next = RhythmExercise(item: item, title: name(item)!, details: [library.title(row.extract)], sheet: sheet, hand: hand, isAccompanied: hand != nil, on: .pieces, level: row.level, metre: Metre(metre[0], metre[1]), share: share)
        next.piece = .init(extract: row.extract, id: row.id, key: row.key)
        next.single = [1: 0, 2: 1][row.hands]
        (next.bends, next.words) = bends(row.changes, bending)
        return next
    }

    /// Of what is chosen by hand, what stands in real pieces, in the hand that plays, and what does not.
    var inPieces: (there: [String], lacking: [String]) {
        let all = kind == .against ? [ratio.id] : Skill.all.map(\.id).filter(skills.contains), hand = chosenHands.alone
        let there = all.filter { id in RhythmBook.things.contains(id) && (hand == nil || rhythmsOfOneHand[id].map { $0 == hand } ?? true) }
        return (there, all.filter { !there.contains($0) })
    }

    /// How the tempo changes at such words: evenly up to the next one or the end, over two bars and more a little further. After an accelerando a ritardando leads back.
    static func bends(_ changes: [(tick: Int, name: String)], _ bending: Bending = Bending()) -> (bends: [Bend], words: [RhythmExercise.Word]) {
        var bends: [Bend] = [], words: [RhythmExercise.Word] = [], now = 1.0
        for (own, next) in zip(changes, changes.dropFirst()) {
            let isLong = next.tick - own.tick >= 3840, isFaster = own.name == "accel.", to = own.name == "a tempo" || !isFaster && now > 1 ? 1 : bending.end(isFaster: isFaster, isLong: isLong)
            if own.name != "a tempo" { bends.append(Bend(start: own.tick, end: next.tick, from: now, to: to)) }
            words.append(.init(tick: own.tick, name: own.name, part: own.name == "a tempo" ? nil : to))
            now = to
        }
        return (bends, words)
    }
}

extension RhythmExercise {
    /// With its page. How a real piece is counted its notes tell; that and the tempo it gets here.
    func engraved(_ engraver: Engraver, _ library: Library = .shared) throws -> (exercise: RhythmExercise, piece: Piece) {
        guard let own = piece else { return (self, try sheet.engraved(engraver, flows: true).piece) }
        let page = try library.piece(own.extract, in: own.key)
        var next = self
        next.metre = page.countedAs
        next.details.append(next.metre.tempo(sheet.tempo))
        return (next, page)
    }
}
