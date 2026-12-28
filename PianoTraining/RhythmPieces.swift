import Foundation

/// Extracts of real pieces with a rhythm in it, or with one number of notes against another: tools/make-rhythm.py finds them.
struct RhythmBook {
    /// `isPlain`: nothing stands beside it that music has less often.
    /// `density`: how many notes one hand has in a beat at most.
    /// Of Fingering: the hands that play, 1 the right, 2 the left, 3 both; the bars of the extract that come, and the fingers printed there (`Fingering.numbers`).
    struct Row { let id: String, extract: Int, level: Double, isPlain: Bool, key: MusicKey, density: Int; var hands = 3, from = 0, bars = 0, printed = "" }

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
                guard row.count > 5, let id = row[0] as? String, let number = numbers[id], let level = (row[1] as? NSNumber)?.doubleValue, let sharps = row[4] as? Int, let density = row[5] as? Int else { return nil }
                var out = Row(id: id, extract: number, level: level, isPlain: row[3] as? Int == 1, key: MusicKey(rawValue: sharps + (library.extracts[number].isMinor ? 22 : 7)), density: density)
                if row.count > 8, let hands = row[2] as? Int, let from = row[6] as? Int, let bars = row[7] as? Int, let printed = row[8] as? String { (out.hands, out.from, out.bars, out.printed) = (hands, from, bars, printed) }
                return out
            }.sorted { $0.level < $1.level }
        }
    }

    func all(_ thing: String) -> [Row] { rows[thing] ?? [] }

    /// One about as hard as `level`, with little beside the rhythm as long as there are such; where all are harder, one of the easiest. In one of the keys, if there is any.
    func row(_ thing: String, _ level: Double, in keys: Set<MusicKey> = [], not last: String? = nil) -> Row? {
        let every = all(thing).filter { $0.id != last }, own = every.filter { keys.contains($0.key) }, all = own.isEmpty ? every : own, near = all.filter { $0.level <= level && $0.level > level - 2 }, plain = near.filter(\.isPlain)
        return (plain.count >= 6 ? plain : near.count >= 6 ? near : Array((all.filter { $0.level <= level }.suffix(6) + all.prefix(6)).prefix(6))).randomElement()
    }
}

extension Rhythm {
    /// Ways to play a rhythm: one hand, the beat in the other hand, both hands with rhythms of their own, and in real pieces; a ratio on any key, on broken chords, and in real pieces.
    static let piece = 4

    /// How many of 1,000 pieces have it.
    static let uses: [String: Double] = Dictionary(rhythmUses.split(separator: ";").compactMap { row in
        let words = row.split(whereSeparator: \.isWhitespace)
        return words.count == 2 ? Double(words[1]).map { (String(words[0]), $0) } : nil
    }) { first, _ in first }

    /// An extract with it, in the key in which it was written, about as hard as `level`. `tempo`: beats a minute where a beat has three notes at most; slower where it has more, down to half.
    static func exercise(_ item: String, level: Double, in keys: Set<MusicKey> = [], not last: String? = nil, tempo: Double, _ library: Library = .shared, _ book: RhythmBook = .shared) -> RhythmExercise? {
        guard let (skill, ratio, _) = split(item), let row = book.row(skill?.id ?? ratio!.id, level, in: keys, not: last) else { return nil }
        let extract = library.extracts[row.extract], metre = extract.metre.split(separator: "/").compactMap { Int($0) }
        guard metre.count == 2 else { return nil }
        let isThree = metre[1] >= 8 && metre[0] % 3 == 0, pulse = isThree ? 3 * 1920 / metre[1] : metre[1] < 8 ? 480 : 1920 / metre[1]
        let share = Double(pulse) / 480, tempo = tempo * min(1, max(0.5, 3.2 / Double(row.density))), unit = pulse == 240 ? "eighths" : pulse == 120 ? "sixteenths" : pulse == 360 ? "dotted eighths" : pulse == 720 ? "dotted quarters" : "quarter notes"
        var sheet = Sheet()
        sheet.tempo = max(10, Int((share * tempo).rounded()))
        var next = RhythmExercise(item: item, title: name(item)!, details: [library.title(row.extract), "\(Int(tempo.rounded())) \(unit) a minute"],
                                  sheet: sheet, hand: nil, on: .one, level: row.level, pulse: pulse, strong: [], share: share)
        next.piece = (row.extract, row.id, row.key)
        return next
    }
}
