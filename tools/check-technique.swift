// Checks Technique: the fingers against the usual tables, then exercises of every kind, each in one key after another:
// engraved with the keys that belong there, and played exactly, right all over.
//   tools/session/build.sh OUT tools/check-technique.swift -O     with the keys of tools/player.swift
//   check-technique PART PARTS
//   check-technique syllabus PART PARTS     the technical tests of the syllabus in every key
// beside a folder `data`, see Engraver.swift.
import Foundation


@MainActor func fingers() {
    func scales(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    // From the tonic up, in the order of the signatures from seven flats to seven sharps; "Scales, Chords, Arpeggios and Cadences" and ABRSM.
    let tables = [("major", 0, "1231234 2341231 2312341 3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 2341231 2312341"),
                  ("major", 1, "1321432 4321321 3214321 3214321 3214321 3214321 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321"),
                  ("harmonic", 0, "3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 3412312 3412312 3412312 3123412 4123123"),
                  ("harmonic", 1, "3214321 2143213 2132143 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321 3214321 2143213 2132143")]
    for (material, staff, table) in tables {
        let drill = Drill("\(material):run")!
        for (key, usual) in zip(drill.keys, scales(table)) {
            let own = Drill.cycle(drill.hands(in: key)[staff].prefix(7).map { $0[0].key }, left: staff == 1).map(String.init).joined()
            say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own)\(own == usual ? "" : ", usual \(usual)")")
        }
    }
    let arpeggios = [("M:run", 0, 7, "1231235321321"), ("M:run", 1, 7, "5421421241245"), ("M:run", 1, 9, "5321321231235"), ("M:run", 0, 5, "2124124214212"), ("M:run", 1, 5, "3213213123123"), ("m:run", 1, 26, "2142142412412")]
    for (group, staff, key, usual) in arpeggios {
        let drill = Drill(group)!, key = MusicKey(rawValue: key), own = drill.fingers(staff, drill.hands(in: key)[staff]).map { "\($0[0])" }.joined()
        say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own), usual \(usual)")
    }
    for (group, staff, usual) in [("major:h1", 0, "1234543212345432"), ("major:h1", 1, "5432123454321234"), ("major:h2", 0, "1254343212543432"), ("major:p1235", 0, "12351235"), ("major:p1234", 1, "54325432"), ("M:full", 0, "123512451245"), ("M:full", 1, "542154215321"),
                                   ("major:heldOctaves", 0, "12515151515151515125151515"), ("major:heldOctaves", 1, "52151515151515151521515151")] {
        let drill = Drill(group)!, own = drill.fingers(staff, drill.hands(in: MusicKey(rawValue: 7))[staff]).joined().prefix(usual.count).map(String.init).joined()
        say(own == usual, "\(drill.name) in C, \(staff == 0 ? "right" : "left") hand: \(own), usual \(usual)")
    }
    for own in Pattern.ready { for staff in 0...1 {
        let drill = Drill("major:\(own.id)")!, line = drill.hands(in: MusicKey(rawValue: 7))[staff], all = drill.fingers(staff, line).map(\.first), size = own.up.count
        // Over more than five notes the hand moves: no fingers.
        if all.isEmpty { say(Set(own.up).count > 5, "\(own.name) has no fingers"); continue }
        let ok = all.prefix(size) == all[size..<2 * size] && zip(zip(all, all.dropFirst()), zip(line, line.dropFirst())).prefix(size - 1).allSatisfy { fingers, notes in
            guard let a = fingers.0, let b = fingers.1 else { return true }
            return a == b ? notes.0[0] == notes.1[0] : (b > a) == ((notes.1[0].key > notes.0[0].key) == (staff == 0))
        }
        if !ok { say(false, "\(own.name), \(staff == 0 ? "right" : "left") hand: \(all.prefix(size).map { $0 ?? 0 })") }
    } }
    // Locked hands: a sixth chord or a diminished one under each note, which the left hand has an octave lower.
    for group in ["sixthDiminished:locked", "minorSixthDiminished:locked"] {
        let drill = Drill(group)!
        for key in drill.keys {
            let hands = drill.hands(in: key), tonic = Drill.pitch(of: Drill.tonic(key.sharps, drill.source)), sixth = drill.source.isMinor ? [0, 3, 7, 9] : [0, 4, 7, 9]
            let ok = zip(hands[0], hands[1]).allSatisfy { chord, low in
                let keys = chord.map(\.key), own = Set(keys.map { ($0 - tonic + 120) % 12 })
                return keys.count == 4 && keys == keys.sorted() && keys[3] - keys[0] < 12 && low.map(\.key) == [keys[3] - 12] && (own == Set(sixth) || own == [2, 5, 8, 11])
            }
            say(ok && hands[0].count == hands[1].count && hands[0].count == 33, "\(drill.title(in: key))\(ok ? "" : ": \(hands[0].prefix(3))")")
        }
    }
    // No finger twice in a row.
    for material in Material.all where material.group != .changes {
        let drill = Drill("\(material.id):run")!
        for key in drill.keys { for staff in 0...1 {
            let line = drill.hands(in: key)[staff], own = drill.fingers(staff, line).map { $0[0] }
            let twice = zip(own, own.dropFirst()).contains { $0 == $1 }
            if twice { say(false, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: the same finger twice \(own)") }
        } }
    }
}

@MainActor func check(_ part: Int, _ parts: Int) {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String: [String]] = [:], count = 0, number = 0, slowest = 0.0, total = 0.0
    func expect(_ name: String, _ ok: Bool, _ what: String) { if !ok { bad[name, default: []].append(what) } }
    let motions: [(Int, Drill.Motion)] = [(2, .octave), (0, .octave), (1, .octave), (2, .third), (2, .sixth), (2, .contrary), (2, .crossed), (2, .chord), (2, .cadence), (2, .behind)]
    for material in Material.all { for form in Drill.forms(material) { for (hands, motion) in form.isBass || form == .reach ? Array(motions.prefix(3)) : motions {
        for (octaves, figure) in form.isBass ? [(1, 2), (1, 4)] : [(1, 1), (2, 2), (2, 3), (2, 4), (4, 4), (1, 5), (3, 6), (2, 7), (4, 8), (1, 9)] {
            number += 1
            guard number % parts == part else { continue }
            var drill = Drill(material: material.id, form: form, hands: hands, motion: motion, octaves: octaves, start: form.isBass ? 0 : number / 5 % 3, figure: figure, touch: Drill.Touch.allCases[number % 5], accent: number % 5 == 0 ? 3 : 0)
            // The rest of the settings goes round at its own pace.
            let round = number / parts
            (drill.lengths, drill.repeats, drill.loudness) = (Drill.Lengths.allCases[round / 2 % Drill.Lengths.allCases.count], [1, 1, 2, 1, 3, 4][round % 6], Drill.Loudness.allCases[round / 3 % Drill.Loudness.allCases.count])
            (drill.leftTouch, drill.order, drill.pattern) = (round % 7 == 0 ? .staccato : nil, round % 24, Pattern.ready[round % Pattern.ready.count].id)
            drill.turned = round % 2 == 1
            (drill.leap, drill.seed) = (Leap.ready[round % Leap.ready.count], number)
            if form == .reach, drill.leap.kind.isFind { (drill.figure, drill.lengths) = (1, .even) }
            let key = drill.keys[number / parts % 15]
            drill = drill.fitted(in: key)
            let name = "\(drill.id) in \(key.name)", piece: Piece, began = ProcessInfo.processInfo.systemUptime
            do { piece = try drill.piece(in: key, engraver, fingers: Technique.Fingers.allCases[number % 3]) } catch { expect("engraved", false, "\(name) \(error)"); continue }
            let took = ProcessInfo.processInfo.systemUptime - began
            (slowest, total, count) = (max(slowest, took), total + took, count + 1)
            let lines = drill.hands(in: key), lengths = drill.lengths(in: key), thumbs = drill.thumbs(in: key)
            for staff in 0...1 {
                let written = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 }, by: \.start).sorted { $0.key < $1.key }
                // What is held begins with the first note of each bar; of octaves it is among the notes of that.
                let every = Drill.starts(lengths[staff]), played = lines[staff].indices.filter { !lines[staff][$0].isEmpty }, starts = played.map { every[$0] }, asked = played.map { index in (lines[staff][index] + (form == .held && every[index] % 1920 == 0 && every[index] / 1920 < thumbs[staff].count ? [thumbs[staff][every[index] / 1920]] : [])).map(\.key).sorted() }
                expect("the keys", written.map { $0.value.map(\.key).sorted() } == asked, "\(name) staff \(staff) \(written.map { $0.value.map(\.key).sorted() }.prefix(12)) \(asked.prefix(12))")
                expect("the times", written.map(\.key) == starts, "\(name) staff \(staff) \(written.map(\.key).prefix(20)) \(starts.prefix(20))")
                expect("no key twice at once", asked.allSatisfy { Set($0).count == $0.count }, name)
            }
            expect("the loudness", form.isPedalled || ([.free, .top, .bottom].contains(drill.loudness) || hands < 2 && [.right, .left].contains(drill.loudness)) == piece.signs.isEmpty, "\(name) \(piece.signs.count)")
            if drill.touch == .legato, hands != 1, !lines[0].isEmpty {
                let open = Set(piece.notes.filter { $0.staff == 0 && $0.key > 0 && $0.touch == .legato }.map(\.start)).count
                expect("legato on every line", open >= lines[0].filter { !$0.isEmpty }.count - 1, "\(name) \(open) of \(lines[0].count)")
            }
            expect("on the keyboard", lines.joined().joined().allSatisfy { (21...108).contains($0.key) }, name)
            let passage = Passage(piece, Settings(), tempo: 60, hand: hands < 2 ? hands : nil, extract: (drill.id, "", 1))
            passage.schedule(start: 1000, tick: passage.pace)
            let staccato = Set(piece.notes.filter { $0.touch == .staccato }.map { [$0.key, $0.start] })
            perform(passage, score(passage).map { press in
                staccato.contains([press.key, Int(((press.on - 1000) / passage.tick).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
            expect("played exactly: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count > 0 && passage.extras.isEmpty, "\(name) \(passage.score) \(passage.extras.count)")
            let even = passage.evenness()
            expect("played exactly: even", even.time.map { $0 < 2 } ?? true && even.hands.map { $0 < 2 } ?? true, "\(name) \(even)")
        }
    } } }
    say(bad.isEmpty, "\(count) exercises; \(Int(1000 * total / Double(max(1, count)))) ms each, the slowest \(Int(1000 * slowest)) ms")
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(ProcessInfo.processInfo.environment["ALL"] == nil ? 4 : 999))") }
}

/// The left hand's patterns: notes of the chords, and what leads to the next root a half step below it.
@MainActor func basses() {
    var bad: [String] = []
    // Those for the pedal are in `pedal`.
    for material in Material.all where material.group == .changes { for form in Drill.forms(material) where !form.isPedalled { for key in Drill("\(material.id):\(form.short)")!.keys {
        let drill = Drill("\(material.id):\(form.short)")!, both = drill.bass(in: key), changes = Changes.named[material.id]!, tonic = Drill.pitch(of: Drill.tonic(key.sharps, material))
        let major = [0, 2, 4, 5, 7, 9, 11], size = both[1].count / changes.chords.count
        for (index, chord) in changes.chords.enumerated() {
            let root = tonic + major[chord.root.step] + chord.root.alter, tones = Set(chord.tones.map { (root + major[$0.step] + $0.alter + 24) % 12 })
            let left = both[1][index * size..<(index + 1) * size].flatMap { $0.tones.map(\.key) }, right = both[0][index].tones.map(\.key)
            let own = form == .walking ? Array(left.prefix(3)) : left
            if form != .boogie, !own.allSatisfy({ tones.contains($0 % 12) }) { bad.append("\(drill.title(in: key)) bar \(index + 1): \(left)") }
            if !right.allSatisfy({ tones.contains($0 % 12) }) || !right.contains(where: { $0 % 12 == (root + 24) % 12 }) { bad.append("\(drill.title(in: key)) chord \(index + 1): \(right)") }
            if form != .alberti, left[0] % 12 != (root + 24) % 12, !(form == .waltz && index % 2 == 1) { bad.append("\(drill.title(in: key)) bar \(index + 1) begins on \(left[0])") }
            // Up to E6: the right hand lies an octave higher where the left one comes up to it.
            if left.min()! < 28 || left.max()! > 67 || right.min()! < 57 || right.max()! > 88 { bad.append("\(drill.title(in: key)) bar \(index + 1) lies at \(left.min()!) to \(left.max()!), \(right)") }
            if form == .walking {
                let next = index + 1 < changes.chords.count ? both[1][(index + 1) * size].tones[0].key : both[1].last!.tones[0].key
                if (next - left[3] + 24) % 12 != 1 { bad.append("\(drill.title(in: key)) bar \(index + 1): \(left), then \(next)") }
            }
        }
    } } }
    say(bad.isEmpty, "left-hand patterns \(bad.count) \(bad.prefix(6))")
    // However many notes to a beat are set: under each chord the left hand's notes last as long as the chord.
    var apart: [String] = [], count = 0
    for material in Material.all where material.group == .changes { for form in Drill.forms(material) where !form.isPedalled { for figure in 1...9 {
        var drill = Drill("\(material.id):\(form.short)")!; drill.figure = figure
        let both = drill.bass(in: drill.keys[7]), length = { (hand: [Drill.Strike]) in hand.map { $0.length.ticks }.reduce(0, +) }
        var starts: [[Double]] = both.map { hand in hand.reduce(into: [0]) { $0.append($0.last! + $1.length.ticks) } }
        starts[1] = starts[1].map { $0.rounded() }
        count += 1
        if abs(length(both[0]) - length(both[1])) > 1 { apart.append("\(material.id) \(form.rawValue) \(figure): \(length(both[0])) and \(length(both[1]))") }
        if let lost = starts[0].first(where: { !starts[1].contains($0.rounded()) }) { apart.append("\(material.id) \(form.rawValue) \(figure): no left hand at \(lost)") }
    } } }
    say(apart.isEmpty, "left-hand patterns with 1 to 9 notes to a beat, both hands of one length: \(count), apart \(apart.count) \(apart.prefix(4))")
}

/// Played unevenly by known amounts, the numbers under the sheet music come out.
@MainActor func evenness() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var drill = Drill("major:run")!; drill.octaves = 4; drill.figure = 4
    let passage = Passage(try! drill.piece(in: MusicKey(rawValue: 7), engraver), Settings(), tempo: 60, extract: ("", "", 1))
    passage.schedule(start: 1000, tick: passage.pace)
    // The left hand 20 ms after the right one, both 15 ms to and fro, every other note 10 louder.
    for (index, press) in score(passage).enumerated() {
        let beat = index / 2, left = index % 2 == 0, late = (left ? 0.02 : 0) + (beat % 2 == 0 ? 0.015 : -0.015)
        passage.advance(to: press.on + late)
        if let match = passage.match(press.key, at: press.on + late) { passage.press(match.due, late: match.late, velocity: beat % 2 == 0 ? 60 : 70) }
    }
    let even = passage.evenness()
    say(abs(even.time! - 21) < 2 && abs(even.hands! - 20) < 2 && abs(even.loudness! - 7) < 1, "15 ms to and fro, the hands 20 ms apart, 10 louder and softer: \(even)")
}

/// Every loudness that the app asks for: its signs are read back as they are meant; who plays it so is right and clean, who plays all the
/// same or changes too little is not.
@MainActor func loudness() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0, even = 0
    for shade in Shades.all where !shade.shape.isVoice { for (group, figure, octaves) in [("major:run", 4, 2), ("major:run", 2, 2), ("M:solid", 1, 2), ("major:h1", 4, 1), ("chromatic:thirds", 2, 1)] {
        var drill = Drill(group)!; (drill.figure, drill.octaves, drill.shade) = (figure, octaves, shade)
        let piece = try! drill.piece(in: MusicKey(rawValue: 7), engraver), last = piece.notes.filter { $0.key > 0 }.map(\.start).max()!
        guard shade.fits(piece.ticks, notesPerBeat: Double(figure), hands: 2, chords: piece.hasChords) else { continue }
        count += 1
        if ![.right, .left].contains(shade.shape) {
            let read = AppPart.Expression.stretches(piece.signs, piece.ticks), meant = shade.stretches(piece.ticks, last: last, bar: piece.bar)
            if read != meant { bad.append("\(drill.name) \(shade.name): read as \(read.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" }), meant \(meant.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" })") }
        }
        let asked = AppPart.Expression.asked(piece.signs, ticks: piece.ticks)
        func play(_ part: Double) -> (Passage, AppPart.Expression.Result) {
            let passage = Passage(piece, counted, tempo: 100, extract: ("", "", 1), strict: Strict(), shade: shade)
            passage.schedule(start: 1000, tick: passage.pace)
            let levels = piece.notes.filter { $0.key > 0 }.compactMap { asked($0.staff, $0.start) }, middle = (levels.min()! + levels.max()!) / 2
            for press in score(passage) {
                passage.advance(to: press.on)
                let note = piece.notes.first { $0.key == press.key && abs(Double($0.start) * passage.pace + 1000 - press.on) < 0.01 }!
                let level = middle + part * (asked(note.staff, note.start)! - middle)
                if let match = passage.match(press.key, at: press.on) { passage.press(match.due, late: match.late, velocity: Int(level.rounded()) + (part == 1 ? Int.random(in: -2...2) : 0)); passage.release(match.due, at: press.off) }
            }
            passage.advance(to: passage.end + 1)
            passage.judge()
            _ = passage.express(touch: 0)
            return (passage, passage.loudness)
        }
        let (right, result) = play(1), flat = play(0).1, small = play(0.3).1
        if result.right != result.count || result.count == 0 { bad.append("\(drill.name) \(shade.name): as asked \(result.text)") }
        if !right.isClean { bad.append("\(drill.name) \(shade.name): as asked, not clean: \(right.score) \(right.evenly?.problems ?? [])") }
        guard shade.shape != .level else { continue }
        even += 1
        if flat.right == flat.count { bad.append("\(drill.name) \(shade.name): all the same passes") }
        // A change of one level is hardly smaller than the least that is heard.
        if shade.high - shade.low > 1, ![.right, .left].contains(shade.shape), small.right == small.count { bad.append("\(drill.name) \(shade.name): a third of the change passes") }
    } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "\(Shades.all.count) ways of shading in \(count) exercises, \(even) of them also played all the same: \(bad.count) wrong")
    // The next one: in order, a few at a time, what went wrong first, what went well after some days.
    let shades = Shades(isKept: false)
    var day = 0, seen: [String] = [], wrong = 0
    shades.today = { day }
    for _ in 0..<120 { for _ in 0..<8 {
        let next = shades.next { _ in true }!
        if seen.last == next.id { wrong += 1 }
        seen.append(next.id)
        shades.played(next, right: Double.random(in: 0..<1) < 0.85 ? 1 : 0, of: 1)
    }; day += 1 }
    let counts = Dictionary(grouping: seen) { $0 }.mapValues(\.count)
    say(wrong == 0 && Set(seen).count == Shades.all.count && Set(seen.prefix(8)).count >= 3, "eight a day for 120 days: all \(Set(seen).count) come, \(counts.values.min()!) to \(counts.values.max()!) times, none twice in a row; on the first day \(Set(seen.prefix(8)).count)")
}

