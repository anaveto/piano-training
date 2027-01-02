import Foundation

/// Extracts of real pieces in which a pattern of Scales and exercises stands: tools/count-figures.swift finds them with Finds.swift, tools/make-figures.py chooses among them.
@MainActor enum Figures {
    private static let files = Bundle.main.urls(forResourcesWithExtension: "figures", subdirectory: nil) ?? []
    static let book = RhythmBook(files)

    /// The pattern under which pieces are found for a group: its own, else the same movement on the plain scale or chord; nothing where no piece shows it.
    static func name(_ group: String) -> String? {
        guard !files.isEmpty, let drill = Drill(group) else { return nil }
        return names(drill).first(where: figuresInPieces.contains)
    }

    /// The pieces show the pattern of the group itself, not only one like it: a double trill is no row of thirds.
    static func isOwn(_ item: String) -> Bool {
        let group = Drill.split(item)?.group ?? item
        return Drill(group).map { name(group) == "\($0.material):\($0.form.short)" } ?? false
    }

    /// The patterns that a group stands for, the nearest first.
    nonisolated static func names(_ drill: Drill) -> [String] {
        let own = drill.source, isMinor = own.isMinor, scale = isMinor ? "harmonic" : "major", triad = isMinor ? "m" : "M", form: Drill.Form
        switch drill.form {
        case .full, .locked, .outer, .splitOuter, .splitLow, .splitHigh: form = .solid
        case .falling, .open: form = .broken
        case .five, .pattern, .orders: form = .run
        case .doubleTrills: form = .thirds
        case .reach: form = .leaps
        case .joined, .spread, .sunk, .repeated, .boogie: return []
        default: form = drill.form
        }
        let plain: [String]
        switch form {
        case .run where own.isChord, .solid, .broken, .tremolo: plain = [triad, "M"]
        case .alberti, .waltz, .stride, .walking, .tenths: plain = [isMinor ? "cadenceMinor" : "cadence", "cadence"]
        default: plain = [scale, "major"]
        }
        // Sevenths on every step of a scale are chords in a piece.
        return ([drill.material] + plain).map { "\($0):\(form.short)" }
    }

    /// One that has the pattern of a group, about as hard as `level`, in one of the keys if there is any.
    static func row(_ group: String, _ level: Double, in keys: Set<MusicKey> = [], not last: String? = nil, on room: Room = .whole, _ isOpen: @escaping (RhythmBook.Row) -> Bool = { _ in true }) -> RhythmBook.Row? {
        name(group).flatMap { book.row($0, level, in: keys, not: last, fits: { (room.isWhole || lies($0, room)) && isOpen($0) }) }
    }
    private static func lies(_ row: RhythmBook.Row, _ room: Room) -> Bool { Library.shared.reach(row.extract).fits(room, sharps: row.key.sharps) }
    /// There is one that lies on the keys.
    static func isThere(_ group: String, on room: Room) -> Bool { room.isWhole || name(group).map { book.all($0).contains { lies($0, room) } } ?? true }

