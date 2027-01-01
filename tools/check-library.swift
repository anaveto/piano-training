// Loads every extract, each in one key after another, and plays it to the judge: played exactly, it has to be right all over.
//   tools/session/build.sh OUT tools/check-library.swift -O     with the keys of tools/player.swift
//   check-library FILE.scores... PART PARTS; beside it a folder `data`, see Engraver.swift.
// All files at once: the app reads them together, and a rule for one can catch pieces of another. Part 0 of 60 takes 15 seconds.
import Foundation


@MainActor func check(_ files: [URL], _ part: Int, _ parts: Int) {
    let library = Library(files), keys = (0..<30).map { MusicKey(rawValue: $0) }
    var bad: [String: [String]] = [:], count = 0, wide = 0, slowest = 0.0, total = 0.0, touches: [String: Int] = [:], ornaments = 0, spoiled = 0
    func expect(_ name: String, _ ok: Bool, _ what: String) { if !ok { bad[name, default: []].append(what) } }
    for index in library.extracts.indices where index % parts == part {
        let mine = keys.filter { $0.isMinor == library.extracts[index].isMinor }, key = mine[index / parts % mine.count]
        let name = "\(library.id(index)) in \(key.name)"
        let piece: Piece, began = ProcessInfo.processInfo.systemUptime
        do { piece = try library.piece(index, in: key) } catch is Engraver.Wide { wide += 1; continue } catch { expect("engraved", false, "\(name) \(error)"); continue }
        let took = ProcessInfo.processInfo.systemUptime - began
        (slowest, total, count) = (max(slowest, took), total + took, count + 1)
        for note in piece.notes { touches["\(note.touch)", default: 0] += 1 }
        let level = library.level(index, sharps: key.sharps)
        expect("level 1 to 10", (1...10.2).contains(level), "\(name) \(level)")
        for hand in [nil, 0, 1] as [Int?] {
            let passage = Passage(piece, Settings(), tempo: 60, hand: hand, extract: (library.id(index), "", level))
            func play(_ presses: ([Press]) -> [Press]) -> [Int] {
                passage.schedule(start: 1000, tick: passage.pace)
                // Staccato is played short, unless another voice holds the key.
                let mine = piece.notes.indices.filter { passage.isPlayed($0) }.map { piece.notes[$0] }
                let short = Set(mine.filter { note in
                    note.touch == .staccato && !mine.contains { $0.key == note.key && $0.start == note.start && $0.touch != .staccato && $0.end >= note.end }
                }.map { [$0.key, Int(passage.sounds($0.start).rounded())] })   // where it sounds: swung notes come later
                return perform(passage, presses(score(passage).map { press in
                    let start = Int(((press.on - 1000) / passage.tick).rounded())
                    return short.contains([press.key, start]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
                }))
            }
            // A note without a length, a fault of the file, is judged only with another one on its key at that moment.
            let long = Set(piece.notes.indices.filter { passage.isPlayed($0) }.map { piece.notes[$0] }.filter { $0.key == 0 || $0.end > $0.start }.map { [$0.key, $0.start] })
            let judged = piece.notes.indices.filter { passage.isPlayed($0) && piece.notes[$0].touch != .grace && long.contains([piece.notes[$0].key, piece.notes[$0].start]) }.count
            if judged == 0 { expect("something to play", false, name); continue }
            let marks = play { $0 }
            let off = piece.notes.indices.filter { passage.marks[$0] != .right && passage.isPlayed($0) && piece.notes[$0].touch != .grace }.prefix(3).map { "\(piece.notes[$0])" }
            expect("played exactly: all right", marks[0] == judged && marks[1...2] == [0, 0] && marks[4] == 0, "\(name) hand \(hand ?? 2) \(marks) of \(judged) \(off)")
            expect("played exactly: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count > 0, "\(name) \(passage.score)")
            let none = play { _ in [] }
            expect("nothing played: nothing right but rests", none[0] == piece.notes.indices.filter { passage.isPlayed($0) && piece.notes[$0].key == 0 }.count, "\(name) \(none)")
            guard hand == nil else { continue }
            /// Whether no other note has one of these keys at that time.
            func isFree(_ wanted: Set<Int>, _ note: Piece.Note, _ keys: [Press]) -> Bool {
                let on = 1000 + passage.sounds(note.start) * passage.tick
                return !keys.contains { wanted.contains($0.key) && ($0.key != note.key || abs($0.on - on) > 0.001) && $0.on < on + 0.7 && $0.off > on - 0.35 } && !piece.notes.contains { $0.touch == .grace && wanted.contains($0.key) && abs($0.start - note.start) < Piece.quarter }
                    && !piece.notes.contains { $0.ornament != nil && $0.start < note.end && $0.end > note.start && ($0.key != note.key || $0.staff != note.staff) && abs($0.key - note.key) < 6 }
            }
            /// The ornament stroke by stroke, its first one on the beat.
            func strokes(_ keys: [Int], _ note: Piece.Note) -> [Press] {
                let on = 1000 + passage.sounds(note.start) * passage.tick, own = min(0.07, Double(note.end - note.start) * passage.tick / Double(keys.count + 2))
                return keys.enumerated().map { Press(key: $0.element, on: on + Double($0.offset) * own, off: on + Double($0.offset + 1) * own - 0.004) }
            }
            // The grace notes and each ornament with its own keys as well: no mistake.
            let more = play { keys in
                // Those that are played below stroke by stroke come without the hand's own strokes.
                let own = piece.notes.filter { note in note.ornament.map { note.end > note.start && isFree($0.above.union($0.below).union([note.key]), note, keys) } == true }.map { [$0.key, $0.start] }
                var all = keys.isEmpty ? [] : score(passage) { key, start, isGrace in !isGrace && !own.contains([key, start]) }
                for note in piece.notes {
                    let on = 1000 + Double(note.start) * passage.tick
                    if note.touch == .grace, !all.contains(where: { $0.key == note.key && $0.on == on - 0.06 }) { all.append(Press(key: note.key, on: on - 0.06, off: on - 0.03)) }
                    // Not where one of its keys is due itself.
                    guard let own = note.ornament, note.end > note.start, isFree(own.above.union(own.below).union([note.key]), note, keys) else { continue }
                    let up = own.above.min(), down = own.below.max(), m = note.key
                    // Where the small notes that close a trill are printed, they are played once.
                    let isClosed = own.order == .ending && piece.notes.contains { $0.touch == .grace && $0.start == note.end && own.below.contains($0.key) }
                    let mine = switch own.order {
                    case .ending where isClosed: [m, up!, m, up!, m]
                    case .ending: [m, up!, m, up!, m, down!, m]
                    case .above: [up!, m, down!, m]
                    case .below: [down!, m, up!, m]
                    case .free: [m] + [up, down].compactMap { $0 }.flatMap { [$0, m] }
                    }
                    ornaments += 1
                    all.removeAll { $0.key == m && abs($0.on - 1000 - passage.sounds(note.start) * passage.tick) < 0.001 }
                    all += strokes(mine, note)
                }
                return all
            }
            let red = piece.notes.indices.filter { passage.marks[$0] == .wrong }.prefix(3).map { "\(piece.notes[$0])" }
            expect("with grace notes and ornaments: no wrong key", more[4] == 0 && more[2] == 0, "\(name) \(more) of \(judged) \(red) graces \(piece.notes.filter { $0.touch == .grace }.map { "\($0.key):\($0.start)" })")
            expect("the ornaments: green", !piece.notes.indices.contains { piece.notes[$0].ornament != nil && passage.marks[$0] == .off }, "\(name) \(more)")
            // One wrong key in each ornament: the key below at the beginning of a trill, else one that is not its own.
            for note in piece.notes where note.ornament != nil && note.end > note.start {
                let own = note.ornament!, m = note.key, mine = own.above.union(own.below)
                guard let odd = own.order == .ending ? own.below.max() : [1, -1, 2, -2].map({ m + $0 }).first(where: { !mine.contains($0) }), isFree(mine.union([m, odd]), note, score(passage)) else { continue }
                let odds = play { _ in score(passage) { key, start, isGrace in isGrace || key != m || start != note.start }.filter { $0.key != m || abs($0.on - 1000 - passage.sounds(note.start) * passage.tick) > 0.001 } + strokes([m, odd, m], note) }
                let at = piece.notes.firstIndex { $0.ornament != nil && $0.key == m && $0.start == note.start && $0.staff == note.staff }!
                spoiled += 1
                expect("a wrong key in an ornament: the note is red, and it is one mistake", passage.marks[at] == .wrong && odds[4] == 1 && passage.wrong == 1 && passage.score.points == Double(passage.score.count) - 1, "\(name) \(m):\(note.start) with \(odd), \(own), \(odds)")
            }
        }
    }
    print("part \(part): \(count) extracts, \(wide) too wide in their key, \(Int(1000 * total / Double(max(1, count)))) ms each, slowest \(Int(1000 * slowest)) ms, \(touches.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); \(ornaments) ornaments played, \(spoiled) with a wrong key")
    for (name, what) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(what.count), as \(what.prefix(4))") }
    if bad.isEmpty { say(true, "part \(part)") }
}

/// An extract in 4/4 that the list names shows the sign for it and is counted in halves.
@MainActor func halves(_ files: [URL]) {
    let plain = Library(files), list = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).list")
    let own = plain.extracts.indices.lazy.filter { plain.extracts[$0].metre == "4/4" }.prefix(20), names = own.map { plain.id($0) }
    try! names.joined(separator: "\n").write(to: list, atomically: true, encoding: .utf8)
    let marked = Library(files, halves: list)
    for (index, name) in zip(own, names) {
        let key = MusicKey(rawValue: plain.extracts[index].isMinor ? 22 : 7)
        guard let before = try? plain.piece(index, in: key), let after = try? marked.piece(index, in: key) else { continue }
        func cuts(_ piece: Piece) -> Int { piece.lines.flatMap(\.glyphs).filter { $0.code == 0xE08B }.count }
        say(before.metre.lengths == [480, 480, 480, 480] && after.metre.lengths == [960, 960] && cuts(before) == 0 && cuts(after) > 0, "\(name) in halves: beats \(after.metre.lengths), \(cuts(after)) signs")
    }
}

/// The page shows the number of every kind of tuplet in it, also where the passage comes from the middle of a piece that has it before.
@MainActor func tuplets(_ files: [URL]) {
    let library = Library(files)
    var count = 0, lacking: [String] = []
    for index in library.extracts.indices where index % 12 == 0 && library.extracts[index].layout == .two {
        guard let root = try? library.music(index).root else { continue }
        // Groups within a group have their own numbers printed, a triplet of triplets 3 and 3, and the notes the product, 9.
        let numbers = Set(root.every("note").filter { let own = $0.all("notations/tuplet").filter { $0.attributes["type"] == "start" }; return own.count == 1 && own[0].attributes["number"] ?? "1" == "1" }.compactMap { $0.text("time-modification/actual-notes") })
        guard !numbers.isEmpty, let piece = try? library.piece(index, in: MusicKey(rawValue: library.extracts[index].isMinor ? 22 : 7)) else { continue }
        count += 1
        let drawn = Set(piece.lines.flatMap(\.glyphs).filter { (0xE880...0xE889).contains($0.code) }.map { Character("\($0.code - 0xE880)") })
        if !numbers.allSatisfy({ drawn.isSuperset(of: $0) }) { lacking.append("\(library.id(index)) \(numbers.sorted()) \(drawn.sorted())") }
    }
    say(count > 0 && lacking.isEmpty, "\(count) extracts with tuplets show their numbers, \(lacking.count) do not \(lacking.prefix(6))")
}

/// An extract that changes its metre is among those to read, at its level; each bar has its own beats, and a choice of metres has it only under its own name.
@MainActor func metres(_ files: [URL]) {
    let library = Library(files), changing = library.extracts.indices.filter { library.extracts[$0].changes }
    guard !changing.isEmpty else { return }
    var odd: [String] = [], others = 0
    for index in changing {
        guard let piece = try? library.piece(index, in: MusicKey(rawValue: library.extracts[index].isMinor ? 22 : 7)) else { odd.append("\(library.id(index)) not drawn"); continue }
        let beats = Beats(piece), pulses = Pulses(piece)
        for (number, bar) in piece.counted.enumerated() where number > 0 || piece.upbeat == 0 {
            let first = beats.number(at: Double(bar.start)), lengths = bar.metre.lengths, quarter = Piece.isCompound(bar.metre.beats, bar.metre.unit) ? 12 * Piece.quarter / bar.metre.unit : Piece.quarter
            // The last bar may end before its metre does.
            let own = lengths.indices.map { beats[first + $0] }.filter { $0.tick < piece.begins[number + 1] }
            if own.isEmpty || own.map(\.length) != Array(lengths.prefix(own.count)) || own[0].tick != bar.start || !own[0].isStrong || pulses[bar.start] != (pulses[bar.start].number, bar.start, quarter) { odd.append("\(library.id(index)) bar \(number + 1): \(own.map(\.length)) in \(bar.metre.groups)/\(bar.metre.unit)") }
        }
        guard Set(piece.counted.map(\.metre.quarters)).count > 1 else { continue }
        others += 1
        if piece.tempo(60) != Metre([4], 4).tempo(60) { odd.append("\(library.id(index)): \(piece.tempo(60))") }
    }
    say(Set(library.styles.values.joined()).isSuperset(of: changing) && odd.isEmpty, "\(changing.count) extracts change their metre and are read, each bar with its own beats, \(others) with beats of two lengths: \(odd.count) not \(odd.prefix(4))")
    var reading = Reading()
    reading.metres = [Reading.changing]
    let chosen = Set(reading.extracts(of: library).values.joined())
    reading.metres = ["3/4", "4/4"]
    say(chosen == Set(changing) && Set(reading.extracts(of: library).values.joined()).isDisjoint(with: changing), "“\(Reading.changing)” chooses these alone, 3/4 and 4/4 none of them")
    reading.metres = [Reading.changing]
    var shelf = Shelf(reading, library, hasBook: false, seen: []), levels: [Int: Int] = [:], off = 0
    for level in 1...10 {
        for key in [7, 22].map(MusicKey.init) { for style in shelf.styles {
            while let index = shelf.pop(style, key: key, level: Double(level)...Double(level), slack: 0.5, .new) {
                levels[level, default: 0] += 1
                if abs(library.level(index, sharps: key.sharps) - Double(level)) > 0.5 { off += 1 }
            }
        } }
    }
    say(off == 0 && levels.count > 5, "they come at their levels: \(levels.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }), \(off) elsewhere")
}

let words = CommandLine.arguments.dropFirst()
MainActor.assumeIsolated { check(words.dropLast(2).map { URL(fileURLWithPath: $0) }, CommandLine.part(-2).0, CommandLine.part(-2).1)
    if words[words.endIndex - 2] == "0" { halves(words.dropLast(2).map { URL(fileURLWithPath: $0) }); tuplets(words.dropLast(2).map { URL(fileURLWithPath: $0) }); metres(words.dropLast(2).map { URL(fileURLWithPath: $0) }) } }