/// The exercises with given fingers, each in every key it has, for each hand and both: engraved, no finger twice in a row, only those given.
@MainActor func given() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0, names: Set<String> = []
    for source in ["major", "harmonic"] { for own in Drill.fingered {
        guard let drill = Drill("\(source):\(own.id)") else { bad.append("no \(source):\(own.id)"); continue }
        if drill.group != "\(source):\(own.id)" { bad.append("\(own.id) is named \(drill.group)") }
        names.insert(drill.name)
        if !Drill.versions("\(source):\(own.form.short)").contains(drill.group) { bad.append("\(own.id) does not come by itself") }
        for hands in 0...2 { for key in drill.keys {
            var drill = drill; drill.hands = hands
            drill = drill.fitted(in: key); count += 1
            guard let piece = try? drill.piece(in: key, engraver, fingers: .all) else { bad.append("\(own.id) in \(key.name) not engraved"); continue }
            let sounding = piece.notes.filter { $0.key > 0 }
            if sounding.isEmpty { bad.append("\(own.id) in \(key.name) is empty") }
            for (staff, line) in drill.hands(in: key).enumerated() where !line.isEmpty && own.form != .held {
                let all = drill.fingers(staff, line).flatMap { $0 }
                if all.count != line.count || !Set(all).isSubset(of: Set(own.given.compactMap(\.wholeNumberValue))) { bad.append("\(own.id) in \(key.name), staff \(staff): fingers \(all.prefix(10))") }
                if let at = all.indices.dropFirst().first(where: { all[$0] == all[$0 - 1] }) { bad.append("\(own.id) in \(key.name), staff \(staff): finger \(all[at]) twice at \(at) of \(all.count)") }
            }
            if own.form == .held {
                // One key stays down through each bar while the others move, none of them on it.
                for staff in 0...1 where hands == 2 || hands == staff {
                    let notes = sounding.filter { $0.staff == staff }, long = notes.filter { $0.end - $0.start >= 1440 }
                    if long.isEmpty || long.contains(where: { held in notes.contains { $0.key == held.key && $0.start > held.start && $0.start < held.end } }) { bad.append("\(own.id) in \(key.name), staff \(staff): \(long.count) held") }
                }
            }
            if hands == 2, Dictionary(grouping: sounding, by: \.start).values.contains(where: { Set($0.map(\.key)).count < $0.count }) { bad.append("\(own.id) in \(key.name): one key for both hands") }
        } }
    } }
    say(names.count == 2 * Drill.fingered.count, "each has a name of its own: \(names.sorted().prefix(4))")
    say(bad.isEmpty, "\(count) exercises with given fingers, wrong \(bad.count) \(bad.prefix(8))")
}

