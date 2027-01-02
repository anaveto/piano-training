import Foundation

/// Extracts, tunes and exercises that are made by rule, in files of the app's own forms, with the same notes in each run. The app's own music is not in the public repository, and what is played of it
/// must not stand there in a kept run either; with these instead a run of Sight reading, Lead sheets, Transposition and the rhythms of real pieces can be kept, and runs in every copy.
@MainActor enum MadeMusic {
    static let composer = "Made for the tests"

    /// From now on the app's files are these: before `begin()`, and in a program of its own, as the app keeps what it has once read (`alone` in tools/unit.py).
    static func takesPlace() throws { _ = try place.get() }
    private static let place = Result {
        let tree = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TREE"] ?? "."), files = FileManager.default, folder = scratch.appending(path: "made")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // All that is no music: fonts, sounds, words.
        for one in try files.contentsOfDirectory(at: tree.appending(path: "PianoTraining"), includingPropertiesForKeys: nil) where !["swift", "scores", "leads", "bank", "rhythms", "passages", "pieces", "list", "notes"].contains(one.pathExtension) {
            try files.createSymbolicLink(at: folder.appending(path: one.lastPathComponent), withDestinationURL: one)
        }
        let data = tree.appending(path: "Verovio/data")
        try files.createSymbolicLink(at: folder.appending(path: "data"), withDestinationURL: data)
        guard !Bundle.isRead, let engraver = Engraver(fonts: data) else { throw CocoaError(.featureUnsupported) }
        try scores(to: folder)
        try leads().write(to: folder.appending(path: "Made.leads"))
        for grade in Course.grades { try bank(grade, engraver).write(to: folder.appending(path: "Bach-\(grade).bank")) }
        Bundle.made = folder
    }