    /// The name under which the speed of an extract is kept, which is worked as an exercise is: "extract/lieder_12:4-7/major:run".
    nonisolated static func id(_ row: RhythmBook.Row, _ group: String) -> String { "extract/\(row.id)/\(group)" }
    /// Which one that is, and the exercise whose pattern it has.
    static func extract(_ id: String) -> (group: String, row: RhythmBook.Row)? {
        let parts = id.split(separator: "/", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "extract", let row = name(parts[2]).flatMap({ book.all($0).first { $0.id == parts[1] } }) else { return nil }
        return (parts[2], row)
    }

    /// Quarter notes a minute at which the piece itself goes where the extract begins, by its whole score: the mark on the page, else the tempo word, else what the marked pieces of its style and metre have (docs/music-files.md). Nothing where the app has no
    /// whole score of it.
    static func own(_ row: RhythmBook.Row) -> Int? {
        let library = Library.shared, extract = library.extracts[row.extract], work = library.work(row.extract).id
        guard let sheet = Library.whole(of: work), let bar = Library.wholes.bar(extract.bar, line: extract.line, of: work), sheet.bars.indices.contains(bar) else { return nil }
        return max(Climb.slowest, Int(sheet.speed(at: bar).rounded()))
    }
    /// "The target tempo is the piece's tempo plus 20%", to the nearest whole beat.
    nonisolated static func goal(_ tempo: Int) -> Int { (12 * tempo + 5) / 10 }

    /// The same where no score says it: somewhat slower than the exercise was clean, as there is more to read than the pattern. `speed`: its notes a minute.
    nonisolated static func tempo(_ speed: Double, _ row: RhythmBook.Row) -> Int {
        Int(min(100, max(40, 0.7 * speed / Double(max(1, row.density)))).rounded())
    }
}

extension Sheet {
    /// The patterns of Scales and exercises that one hand has in it: those of Finds.swift, and what an accompaniment is made of.
    func figures(staff: Int) -> Set<String> {
        var out = Set(finds(0..<bars.count, staves: staff...staff).compactMap { find in find.form.flatMap { form in find.repeats == 1 ? find.material.map { "\($0):\(form.short)" } : nil } })
        let scale = isMinor ? "harmonic" : "major", cadence = isMinor ? "cadenceMinor" : "cadence"
        var waltz = 0, stride = 0, walking = 0, held = 0
        for bar in bars.indices {
            let whole = ticks(of: bar), time = time(at: bar)
            var strikes: [Int: Set<Int>] = [:], spans: [(from: Int, to: Int)] = []
            for voice in bars[bar].voices {
                for (event, start) in zip(voice.events, Self.starts(voice.events, bar: whole)) where !event.isGrace {
                    let own = event.pitches.filter { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }
                    guard !own.isEmpty else { continue }
                    strikes[start, default: []].formUnion(own.map(\.key))
                    spans.append((start, start + Int(event.length.ticks)))
                    if event.marks.contains(where: { $0 == "trill-mark" }) { out.insert("major:" + Drill.Form.trills.short) }
                    if event.marks.contains(where: { $0.hasSuffix("turn") }) { out.insert("major:" + Drill.Form.turns.short) }
                }
            }
            let ons = strikes.keys.sorted(), keys = ons.map { strikes[$0]!.sorted() }
            // One note stays while another begins.
            if spans.contains(where: { span in span.to - span.from >= 480 && ons.contains { $0 > span.from && $0 < span.to - 20 } }) { held += 1 }
            guard staff == 1, ons.count > 2 else { continue }
            func isChord(_ i: Int) -> Bool { keys[i].count > 1 && keys[i][0] > keys[i - 1][0] }
            if time.beats % 3 == 0, time.unit != 16, ons.count == 3, keys[0].count < 3, isChord(1), keys[2].count > 1, keys[2][0] > keys[0][0] { waltz += 1 }
            if time.beats % 2 == 0, ons.count == 4 || ons.count == 8, Swift.stride(from: 0, to: ons.count, by: 2).allSatisfy({ keys[$0].count < 3 && isChord($0 + 1) }) { stride += 1 }
            if time.beats == 4, time.unit == 4, ons == [0, 480, 960, 1440], keys.allSatisfy({ $0.count == 1 }), Set(keys).count > 2 { walking += 1 }
        }
        if waltz > 1 { out.insert(cadence + ":" + Drill.Form.waltz.short) }
        if stride > 1 { out.insert(cadence + ":" + Drill.Form.stride.short) }
        if walking > 1 { out.insert(cadence + ":" + Drill.Form.walking.short) }
        if held > 1 { out.insert(scale + ":" + Drill.Form.held.short) }
        return out
    }

    /// The most notes, or chords, that one hand strikes in a beat: a quarter, or three eighths in 6/8 and the like.
    var density: Int {
        var most = 1
        for bar in bars.indices {
            let time = time(at: bar), beat = time.unit >= 8 && time.beats % 3 == 0 ? 3 * 1920 / time.unit : 480
            for staff in 0...1 {
                var ons: Set<Int> = []
                for voice in bars[bar].voices {
                    for (event, start) in zip(voice.events, Self.starts(voice.events, bar: ticks(of: bar))) where !event.isGrace && event.pitches.contains(where: { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }) { ons.insert(start) }
                }
                most = max(most, Dictionary(grouping: ons) { $0 / beat }.values.map(\.count).max() ?? 0)
            }
        }
        return most
    }
}