/// Octaves over held notes, in every key, for each hand and both, from slow to fast: a note inside them lasts the whole bar. Who holds it is right and
/// clean, with octaves as short as a wrist makes them; let go in the middle of the bar it alone is yellow, and the exercise is not clean; left out it alone is red.
@MainActor func heldOctaves() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for group in ["major:heldOctaves", "harmonic:heldOctaves"] { for key in Drill(group)!.keys { for hands in 0...2 { for figure in [1, 2, 4] {
        var drill = Drill(group)!; (drill.hands, drill.figure) = (hands, figure)
        drill = drill.fitted(in: key)
        let name = "\(drill.title(in: key)), hands \(hands), \(figure) to a beat", piece = try! drill.piece(in: key, engraver, fingers: .all), last = piece.ticks - piece.bar
        let notes = piece.notes.indices.filter { piece.notes[$0].key > 0 }, held = notes.filter { piece.notes[$0].start < last && piece.notes[$0].end - piece.notes[$0].start == piece.bar }
        for staff in 0...1 where hands == 2 || hands == staff { for bar in stride(from: 0, through: last, by: piece.bar) {
            let own = notes.map { piece.notes[$0] }.filter { $0.staff == staff && $0.start >= bar && $0.start < bar + piece.bar }, inner = own.filter { $0.end - $0.start == piece.bar }.map(\.key), moments = Dictionary(grouping: own.filter { $0.end - $0.start < piece.bar }, by: \.start)
            if bar == last { if own.count != 3 || !moments.isEmpty { bad.append("\(name), staff \(staff): it ends with \(own.map(\.key))") }; continue }
            if inner.count != 1 || moments.count != 4 * figure || !moments.values.allSatisfy({ $0.count == 2 && abs($0[0].key - $0[1].key) == 12 && inner.allSatisfy(($0.map(\.key).min()! + 1..<$0.map(\.key).max()!).contains) }) { bad.append("\(name), staff \(staff), bar \(bar / piece.bar + 1): \(inner) held, \(moments.count) octaves") }
        } }
        /// `octave`, `inner`: the part of its length for which each is held; an inner one is left out with nothing.
        func play(_ tempo: Int, octave: Double = 1, inner: Double = 1) -> (marks: [Int], passage: Passage) {
            let passage = Passage(piece, Settings(), tempo: tempo, hand: hands < 2 ? hands : nil, extract: (drill.id, "", 1), strict: Strict(), isByHand: true)
            passage.schedule(start: 1000, tick: passage.pace)
            let long = Set(held.map { [piece.notes[$0].key, piece.notes[$0].start] })
            let presses = score(passage).compactMap { press -> Press? in
                let start = Int(((press.on - 1000) / passage.pace).rounded()), isInner = long.contains([press.key, start])
                return isInner && inner == 0 ? nil : Press(key: press.key, on: press.on, off: press.on + (press.off - press.on) * (isInner ? inner : start < last ? octave : 1))
            }
            // Without the notes that have no mark: the rests of a hand that does not play.
            var marks = perform(passage, presses)
            marks.remove(at: 3)
            passage.judge()
            return (marks, passage)
        }
        for tempo in [30, 45, 60, 90, 120] {
            count += 1
            for octave in [1, 0.6] { let own = play(tempo, octave: octave); if own.marks != [notes.count, 0, 0, 0] || !own.passage.isClean { bad.append("\(name) at \(tempo), octaves held \(octave): \(own.marks) of \(notes.count), \(own.passage.evenly?.problems ?? [])") } }
            for part in [0.25, 0.5, 0.7] { let own = play(tempo, octave: 0.6, inner: part); if own.marks != [notes.count - held.count, held.count, 0, 0] || !held.allSatisfy({ own.passage.marks[$0] == .off }) || own.passage.isClean { bad.append("\(name) at \(tempo), let go after \(part): \(own.marks), \(held.count) held") } }
            let without = play(tempo, inner: 0)
            if without.marks != [notes.count - held.count, 0, held.count, 0] || !held.allSatisfy({ without.passage.marks[$0] == .wrong }) { bad.append("\(name) at \(tempo), without it: \(without.marks), \(held.count) held") }
        }
    } } } }
    say(bad.isEmpty, "octaves over held notes, \(count) times in all keys at 30 to 120: wrong \(bad.count) \(bad.prefix(8))")
}