    /// The same draws in each run, whatever else is drawn.
    struct Dice {
        var state: UInt64
        mutating func next(_ count: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(count))
        }
        mutating func one<Thing>(_ all: [Thing]) -> Thing { all[next(all.count)] }
    }

    // MARK: Notes

    /// A letter as the signature has it. `step`: letters from C0.
    private static func pitch(_ step: Int, _ sharps: Int, by more: Int = 0) -> Sheet.Pitch {
        let order = [3, 0, 4, 1, 5, 2, 6], letter = step % 7
        return Sheet.Pitch(step: step, alter: (sharps > 0 && order.prefix(sharps).contains(letter) ? 1 : sharps < 0 && order.suffix(-sharps).contains(letter) ? -1 : 0) + more)
    }
    /// The letter on which the key begins.
    private static func tonic(_ sharps: Int, _ isMinor: Bool) -> Int { (sharps * 4 + 28 + (isMinor ? 5 : 0)) % 7 }

    /// Bars of two hands, the harder the higher `level` is, from 1 to 10: five notes of one hand first, then both hands, eighths, leaps, chords, triplets, notes far from the staff, two parts in a hand.
    static func sheet(_ level: Int, _ dice: inout Dice, time: Sheet.Time = .init(), sharps: Int = 0, isMinor: Bool = false, bars count: Int = 4, pickup: Bool = false) -> (sheet: Sheet, marks: Set<String>) {
        var own = Sheet(), marks: Set<String> = []
        (own.title, own.composer, own.isMinor) = ("Made", composer, isMinor)
        let first = tonic(sharps, isMinor), reach = level < 3 ? 4 : level < 6 ? 7 : 11
        func length(_ type: Int, _ dots: Int = 0, triplet: Bool = false) -> Sheet.Length { .init(type: type, dots: dots, actual: triplet ? 3 : 1, normal: triplet ? 2 : 1) }
        /// What fills a beat, or two of them.
        func beats(_ hard: Int, _ left: Int) -> [Sheet.Length] {
            if time.unit == 8 { return hard < 5 ? [length(4, 1)] : hard < 7 ? [length(4), length(8)] : [length(8), length(8), length(8)] }
            var all = [[length(4)]]
            if left >= 2 { all.append([length(2)]) }
            if hard > 2 { all.append([length(8), length(8)]) }
            if hard > 4, left >= 2 { all.append([length(4, 1), length(8)]) }
            if hard > 5 { all += [Array(repeating: length(8, triplet: true), count: 3), [length(8, 1), length(16)]] }
            if hard > 7 { all.append(Array(repeating: length(16), count: 4)) }
            return dice.one(all)
        }
        /// A voice that walks by steps, and by leaps where it is hard.
        func line(_ low: Int, _ hard: Int, chords: Bool) -> [[Sheet.Event]] {
            var at = low
            return (0..<count).map { bar in
                var events: [Sheet.Event] = [], left = time.unit == 8 ? time.beats / 3 : time.beats
                while left > 0 {
                    let some = bar == count - 1 && left <= 2 ? [time.unit == 8 ? length(4, 1) : length(left == 2 ? 2 : 4)] : beats(hard, left), ticks = some.map(\.ticks).reduce(0, +)
                    for own in some {
                        let leap = hard > 5 && dice.next(4) == 0
                        if leap { marks.insert("leaps") }
                        at += leap ? dice.one([-5, -4, 4, 5]) : dice.one([-1, 1, 1, -1, 2, -2])
                        at = min(low + reach, max(low, at))
                        if bar == count - 1, left <= 2 { at = low }
                        var pitches = [pitch(at, sharps, by: hard > 4 && dice.next(9) == 0 ? dice.one([-1, 1]) : 0)]
                        if pitches[0] != pitch(at, sharps) { marks.insert("accidentals") }
                        if chords, own.type <= 4, dice.next(2) == 0 { pitches += [pitch(at + 2, sharps), pitch(at + 4, sharps)]; marks.insert("chords") }
                        if hard > 8, own.type == 4, dice.next(3) == 0 { pitches = [pitch(at, sharps), pitch(at + 7, sharps)]; marks.insert("octaves") }
                        var event = Sheet.Event(pitches: hard > 3 && dice.next(8) == 0 && left > 1 ? [] : pitches, length: own)
                        if !event.pitches.isEmpty, hard > 2, dice.next(7) == 0 { event.marks.insert(dice.one(["staccato", "accent", "tenuto"])) }
                        if own.isTuplet { marks.insert("triplets") }
                        if own.type == 16 || own.dots > 0 && own.type == 8 { marks.insert("notes off the beat") }
                        events.append(event)
                    }
                    left -= max(1, Int((ticks / (time.unit == 8 ? 720 : 480)).rounded()))
                }
                return events
            }
        }
        // Around middle C: the right hand on the tonic above it, far above for the hardest.
        let high = 28 + first + (level > 8 ? 7 : 0), low = (first > 3 ? 14 : 21) + first - (level > 8 ? 7 : 0), rest = [Sheet.Event(length: length(0))]
        if level > 8 { marks.insert("ledger lines") }
        let right = line(high, level, chords: level > 6), left = level < 2 ? Array(repeating: rest, count: count) : line(low, level - 2, chords: level > 4), inner = level == 8 ? line(high - 5, 1, chords: false) : nil
        if inner != nil { marks.insert("two parts in one hand") }
        own.bars = (0..<count).map { bar in
            var next = Sheet.Bar(voices: [.init(staff: 0, events: right[bar])] + (inner.map { [.init(staff: 0, events: $0[bar])] } ?? []) + [.init(staff: 1, events: left[bar])])
            if bar == 0 { (next.time, next.sharps) = (time, sharps) }
            return next
        }
        // The last note of a bar is held into the next one where that has the same.
        for bar in 0..<count - 1 where level > 3 {
            guard let last = own.bars[bar].voices[0].events.indices.last, let next = own.bars[bar + 1].voices[0].events.first, own.bars[bar].voices[0].events[last].pitches.map(\.key) == next.pitches.map(\.key), !next.pitches.isEmpty else { continue }
            for index in own.bars[bar].voices[0].events[last].pitches.indices { own.bars[bar].voices[0].events[last].pitches[index].isTied = true }
        }
        if pickup, time.unit == 4 {
            own.bars[0].voices = own.bars[0].voices.map { .init(staff: $0.staff, events: [.init(pitches: $0.staff == 0 ? [pitch(high + 4, sharps)] : [], length: length(4))]) }
            own.bars[0].ticks = 480
        }
        return (own, marks)
    }

    // MARK: Files

    private static func short(_ value: Int) -> [UInt8] { withUnsafeBytes(of: Int16(value).littleEndian) { Array($0) } }
    private static func long(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
    private static func packed(_ data: Data) throws -> Data { try (data as NSData).compressed(using: .lzma) as Data }
    private static func packed(json: Any) throws -> Data { try packed(JSONSerialization.data(withJSONObject: json, options: .sortedKeys)) }

    /// Forty pieces of five styles, four extracts of four bars in each, and which rhythms each of them has.
    private static func scores(to folder: URL) throws {
        let styles = [("Classical", "Studies", "Study"), ("Folk", "Songs", "Song"), ("Jazz", "Songs", "Song"), ("Four parts", "Hymns", "Hymn"), ("Romantic", "Dances", "Dance")]
        let times = [Sheet.Time(), .init(beats: 3, unit: 4), .init(beats: 6, unit: 8), .init(beats: 2, unit: 4)]
        var dice = Dice(state: 1), rows = Data(), texts: [Data] = [], works: [[String: Any]] = [], extracts: [(id: String, level: Double, sharps: Int)] = []
        for number in 0..<40 {
            let (style, collection, kind) = styles[number % 5], isMinor = number % 7 == 3, time = style == "Jazz" ? times[0] : times[number % 4], sharps = [0, 1, -1, 2, -2, 3, -3, 4][number / 5]
            var lines: [Data] = []
            for place in 0..<4 {
                let level = 1 + (number / 5 + 2 * place + number % 3) % 9, (own, marks) = sheet(level, &dice, time: time, sharps: sharps, isMinor: isMinor), root = try own.whole()
                // The app's files name the key of each note, so that how far an extract goes is known without an engraving.
                let notes = root.every("note").filter { $0.first("pitch") != nil }, keys = own.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }
                guard notes.count == keys.count else { throw CocoaError(.coderInvalidValue) }
                for (note, key) in zip(notes, keys) { note.attributes["key"] = "\(key)" }
                lines.append(Data(root.xml.replacingOccurrences(of: "\n", with: "").utf8))
                rows += short(number) + short(4 * place + 1) + short(Library.bits(marks) | (style == "Jazz" ? 1 << 13 : 0)) + short(place)
                rows += [4, isMinor ? 1 : 0, 0, UInt8(time.beats), UInt8(time.unit)] + (-7...7).map { UInt8(min(250, 25 * level + 2 * abs($0))) }
                extracts.append(("m\(number):\(4 * place + 1)-4", Double(level), sharps))
            }
            texts.append(try packed(Data(lines.joined(separator: [10]))))
            works.append(["id": "m\(number)", "title": "Piece \(number)", "composer": composer, "style": style, "collection": collection, "kind": kind, "source": "", "licence": "", "length": texts[number].count])
        }
        // The texts stand behind the list, and the list says where: it gets more room than it takes.
        let begins = 16 + rows.count, room = 20_000
        var at = begins + room
        for number in works.indices { works[number]["offset"] = at; at += texts[number].count }
        let list = try packed(json: works)
        try (Data("SRB3".utf8) + long(extracts.count) + long(begins) + long(list.count) + rows + list + Data(count: room - list.count) + Data(texts.joined())).write(to: folder.appending(path: "Made.scores"))
        let bends = ["slower": "rit.", "faster": "accel.", "atempo": "a tempo", "waves": "accel."]
        try packed(json: Dictionary(uniqueKeysWithValues: rhythmsInPieces.sorted().map { thing in
            (thing, (0..<10).map { number -> [Any] in
                let own = dice.one(extracts), changes: [[Any]] = bends[thing].map { [[1920, $0], [7680]] } ?? []
                return [own.id, own.level, rhythmsOfOneHand[thing].map { $0 + 1 } ?? 1 + dice.next(3), number % 2, own.sharps, 1 + dice.next(4), 480, changes]
            })
        })).write(to: folder.appending(path: "Made.rhythms"))
    }

    /// Sixty tunes of three extracts with eight bars, in major and minor, over the chords that most tunes have and over others.
    private static func leads() throws -> Data {
        var dice = Dice(state: 2)
        // Letters and half steps above the tonic, and the kind of chord.
        typealias Chord = (letter: Int, semitones: Int, type: String)
        let major: [[Chord]] = [[(0, 0, ""), (4, 7, "7")], [(0, 0, "maj7"), (5, 9, "m7"), (1, 2, "m7"), (4, 7, "7")], [(0, 0, ""), (3, 5, ""), (4, 7, "7"), (0, 0, "6")], [(1, 2, "m7"), (4, 7, "7"), (0, 0, "maj7")], [(0, 0, "7"), (3, 5, "7"), (0, 0, "7"), (4, 7, "9")],
                                [(0, 0, "maj7"), (6, 10, "7"), (5, 9, "7"), (5, 8, "7"), (4, 7, "7")]]
        let minor: [[Chord]] = [[(0, 0, "m"), (4, 7, "7")], [(0, 0, "m7"), (3, 5, "m7"), (4, 7, "7")], [(1, 2, "m7b5"), (4, 7, "7b9"), (0, 0, "m6")], [(0, 0, "m"), (6, 10, ""), (5, 8, ""), (4, 7, "7")]]
        return try packed(json: (0..<60).map { number -> [String: Any] in
            let isMinor = number % 4 == 3, times = [Sheet.Time(), Sheet.Time(), .init(beats: 3, unit: 4)], time = times[number % 3], style = ["Jazz", "Folk", "Bossa Nova"][number / 10 % 3]
            let all = (0..<3).map { place -> [String: Any] in
                let sharps = [0, -1, 1, -2, 2, -3][number % 6], level = 1 + (number + 3 * place) % 8, chords = dice.one(isMinor ? minor : major), (own, _) = sheet(min(5, level), &dice, time: time, sharps: sharps, isMinor: isMinor, bars: 8)
                let bars = own.bars.enumerated().map { bar, own -> [String: Any] in
                    var notes = own.voices[0].events.map { event -> [Int] in
                        let top = event.pitches.first
                        return [top?.step ?? -1, top?.alter ?? 0, event.length.type, event.length.dots, event.length.actual, event.length.normal, top?.isTied == true ? 1 : 0]
                    }
                    // A tie that goes to another note, as in 5 of the 9,648 ties in the app's tunes.
                    if number % 7 == 4, bar == 2 { notes[notes.count - 1][6] = 1 }
                    func change(_ tick: Int, _ index: Int) -> [Any] {
                        let chord = bar == 7 ? chords.first { $0.semitones == 0 }! : chords[index % chords.count]
                        // Now and then the third is the bass.
                        return [tick, chord.letter, chord.semitones, chord.type] + (level > 5 && index % 5 == 2 ? [(chord.letter + 2) % 7, (chord.semitones + (chord.type.hasPrefix("m") && chord.type != "maj7" ? 3 : 4)) % 12] : [])
                    }
                    return ["n": notes, "c": level % 2 == 0 && time.beats == 4 && bar < 7 ? [change(0, 2 * bar), change(960, 2 * bar + 1)] : [change(0, bar)]]
                }
                return ["time": [time.beats, time.unit], "sharps": sharps, "bars": bars, "level": Double(level), "number": place + 1, "swing": style == "Jazz" ? [[0, 8]] : []]
            }
            return ["id": "made-\(number)", "title": "Tune \(number)", "by": composer, "year": "\(1900 + number)", "styles": [style], "from": "", "minor": isMinor, "either": number % 10 == 4, "extracts": all]
        })
    }

    /// Six exercises of a grade, four in major and two in minor, each engraved in every key.
    private static func bank(_ grade: Int, _ engraver: Engraver) throws -> Data {
        var heads = Data(), pieces = Data(), count = 0
        for number in 0..<6 {
            let isMinor = number > 3
            for sharps in -7...7 {
                // The same notes in each key, as they stand on the staff.
                var dice = Dice(state: UInt64(100 * grade + number))
                let (own, _) = sheet(max(1, grade - 1), &dice, time: number % 3 == 2 ? .init(beats: 3, unit: 4) : .init(), sharps: sharps, isMinor: isMinor, pickup: number == 1), piece = try own.engraved(engraver, tolerant: true).piece
                heads += short(number + 1) + short(sharps + 7 + (isMinor ? 15 : 0)) + long(pieces.count)
                var all = [piece.beats, piece.unit, piece.upbeat / 10, piece.ticks / 10, piece.lines.count, piece.notes.count]
                for note in piece.notes { all += [note.key, note.start / 10, note.end / 10, note.staff, note.voice, note.touch.rawValue] }
                for line in piece.lines {
                    all += [line.start / 10, line.end / 10, line.height] + line.staves.prefix(2) + [line.columns.count, line.glyphs.count, line.strokes.count, line.shapes.count]
                    for column in line.columns { all += [column.tick / 10, column.x] }
                    for glyph in line.glyphs { all += [glyph.note, glyph.code - 0xE000, glyph.x, glyph.y] }
                    for stroke in line.strokes { all += [stroke.note, stroke.x1, stroke.y1, stroke.x2, stroke.y2, stroke.width] }
                    for shape in line.shapes { all += [shape.note, shape.curved ? 1 : 0, shape.points.count] + shape.points.flatMap { [Int($0.x), Int($0.y)] } }
                }
                pieces += Data(all.flatMap(short))
                count += 1
            }
        }
        // Where each begins is counted from the start of the file.
        let first = 12 + 8 * count
        for index in 0..<count {
            let at = 8 * index + 4, own = heads[at..<at + 4].reversed().reduce(0) { $0 << 8 | Int($1) }
            heads.replaceSubrange(at..<at + 4, with: long(own + first))
        }
        return Data("SRB2".utf8) + long(count) + long(Engraver.width * Engraver.space) + heads + pieces
    }
}