/// Over chord changes the pedal is asked for with each chord. Who changes it a moment after the new keys is right and clean in every key; too early, too
/// late, held throughout, left out for one chord, or never used is not.
@MainActor func pedal() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for material in Material.all where material.group == .changes { for form in [Drill.Form.joined, .spread, .sunk] { for variation in [nil, "staccato"] {
        let group = "\(material.id):\(form.short)"
        for key in Drill(group)!.keys {
            let drill = Drill(group, speed: 60, hand: nil, variation: variation).fitted(in: key), piece = try! drill.piece(in: key, engraver, fingers: .all), chords = Changes.named[material.id]!.chords.count
            count += 1
            let name = "\(drill.title(in: key))\(variation.map { ", " + $0 } ?? "")", downs = piece.signs.filter { $0.kind == .down }.map(\.start), ups = piece.signs.filter { $0.kind == .up }.map(\.start)
            let step = form == .joined ? 960 : 1920, all = (0...(form == .joined ? 2 * chords : chords)).map { $0 * step }
            if downs != all || ups != Array(all.dropFirst()) + [all.last! + 960] { bad.append("\(name): pedal down at \(downs.prefix(5)), up at \(ups.prefix(5))") }
            // In each hand's own room, and every chord whole in the pedal.
            for (_, own) in Dictionary(grouping: piece.notes.filter { $0.key > 0 }, by: \.start) where Set(own.map(\.key)).count != own.count { bad.append("\(name): one key for both hands"); break }
            let right = played(piece, first: true) { _ in 0.1 }
            if !right.isClean { bad.append("\(name): as asked, not clean: \(right.score) \(right.expressed.text) \(right.evenly?.problems ?? [])") }
            guard key.sharps == 0, variation == nil else { continue }
            for (what, own) in [("0.2 s too early", played(piece, first: true) { _ in -0.2 }), ("0.45 s late", played(piece, first: true) { _ in 0.45 }), ("one change left out", played(piece, first: true) { $0 == 1 ? nil : 0.1 }),
                                ("held throughout", played(piece, first: true) { _ in nil }), ("no pedal", played(piece, first: false) { _ in nil })] where own.isClean { bad.append("\(name): \(what) is clean, \(own.expressed)") }
        }
    } } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "the pedal over chord changes, \(count) exercises in all keys, right only when it changes with the chord: \(bad.count) wrong")
}

/// With a loudness that counts, as it can be chosen.
@MainActor private var counted: Settings { var settings = Settings(); settings.options.dynamics = .counted; return settings }

/// The piece exactly in time, the pedal by its signs so many seconds after each; `first`: it is down from the first chord on.
@MainActor private func played(_ piece: Piece, first: Bool, _ lag: (Int) -> Double?) -> Passage {
    var settings = Settings()
    settings.options.pedal = .counted
    let passage = Passage(piece, settings, tempo: 60, extract: ("", "", 1), strict: Strict()), ups = piece.signs.filter { $0.kind == .up }.map(\.start)
    passage.schedule(start: 1000, tick: passage.pace)
    if first { passage.keep(pedal: true, at: 1000.1) }
    for (place, tick) in ups.enumerated() {
        guard let lag = lag(place) else { continue }
        let time = 1000 + Double(tick) * passage.pace
        passage.keep(pedal: false, at: time + (place == ups.count - 1 ? 0 : lag))
        if place < ups.count - 1 { passage.keep(pedal: true, at: time + lag + 0.15) }
    }
    for press in score(passage) {
        passage.advance(to: press.on)
        if let match = passage.match(press.key, at: press.on) { passage.press(match.due, late: match.late, velocity: 60); passage.release(match.due, at: press.off) }
    }
    passage.advance(to: passage.end + 1)
    passage.judge()
    _ = passage.express(touch: 0)
    return passage
}

/// One voice of the chords in each hand louder: right only for the voice that is asked for.
@MainActor func voices() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for shape in [Drill.Loudness.top, .bottom] { for group in ["M:solid", "m7:solid", "M:full", "major:octaves", "major:thirds", "M:outer", "cadence:joined", "major:run", "M:broken"] {
        var drill = Drill(group, speed: 60, hand: nil, variation: nil)
        let shade = Shade(shape: shape)
        drill.shade = shade
        let piece = try! drill.piece(in: MusicKey(rawValue: 7), engraver), fits = shade.fits(piece.ticks, notesPerBeat: 1, hands: 2, chords: piece.hasChords)
        if fits == ["major:run", "M:broken"].contains(group) { bad.append("\(drill.name): \(fits ? "asked for without chords" : "not asked for")") }
        guard fits else { continue }
        count += 1
        func play(_ more: (_ isTop: Bool, _ isBottom: Bool) -> Int) -> Passage {
            var strict = Strict(); strict.hands = Strict.lead
            let passage = Passage(piece, counted, tempo: 60, extract: ("", "", 1), strict: strict, shade: shade)
            passage.schedule(start: 1000, tick: passage.pace)
            let all = Dictionary(grouping: piece.notes.filter { $0.key > 0 }, by: { "\($0.staff) \($0.start)" }).mapValues { $0.map(\.key) }
            for press in score(passage) {
                passage.advance(to: press.on)
                let note = piece.notes.first { $0.key == press.key && abs(Double($0.start) * passage.pace + 1000 - press.on) < 0.01 }!, own = all["\(note.staff) \(note.start)"]!
                if let match = passage.match(press.key, at: press.on) {
                    passage.press(match.due, late: match.late, velocity: 55 + more(note.key == own.max(), note.key == own.min()) + Int.random(in: -2...2)); passage.release(match.due, at: press.off)
                }
            }
            passage.advance(to: passage.end + 1)
            passage.judge()
            _ = passage.express(touch: 0)
            return passage
        }
        let isTop = shape == .top, right = play { top, bottom in (isTop ? top : bottom) ? 16 : 0 }
        if !right.isClean { bad.append("\(drill.name) \(shade.name): as asked, not clean: \(right.expressed.text) \(right.evenly?.problems ?? [])") }
        for (what, own) in [("all the same", play { _, _ in 0 }), ("the other voice", play { top, bottom in (isTop ? bottom : top) ? 16 : 0 }), ("5 more", play { top, bottom in (isTop ? top : bottom) ? 5 : 0 })] where own.isClean {
            bad.append("\(drill.name) \(shade.name): \(what) is clean, \(own.expressed.text)")
        }
    } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "the highest or the lowest note of each chord louder, \(count) exercises: \(bad.count) wrong")
}

/// What an exercise trains is found in it, so a passage like it leads there.
@MainActor func found() {
    for (group, repeats, name) in [("major:run", 1, "Scale run"), ("major:run", 4, "Repeated notes"), ("M:run", 1, "Arpeggio"), ("M:solid", 1, "Block chords"), ("major:octaves", 1, "Octaves"), ("major:brokenOctaves", 1, "Broken octaves"), ("major:heldOctaves", 1, "Octaves with held notes inside"), ("chromatic:run", 1, "Chromatic run"),
                                   ("major:thirds", 1, "Thirds in one hand"), ("major:sixths", 1, "Sixths in one hand"), ("major:trills", 1, "Trill"), ("major:doubleTrills", 1, "Trill in thirds"), ("M:tremolo", 1, "Tremolo"), ("major:leaps", 1, "Leaps"),
                                   ("cadence:alberti", 1, "Alberti bass"), ("cadence:tenths", 1, "Broken tenths")] {
        var drill = Drill(group)!; (drill.figure, drill.repeats, drill.octaves) = (group == "major:octaves" || group == "M:solid" ? 1 : 4, repeats, 2)
        let all = [0, 5, 10, 14, 20, 29].map { key -> [String] in
            let key = MusicKey(rawValue: key)
            guard drill.keys.contains(where: { $0.sharps == key.sharps }) else { return [name] }
            let sheet = drill.sheet(in: drill.keys.first { $0.sharps == key.sharps }!)
            return sheet.finds(0..<sheet.bars.count).map(\.name)
        }
        say(all.allSatisfy { $0.contains(name) }, "\(drill.name)\(repeats > 1 ? ", each \(repeats) times" : ""): \(all[0])")
    }
}

/// The notes around one of an exercise, three times, with the fingers that they have in the whole.
@MainActor func cuts() throws {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var count = 0, wrong: [String] = [], without: Set<String> = []
    for group in ["major:run", "harmonic:run", "M:run", "7:run", "M:solid", "m:broken", "major:octaves", "major:brokenOctaves", "major:thirds", "major:sixths", "major:leaps", "major:h1", "M:tremolo", "major:trills", "major:held", "major:heldOctaves", "cadence:alberti"] {
        for (key, speed) in [(0, 60.0), (3, 120), (7, 200), (12, 330), (14, 600)] {
            var drill = Drill(group, speed: speed, hand: key == 3 ? 0 : nil, variation: nil)
            let own = drill.keys[key], whole = drill.hands(in: own), lengths = drill.lengths(in: own)
            guard let cut = drill.around(whole.map(\.count).max()! / 2, in: own) else { without.insert(group); continue }
            let numbers = (0...1).map { staff in Dictionary(uniqueKeysWithValues: drill.numbers(staff, whole[staff], .all)) }
            drill.cut = cut
            let piece = try drill.piece(in: own, engraver, fingers: .all)
            for staff in 0...1 where !whole[staff].isEmpty {
                let starts = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }.map { $0.value.map(\.key).sorted() }
                let wanted = whole[staff][cut].map { $0.map(\.key).sorted() }
                if starts != wanted + wanted + wanted { wrong.append("\(group) in \(own.name) staff \(staff): \(starts.count) of \(3 * wanted.count)") }
                let shown = piece.lines.flatMap(\.glyphs).filter { (0xED11...0xED15).contains($0.code) }.count, due = 3 * (0...1).flatMap { staff in cut.flatMap { numbers[staff][$0] ?? [] } }.count
                if shown != due { wrong.append("\(group) in \(own.name): \(shown) fingers of \(due)") }
            }
            let middle = drill.place(at: Drill.starts(lengths.max { $0.count < $1.count }!)[cut.lowerBound], whole[0].isEmpty ? 1 : 0, in: own)
            if middle != cut.lowerBound { wrong.append("\(group): place \(middle ?? -1) for \(cut.lowerBound)") }
            count += 1
        }
    }
    say(wrong.isEmpty && count > 40, "\(count) parts of exercises, three times each, with their fingers; none of \(without.sorted())\(wrong.isEmpty ? "" : ": \(wrong.prefix(6))")")
}

@MainActor func orders() {
    var own = Technique()
    own.materials = ["major", "dorian"]; own.forms = [.run, .solid]; own.times = 2
    say(own.list.count == 2 * 2 * 15 * 2, "two scales, two forms, 15 keys, twice each: \(own.list.count)")
    own.keys = [MusicKey(rawValue: 7), MusicKey(rawValue: 22)]
    say(own.list.count == 8 && Set(own.list.map { $0.drill.title(in: $0.key).prefix(2) }) == ["C ", "A "], "C and Am alone: \(own.list.map { $0.drill.title(in: $0.key) })")
    say(Technique().items.count == Set(Technique().items).count, "\(Technique().items.count) items of the automatic mode, none twice")
    for material in Material.all {
        let drill = Drill("\(material.id):run")!
        say(Technique.Order.allCases.allSatisfy { Set($0.sorted(drill.keys, material)).count == 15 } && drill.keys(for: MusicKey.major.union(MusicKey.minor)).count == 15, "\(drill.name): every order has all 15 signatures: \(Technique.Order.fourths.sorted(drill.keys, material).map { drill.title(in: $0).components(separatedBy: " ")[0] })")
    }
    say(Drill("dorian:run")!.keys(for: [MusicKey(rawValue: 25)]).map { Drill("dorian:run")!.title(in: $0) + " \($0.sharps)" } == ["F♯ Dorian scale 4"], "F♯m chosen: F♯ Dorian with four sharps")
}

/// Both hands in every exercise and key: none has to go to a key that the other one holds, strikes as well or has just left.
@MainActor func apart(_ part: Int, _ parts: Int) {
    typealias Slot = (keys: Set<Int>, start: Double, end: Double)
    func meeting(_ hands: [[Slot]]) -> (Double, Set<Int>)? {
        var first = 0
        for own in hands[0] {
            while first < hands[1].count, hands[1][first].end < own.start - 1 { first += 1 }
            for other in hands[1][first...].prefix(while: { $0.start < own.end + 1 }) where other.end > own.start - 1 && !own.keys.isDisjoint(with: other.keys) { return (own.start, own.keys.intersection(other.keys)) }
        }
        return nil
    }
    var bad: [String: (count: Int, first: String)] = [:], count = 0, outside = 0, number = 0
    for material in Material.all { for form in Drill.forms(material) { for motion in form.isBass || form == .reach ? [Drill.Motion.octave] : Drill.Motion.allCases {
        for octaves in form.isBass || form == .reach ? [1] : [1, 2, 3, 4] { for figure in motion.isParallel ? [4] : [1, 2, 3, 4] {
            var drill = Drill(material: material.id, form: form, hands: 2, motion: motion, octaves: octaves, figure: figure)
            if drill.range < octaves { continue }
            for key in drill.keys {
                number += 1
                guard number % parts == part else { continue }
                (drill.start, drill.pattern, drill.order) = (form.isBass ? 0 : number / parts % 3, Pattern.ready[number / parts % Pattern.ready.count].id, number / parts % 24)
                (drill.leap, drill.seed, drill.holder) = (Leap.ready[number / parts % Leap.ready.count], number, 1 + number / parts % 5)
                let own = drill.fitted(in: key), lines = own.hands(in: key), lengths = own.lengths(in: key), thumbs = own.thumbs(in: key)
                var hands = (0...1).map { staff -> [Slot] in
                    var now = 0.0
                    return zip(lines[staff], lengths[staff]).map { tones, length in defer { now += length.ticks }; return (Set(tones.map(\.key)), now, now + length.ticks) }
                }
                for staff in 0...1 where !thumbs[staff].isEmpty { hands[staff] = (hands[staff] + thumbs[staff].enumerated().map { ([$1.key], 1920 * Double($0), 1920 * Double($0 + 1)) }).sorted { $0.start < $1.start } }
                count += 1
                if !hands.joined().allSatisfy({ $0.keys.allSatisfy((21...108).contains) }) { outside += 1 }
                if let (tick, keys) = meeting(hands) {
                    let name = "\(form.rawValue), \(motion.rawValue), \(own.octaves)"
                    bad[name] = ((bad[name]?.count ?? 0) + 1, bad[name]?.first ?? "\(own.id) in \(key.name) at \(Int(tick)): \(keys.sorted())")
                }
            }
        } }
    } } }
    say(outside == 0, "\(count) exercises for both hands on the keyboard, \(outside) beyond it")
    say(bad.isEmpty, "no hand goes to a key that the other one holds or has just left: \(bad.values.reduce(0) { $0 + $1.count }) do")
    for (name, own) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(own.count), as \(own.first)") }
}

/// The technical tests of the syllabus: each line on each level in every key. The notes are those of C major or C minor, which RuleTests/SyllabusTests.swift compares with the pages, moved as a whole.
@MainActor func syllabus(_ part: Int, _ parts: Int) {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String: [String]] = [:], count = 0, number = 0, notes = 0
    func expect(_ name: String, _ ok: Bool, _ what: @autoclosure () -> String) { if !ok { bad[name, default: []].append(what()) } }
    for line in Syllabus.Line.allCases { for key in Syllabus.keys where line.suits(key) {
        let first = MusicKey(rawValue: key.isMinor ? 19 : 7), models = line.targets(in: first)
        for (target, model) in zip(line.targets(in: key), models) {
            number += 1
            guard number % parts == part else { continue }
            let drill = target.drill, name = "\(line.rawValue), \(target.level.name), \(target.id) in \(key.name)", lines = drill.hands(in: key), lengths = drill.lengths(in: key), others = model.drill.hands(in: first), stretches = drill.stretches(in: key)
            count += 1
            expect("the exercise of C", target.id == model.id && drill == model.drill && target.tempo == model.tempo, name)
            // One interval for both hands, in keys and, where a scale has seven letters, in letters.
            let moved = (0...1).map { staff in zip(lines[staff], others[staff]).flatMap { own, other in zip(own, other).map { [$0.key - $1.key, drill.material == "chromatic" ? 0 : $0.step - $1.step] } } }
            expect("as many notes as in C", lines.map { $0.map(\.count) } == others.map { $0.map(\.count) } && lengths == model.drill.lengths(in: first), name)
            expect("moved as a whole", Set(moved.joined()).count == 1, "\(name) \(moved.map { Set($0) })")
            expect("on the keyboard", lines.joined().joined().allSatisfy { (21...108).contains($0.key) }, name)
            expect("nothing to be fitted", drill.fitted(in: key) == drill, "\(name) \(drill.fitted(in: key).id)")
            expect("no key twice at once", lines.joined().allSatisfy { Set($0.map(\.key)).count == $0.count }, name)
            for staff in 0...1 {
                expect("full bars", Int(lengths[staff].reduce(0) { $0 + $1.ticks }.rounded()) % 1920 == 0, "\(name) staff \(staff)")
            }
            let struck = (0...1).map { staff in zip(zip(lines[staff], Drill.starts(lengths[staff])), lengths[staff]).filter { !$0.0.0.isEmpty }.map { (tones: $0.0.0, start: $0.0.1, end: $0.0.1 + Int($0.1.ticks.rounded())) } }
            if target.isApart {
                expect("one hand at a time", struck[0].allSatisfy { own in !struck[1].contains { $0.start < own.end - 2 && $0.end > own.start + 2 } }, name)
            } else { expect("no key for both hands", !Drill.meet((0...1).map { staff in zip(lines[staff], lengths[staff]).map { ($0, $1) } }), name) }
            // Fingers: one for each note, outward from the thumb, none twice in a row on two keys, no thumb on a black key of a scale.
            for (part, own) in stretches.enumerated() { for (staff, hand) in own.hands.enumerated() {
                let place = "\(name), part \(part + 1), \(staff == 0 ? "right" : "left") hand", played = hand.tones.indices.filter { !hand.tones[$0].isEmpty }
                // The note value of the table, up to the last note, the chord of the pentascale or the chords at the end.
                let late = played.drop { abs(hand.lengths[$0].ticks - 480 / Double(drill.figure)) < 0.5 }.count, most = drill.exam!.close.map { [Drill.Exam.Close.fifth: 4, .fourth: 5, .cadential: 6, .long: 8][$0]! } ?? 2
                expect("the note value", late <= most && (played.isEmpty || late < played.count), "\(place) \(late) of \(played.count) others")
                expect("a finger for each note", hand.tones.map(\.count) == hand.fingers.map(\.count) && hand.fingers.joined().allSatisfy { (1...5).contains($0) }, "\(place) \(hand.fingers.prefix(12))")
                expect("fingers in the order of the keys", played.allSatisfy { index in
                    let own = zip(hand.tones[index].map(\.key), hand.fingers[index]).sorted { $0.0 < $1.0 }.map(\.1)
                    return zip(own, own.dropFirst()).allSatisfy { staff == 0 ? $0 < $1 : $0 > $1 }
                }, "\(place) \(played.map { hand.fingers[$0] }.prefix(8))")
                let single = played.prefix { hand.tones[$0].count == 1 }.map { (key: hand.tones[$0][0].key, finger: hand.fingers[$0][0]) }
                let twice = zip(single, single.dropFirst()).filter { $0.finger == $1.finger && $0.key != $1.key }
                expect("no finger twice in a row", twice.isEmpty, "\(place) \(twice.prefix(3))")
                if !drill.exam!.shape.isChord, ![.pentascale, .octaves, .brokenOctaves, .steps, .brokenSteps].contains(drill.exam!.shape) {
                    let black = single.filter { $0.finger == 1 && [1, 3, 6, 8, 10].contains($0.key % 12) }
                    expect("no thumb on a black key of a scale", black.isEmpty, "\(place) \(black.prefix(3))")
                }
            } }
            let piece: Piece
            do { piece = try drill.piece(in: key, engraver, fingers: Technique.Fingers.allCases[number / parts % 3]) } catch { expect("engraved", false, "\(name) \(error)"); continue }
            for staff in 0...1 {
                let written = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 }, by: \.start).sorted { $0.key < $1.key }
                expect("the keys", written.map { $0.value.map(\.key).sorted() } == struck[staff].map { $0.tones.map(\.key).sorted() }, "\(name) staff \(staff) \(written.map { $0.value.map(\.key).sorted() }.prefix(12))")
                expect("the times", written.count == struck[staff].count && zip(written, struck[staff]).allSatisfy { abs($0.key - $1.start) <= 1 }, "\(name) staff \(staff) \(written.map(\.key).prefix(20)) \(struck[staff].map(\.start).prefix(20))")
                notes += written.reduce(0) { $0 + $1.value.count }
            }
            let passage = Passage(piece, Settings(), tempo: target.tempo, hand: nil, extract: (drill.id, "", 1))
            passage.schedule(start: 1000, tick: passage.pace)
            let staccato = Set(piece.notes.filter { $0.touch == .staccato }.map { [$0.key, $0.start] })
            perform(passage, score(passage).map { press in
                staccato.contains([press.key, Int(((press.on - 1000) / passage.tick).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
            expect("played exactly: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count > 0 && passage.extras.isEmpty, "\(name) \(passage.score) \(passage.extras.count)")
        }
    } }
    say(bad.isEmpty, "technical tests: \(count) of \(number), \(notes) notes")
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(ProcessInfo.processInfo.environment["ALL"] == nil ? 4 : 999))") }
}

MainActor.assumeIsolated {
    if CommandLine.arguments[1] == "syllabus" { return syllabus(Int(CommandLine.arguments[2])!, Int(CommandLine.arguments[3])!) }
    if CommandLine.arguments[1] == "apart" { return apart(Int(CommandLine.arguments[2])!, Int(CommandLine.arguments[3])!) }
    let part = Int(CommandLine.arguments[1])!, parts = Int(CommandLine.arguments[2])!
    if part == 0 { fingers(); evenness(); orders(); basses(); loudness(); found(); try! cuts() }
    if part == 0 || parts == 0 { voices(); pedal(); given(); heldOctaves() }
    if parts > 0 { check(part, parts) }
}
