// Rhythm's exercises: every bar is full, all can be engraved, and played exactly each one is right.
//   tools/session/build.sh OUT tools/check-rhythm.swift; beside it a folder `data`, see Engraver.swift.
import Foundation
import os

var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }

@MainActor func go() {
    let engraver = Engraver.own
    let keys = (0..<30).map(MusicKey.init)
    var settings = Settings()
    (settings.timing, settings.judgeLength, settings.judgeRests) = (settings.rhythm.timing, false, false)

    // MARK: Lengths
    var wrong: [String] = []
    for beats in 1...4 { for count in 1...24 {
        let all = Rhythm.lengths(count, beats: beats), sum = all.reduce(0) { $0 + $1.ticks }
        if all.count != count || abs(sum - Double(480 * beats)) > 0.01 || Set(all.map { Int($0.ticks * 1000) }).count != 1 { wrong.append("\(count)/\(beats)") }
    } }
    expect("1 to 24 equal notes over 1 to 4 beats fill them \(wrong)", wrong.isEmpty)
    func written(_ count: Int, _ beats: Int) -> String { let l = Rhythm.lengths(count, beats: beats)[0]; return "\(l.type)\(l.dots > 0 ? "." : "") \(l.actual):\(l.normal)" }
    expect("as they are usually written", written(3, 1) == "8 3:2" && written(5, 1) == "16 5:4" && written(7, 1) == "16 7:4" && written(3, 2) == "4 3:2" && written(4, 3) == "8. 1:1" && written(6, 1) == "16 6:4" && written(6, 4) == "4 3:2" && written(22, 4) == "16 11:8")
    expect("3 against 2 falls B·RLR·, 4 against 3 B··RL·R·LR··", Ratio(right: 3, left: 2).grid == "B·RLR·" && Ratio(right: 4, left: 3).grid == "B··RL·R·LR··")

    // MARK: Exercises
    var failed: [String: Int] = [:], made = 0, notMain = 0, slowest = 0.0, empty = 0
    @MainActor func check(_ exercise: RhythmExercise, _ name: String, play: Bool) {
        made += 1
        let sheet = exercise.sheet
        for bar in sheet.bars.indices {
            if sheet.excess(bar) != 0 { failed["\(name): bar not full", default: 0] += 1 }
            if sheet.bars[bar].voices.allSatisfy({ $0.events.allSatisfy { $0.pitches.isEmpty } }) { empty += 1 }
        }
        do {
            let began = Date(), (_, piece) = try exercise.engraved(engraver)
            slowest = max(slowest, Date().timeIntervalSince(began))
            let ticks = sheet.bars.indices.reduce(0) { $0 + sheet.ticks(of: $1) }
            if exercise.piece == nil, piece.ticks != ticks { failed["\(name): \(piece.ticks) of \(ticks) ticks", default: 0] += 1 }
            guard play else { return }
            // Exactly in time, then every note 40 ms late with a second one of the other hand.
            for (late, right) in [(0.0, 1.0), (0.015, 1.0)] {
                var tapping = Passage.Tapping(split: exercise.on == .tap ? 60 : nil, share: 35)
                tapping.bends = exercise.bends
                let passage = Passage(piece, settings, tempo: sheet.tempo, hand: exercise.hand, extract: ("x", "Rhythm", 1), tapping: tapping)
                passage.schedule(start: 10, tick: passage.pace)
                let notes = piece.notes.filter { $0.key > 0 && $0.end > $0.start && (exercise.hand == nil || $0.staff == exercise.hand) }
                for moment in Dictionary(grouping: notes, by: \.start).sorted(by: { $0.key < $1.key }) {
                    let time = 10 + passage.sounds(moment.key) * passage.pace + late
                    passage.advance(to: time)
                    // In a real piece both hands may have the same key.
                    var struck: Set<Int> = []
                    for note in moment.value where exercise.piece == nil || struck.insert(note.key).inserted {
                        let key = passage.own(exercise.on == .tap ? note.staff == 0 ? 77 : 41 : note.key, at: time)
                        if let match = passage.match(key, at: time) { passage.press(match.due, late: match.late) } else { passage.pressWrong(key, at: time) }
                    }
                }
                passage.advance(to: 1000)
                let score = passage.score
                if abs(score.points / Double(max(1, score.count)) - right) > 0.001 { failed["\(name): played \(Int(late * 1000)) ms late \(score.points) of \(score.count)", default: 0] += 1 }
            }
        } catch { failed["\(name): \(error)", default: 0] += 1 }
    }
    for skill in Skill.all {
        for hands in Rhythm.Hands.allCases {
            for round in 0..<10 {
                let others = round % 2 == 0 ? [] : Skill.all.filter { $0.level <= skill.level }, on = Rhythm.On.allCases[round % 5]
                let exercise = Rhythm.exercise(skill, with: others, in: skill.metres, bars: round == 5 ? 7 : 4, hands, on: on, key: keys.randomElement()!, tempo: 60, seed: round)
                check(exercise, skill.id, play: true)
                let own = Set(skill.figures.flatMap(\.signs).map(\.length)), has = exercise.sheet.bars.contains { $0.voices.contains { $0.events.contains { own.contains($0.length) } } }
                if skill.bars.isEmpty, !has { notMain += 1 }
            }
        }
    }
    expect("rhythms: \(made) made, \(failed)", failed.isEmpty)

    // MARK: From beat to beat
    (failed, made) = ([:], 0)
    var walks: [String] = [], marked = 0
    for skill in Skill.all {
        for metre in skill.metres {
            let steps = skill.steps(in: metre)
            if skill.bars.isEmpty, skill.group != .tempo, skill.id != "changing", steps.isEmpty { failed["\(skill.id) in \(metre.name): no steps", default: 0] += 1 }
            for (number, step) in steps.enumerated() {
                for hands in Rhythm.Hands.allCases {
                    let exercise = Rhythm.exercise(skill, with: Skill.all.filter { $0.level <= skill.level }, in: [metre], bars: 4, hands, on: Rhythm.On.allCases[number % 4], key: keys.randomElement()!, tempo: 60, step: step, seed: number)
                    check(exercise, "\(skill.id) in \(metre.name) \(step.name)", play: true)
                    // Each accent stands at a note of its hand, as it is judged.
                    guard !exercise.accents.isEmpty, let piece = try? exercise.sheet.engraved(engraver, flows: true).piece else { continue }
                    marked += 1
                    for staff in 0...1 where !exercise.accents[staff].isSubset(of: Set(piece.notes.filter { $0.key > 0 && $0.end > $0.start && $0.staff == staff }.map(\.start))) { failed["\(skill.id) in \(metre.name): an accent without its note", default: 0] += 1 }
                }
            }
        }
        for way in 1...3 where !Rhythm.steps("\(skill.id):\(way)").isEmpty { walks.append("\(skill.id):\(way) \(skill.metre(way).name) \(Rhythm.steps("\(skill.id):\(way)").count)") }
    }
    print("    steps of each: " + walks.joined(separator: ", "))
    expect("each figure from beat to beat: \(made) made, \(marked) with accents, \(failed)", failed.isEmpty && made > 1000 && marked > 100)
    (failed, made) = ([:], 0)

    // MARK: Slower and faster
    // How far: the usual numbers, and those that the user sets, in real pieces and near them on other notes.
    for (own, meant, near) in [(Bending(), [0.7, 0.6, 1.4, 1.6], [[0.5, 0.6, 0.7], [0.5, 0.6, 0.7, 0.8], [1.4, 1.6, 1.8], [1.25, 1.4, 1.6, 1.8]]),
                               (Bending(slowShort: 85, slowLong: 40, fastShort: 120, fastLong: 200), [0.85, 0.4, 1.2, 2], [[0.75, 0.8, 0.85], [0.3, 0.4, 0.55, 0.7], [1.2, 1.3, 1.4], [1.42, 1.67, 2]])] {
        let kinds = [("rit.", 1920), ("rit.", 3840), ("accel.", 1920), ("accel.", 3840)], ends = kinds.map { name, long in Rhythm.bends([(480, name), (480 + long, "")], own) }
        expect("in real pieces the tempo goes to \(ends.map { $0.bends[0].to })", ends.map { $0.bends[0].to } == meant && ends.map { $0.words[0].part } == meant && ends.allSatisfy { $0.bends[0].from == 1 })
        let back = Rhythm.bends([(0, "accel."), (1920, "rit."), (3840, "")], own).bends
        expect("after an accelerando back to 1: \(back.map(\.to))", back.map(\.to) == [meant[2], 1])
        var drawn: [Set<Double>] = Array(repeating: [], count: 4)
        for (at, (id, bars)) in [("slower", 4), ("slower", 8), ("faster", 4), ("faster", 8)].enumerated() { for seed in 0..<300 {
            let bend = Rhythm.exercise(Skill.named[id]!, with: [], in: [Metre([4], 4)], bars: bars, .right, on: .tap, key: keys[7], tempo: 80, seed: seed, bending: own).bends[0]
            if (bend.end - bend.start >= 3840) == (at % 2 == 1) { drawn[at].insert(bend.to) }
        } }
        expect("on other notes near that: \(drawn.map { $0.sorted() })", zip(drawn, near).allSatisfy { $0 == Set($1) })
    }
    for skill in Skill.all where skill.group == .tempo {
        var wrong: [String] = [], shapes: Set<String> = []
        for _ in 0..<60 {
            let bars = [4, 5, 8].randomElement()!, own = Rhythm.exercise(skill, with: [], in: skill.metres, bars: bars, .right, on: .tap, key: keys[7], tempo: 80, seed: bars), piece = try! own.sheet.engraved(engraver, flows: true).piece
            var tapping = Passage.Tapping(split: 60, share: 35)
            tapping.bends = own.bends
            let passage = Passage(piece, settings, tempo: own.sheet.tempo, hand: 0, extract: ("x", "Rhythm", 1), tapping: tapping)
            passage.schedule(start: 0, tick: passage.pace)
            shapes.insert(own.words.map(\.name).joined(separator: ", "))
            // Each beat is longer than the one before while it gets slower, shorter while it gets faster, and as long as at the start elsewhere.
            for tick in stride(from: 0, to: piece.ticks, by: 480) {
                let long = passage.sounds(tick + 480) - passage.sounds(tick), bend = own.bends.first { tick >= $0.start && tick < $0.end }
                let here = bend.map { ($0.from, $0.to) }, least = here.map { 480 / max($0.0, $0.1) } ?? 480, most = here.map { 480 / min($0.0, $0.1) } ?? 480
                if long < least - 0.01 || long > most + 0.01 { wrong.append("beat at \(tick): \(long), not \(least) to \(most)") }
                if let bend, tick > bend.start {
                    let before = passage.sounds(tick) - passage.sounds(tick - 480)
                    if (long - before) * (bend.from - bend.to) <= 0 { wrong.append("beat at \(tick) \(before) then \(long)") }
                }
                for into in [0, 120, 333] where abs(passage.written(passage.sounds(tick + into)) - Double(tick + into)) > 0.01 { wrong.append("back from \(tick + into)") }
            }
            // The last beat of a change ends at the tempo that it leads to.
            for bend in own.bends {
                let rate = 1 / (passage.sounds(bend.end) - passage.sounds(bend.end - 1))
                if abs(rate - bend.to) > 0.01 { wrong.append("ends at \(rate), not \(bend.to)") }
            }
            if abs(passage.end - passage.sounds(piece.ticks) * passage.pace) > 0.001 { wrong.append("end") }
            // Who goes on at the tempo of the beginning is wrong wherever the beat has moved away.
            let notes = piece.notes.filter { $0.key > 0 && $0.end > $0.start }
            for note in notes {
                let time = Double(note.start) * passage.pace
                passage.advance(to: time)
                let key = passage.own(77, at: time)
                if let match = passage.match(key, at: time) { passage.press(match.due, late: match.late) } else { passage.pressWrong(key, at: time) }
            }
            passage.advance(to: 1000)
            let score = passage.score
            let off = notes.filter { abs(passage.sounds($0.start) - Double($0.start)) * passage.pace > passage.reach }.count
            if off == 0 || score.points >= Double(score.count) { wrong.append("the same tempo throughout is \(score.points) of \(score.count)") }
        }
        expect("\(skill.name), as \(shapes.sorted().prefix(3)) \(wrong.prefix(4))", wrong.isEmpty)
    }
    expect("each has what it is about, \(notMain) have not; \(empty) bars without a note", notMain == 0 && empty == 0)
    (failed, made) = ([:], 0)
    // Every metre with everything that is chosen.
    for metre in Metre.common + [Metre([2, 3, 3], 16), Metre([4, 3], 8), Metre([3, 3, 3], 16)] {
        for seed in 0..<12 { check(Rhythm.exercise(Skill.all.filter { $0.bars.isEmpty }.randomElement()!, with: Skill.all, in: [metre], bars: 4, .both, on: .tap, key: keys[7], tempo: 60, seed: seed), metre.name, play: true) }
    }
    expect("in \(Metre.common.count + 3) metres: \(made) made, \(failed)", failed.isEmpty)
    (failed, made) = ([:], 0)
    for ratio in Ratio.ready + [Ratio(right: 11, left: 12, beats: 4), Ratio(right: 22, left: 12, beats: 4), Ratio(right: 3, left: 2, beats: 2), Ratio(right: 4, left: 3, beats: 3), Ratio(right: 5, left: 3, beats: 3), Ratio(right: 24, left: 23, beats: 4), Ratio(right: 1, left: 1)] {
        for (on, other) in [(Rhythm.On.tap, nil), (.five, nil), (.scale, Ratio(right: 4, left: 3, beats: ratio.beats))] {
            check(Rhythm.exercise(ratio, other, bars: 4, alone: nil, on: on, key: keys.randomElement()!, tempo: 60 * Rhythm.pace("\(ratio.id):0")), ratio.name, play: true)
        }
        check(Rhythm.exercise(ratio, bars: 2, alone: 0, on: .tap, key: keys[7], tempo: 60), ratio.name + " right", play: false)
    }
    expect("against each other: \(made) made, \(failed)", failed.isEmpty)
    print("    slowest to engrave: \(Int(slowest * 1000)) ms")

    // MARK: Real pieces
    (failed, made) = ([:], 0)
    var levels: [Double: [Double]] = [:], few: [String] = [], lacking: [String] = [], slow = 0
    for thing in rhythmsInPieces.sorted() {
        let all = RhythmBook.shared.all(thing)
        // Five against four stands in two pieces only; more of them come with the songs and pieces of 37.
        if all.count < (thing == "5v4" ? 2 : 3) { few.append("\(thing): \(all.count)") }
        for level in [1.0, 3, 5, 8] {
            for _ in 0..<3 {
                guard let own = Rhythm.exercise("\(thing):4", level: level, tempo: 42) else { lacking.append(thing); continue }
                check(own, "\(thing) in \(own.piece!.id)", play: true)
                if all.count >= 12 { levels[level, default: []].append(own.level) }
                if own.level > level, all.filter({ $0.level <= level }).count >= 12 { lacking.append("\(thing): \(own.level) for \(level)") }
                if Double(own.sheet.tempo) / own.share < 19.5 { slow += 1 }
                // The tempo changes as the name says, for four beats or more each time, and the bars have beats of their own.
                let names = own.words.map(\.name), wanted = ["slower": [["rit."]], "faster": [["accel."]], "atempo": [["rit.", "a tempo"]], "waves": [["accel.", "rit."]]], ticks = try! Library.shared.piece(own.piece!.extract, in: own.piece!.key).ticks
                if let kind = wanted[thing] ?? (thing == "alone" ? Array(wanted.values.joined()) : nil) {
                    if !kind.contains(names) || own.bends.isEmpty || own.bends.contains(where: { $0.end - $0.start < 1920 || $0.end > ticks || $0.start < 0 }) || own.bends.contains(where: { bend in (bend.to < bend.from) != own.words.contains { $0.tick == bend.start && $0.name == "rit." } }) { lacking.append("\(thing) in \(own.piece!.id): \(names) \(own.bends)") }
                } else if !names.isEmpty { lacking.append("\(thing): \(names)") }
                if (thing == "changing") != Library.shared.extracts[own.piece!.extract].changes { lacking.append("\(thing) in \(own.piece!.id), metres") }
                // So many notes of one hand against so many of the other between two that begin together.
                if let ratio = Ratio(thing), let piece = try? Library.shared.piece(own.piece!.extract, in: own.piece!.key) {
                    let struck = (0...1).map { staff in Set(piece.notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start }.map(\.start)) }, both = struck[0].intersection(struck[1]).sorted() + [piece.ticks]
                    if !zip(both, both.dropFirst()).contains(where: { from, to in (0...1).map { staff in struck[staff].filter { $0 >= from && $0 < to }.count } == [ratio.right, ratio.left] }) { lacking.append("\(thing) not in \(own.piece!.id)") }
                }
            }
        }
    }
    let means = levels.mapValues { $0.reduce(0, +) / Double($0.count) }.sorted { $0.key < $1.key }.map { ($0.key, ($0.value * 10).rounded() / 10) }
    expect("in real pieces: \(made) of \(rhythmsInPieces.count) rhythms, too few \(few), lacking \(lacking.prefix(5)); levels \(means); slower than 20 beats a minute: \(slow)", few.isEmpty && lacking.isEmpty && zip(means, means.dropFirst()).allSatisfy { $0.1 < $1.1 } && slow == 0)
    expect("and played exactly each is right: \(failed.count) not, \(failed.sorted { $0.value > $1.value }.prefix(6))", failed.isEmpty)
    // MARK: Changing metres
    let changing = Library.shared.extracts.indices.filter { Library.shared.extracts[$0].changes }, read = Set(Library.shared.styles.values.joined())
    var odd: [String] = []
    for index in changing {
        guard let piece = try? Library.shared.piece(index, in: MusicKey(rawValue: 7)) else { odd.append("\(Library.shared.id(index)) not drawn"); continue }
        if piece.counted.count != Library.shared.extracts[index].bars || Set(piece.counted.map(\.metre)).count < 2 || zip(piece.counted, zip(piece.begins, piece.begins.dropFirst())).dropFirst().contains(where: { $0.metre.ticks < $1.1 - $1.0 }) { odd.append("\(Library.shared.id(index)): \(piece.begins) \(piece.counted.map(\.metre.name))") }
    }
    // A silent bar at the beginning or the end shows another metre, and nobody plays it. One in which notes are only held is played: they are let go by its beats.
    let silent = changing.filter { index in
        guard let piece = try? Library.shared.piece(index, in: MusicKey(rawValue: 7)) else { return false }
        return Set(piece.counted.filter { bar in piece.notes.contains { $0.key > 0 && $0.end > max($0.start, bar.start) && $0.start < bar.start + bar.metre.ticks } }.map(\.metre)).count < 2
    }
    expect("in \(silent.count) of them only one metre sounds \(silent.prefix(5).map(Library.shared.id))", silent.isEmpty)
    expect("\(changing.count) extracts change their metre, each with its bars \(odd.prefix(4)); Sight reading has them, too", odd.isEmpty && read.isSuperset(of: changing) && (changing.isEmpty || rhythmsInPieces.contains("changing")))
    // Each bar by its own groups: the metronome beats a quarter, a quarter, a quarter and a dotted one, in a bar of three beats among them three dotted ones.
    let twos = RhythmBook.shared.all("uneven").filter { Library.shared.extracts[$0.extract].metre == "9/8" }
    var uneven = 0, even = 0, other: [String] = []
    for row in twos {
        var own = Rhythm.exercise("uneven:4", level: 1, tempo: 60)!
        own.piece = .init(extract: row.extract, id: row.id, key: row.key)
        guard let (_, piece) = try? own.engraved(engraver) else { other.append("\(row.id) not drawn"); continue }
        let beats = Beats(piece), all = piece.counted.map { bar -> [Int] in
            let first = beats.number(at: Double(bar.start)); return (first..<first + bar.metre.lengths.count).map { beats[$0].length }
        }
        uneven += all.filter { $0.contains(480) && $0.contains(720) && $0.reduce(0, +) == 2160 }.count
        even += all.filter { $0 == [720, 720, 720] }.count
        if !row.isUneven && Set(piece.counted.map(\.metre.groups)) != [[3, 3, 3]] || all.contains(where: { $0.reduce(0, +) != 2160 }) || row.isUneven && !all.contains(where: { $0.contains(480) }) { other.append("\(row.id) \(all)") }
    }
    expect("9/8 as 2+2+2+3, \(twos.count) extracts: \(uneven) bars in these groups, \(even) in 3+3+3, others \(other.prefix(4))", uneven > even && even > 0 && other.isEmpty)

    // MARK: Real pieces by hand
    var chosen = Rhythm(), odds: [String] = []
    (chosen.on, chosen.skills, chosen.against) = (.pieces, Set(Skill.all.map(\.id)), [])
    for (hands, hand) in [(Rhythm.Hands.right, Optional(0)), (.left, 1), (.both, nil), (.beatLeft, nil)] {
        chosen.hands = hands
        let (there, lacking) = chosen.inPieces
        print("    \(hands.rawValue): \(there.count) rhythms, not there: \(lacking)")
        if Set(there + lacking) != chosen.skills || !Set(there).isDisjoint(with: lacking) { odds.append("\(hands) \(lacking)") }
        for thing in there { for level in [1.0, 5, 10] {
            guard let own = Rhythm.exercise("\(thing):4", level: level, hand: hand, tempo: 90, isExact: true) else { odds.append("\(thing), \(hands): none"); continue }
            let row = RhythmBook.shared.all(thing).first { $0.id == own.piece!.id }!
            if own.hand != hand || own.isAccompanied != (hand != nil) || hand != nil && row.hands & 1 << hand! == 0 { odds.append("\(thing) in \(own.piece!.id), \(hands)") }
            if abs(Double(own.sheet.tempo) / own.share - 90) > 1 { odds.append("\(thing): tempo \(own.sheet.tempo)") }
        } }
    }
    for ratio in Ratio.ready { (chosen.kind, chosen.ratio) = (.against, ratio); if (chosen.inPieces.there == [ratio.id]) != RhythmBook.things.contains(ratio.id) { odds.append(ratio.id) } }
    let three4 = (0..<20).compactMap { _ in Rhythm.exercise("eighths:4", level: 3, metres: [Metre([3], 4)], tempo: 60).map { Library.shared.extracts[$0.piece!.extract].metre } }
    expect("by hand each comes for one hand and for both, with the rhythm in the hand that plays, at the tempo that is set \(odds.prefix(5)); in a chosen metre \(Set(three4))", odds.isEmpty && Set(three4) == ["3/4"])

    let broken = Rhythm.exercise(Ratio(right: 3, left: 2), bars: 1, alone: nil, on: .broken, key: keys[7], tempo: 60), hands = broken.sheet.bars[0].voices[0...1].map { $0.events.map { "CDEFGAB".map(String.init)[$0.pitches[0].step % 7] }.joined() }
    expect("3 against 2 on broken chords: \(hands)", hands == ["CEGCEG", "CECE"] && broken.item == "3v2:1")

    // MARK: All keys
    var tones: Set<Int> = [], outside = 0
    for key in keys {
        for (staff, on) in [(0, Rhythm.On.five), (1, .five), (0, .scale), (1, .scale), (0, .one), (1, .one)] {
            let line = (0..<14).map { Rhythm.tone($0, on, key, staff) }
            if line.contains(where: { MusicKey(rawValue: key.rawValue).written($0.key).note.step != $0.step }) { outside += 1 }
            if staff == 0, on == .scale { tones.insert(line[0].key % 12); if line[7].key - line[0].key != 12 { outside += 1 } }
        }
    }
    expect("on notes in all 30 keys, each tone in its key", tones.count == 12 && outside == 0)

    // MARK: Taps
    let three = Rhythm.exercise(Ratio(right: 4, left: 3), bars: 2, alone: nil, on: .tap, key: keys[7], tempo: 30), piece = try! three.sheet.engraved(engraver).piece
    func played(_ change: (Int, Double) -> [(key: Int, time: Double)]) -> Double {
        let passage = Passage(piece, settings, tempo: 30, extract: ("x", "Rhythm", 1), tapping: .init(split: 60, share: 35))
        passage.schedule(start: 0, tick: passage.pace)
        let notes = piece.notes.filter { $0.key > 0 && $0.end > $0.start }
        for (key, time) in notes.flatMap({ change($0.staff, Double($0.start) * passage.pace) }).sorted(by: { $0.time < $1.time }) {
            passage.advance(to: time)
            if let match = passage.match(passage.own(key, at: time), at: time) { passage.press(match.due, late: match.late) } else { passage.pressWrong(passage.own(key, at: time), at: time) }
        }
        passage.advance(to: 100)
        return passage.score.points / Double(passage.score.count)
    }
    expect("4 against 3, both hands on whatever keys", played { [(($0 == 0 ? 60...96 : 30...59).randomElement()!, $1)] } == 1)
    let swapped = played { [($0 == 0 ? 40 : 70, $1)] }
    expect("with the hands changed over it is not right: \(swapped)", swapped < 0.75)
    let halves = played { staff, time in [(staff == 0 ? 70 : 40, staff == 0 ? time : (time * 2).rounded() / 2)] }
    expect("the left hand in even half seconds is not right: \(halves)", halves < 0.75)
    let more = played { [($0 == 0 ? 70 : 40, $1)] + ($0 == 0 ? [(70, $1 + 0.25)] : []) }
    expect("strokes too many count: \(more)", more < 0.7)

    // MARK: The path
    let items = Rhythm().items
    print("    \(items.count) items: " + items.prefix(24).compactMap(Rhythm.name).joined(separator: ", "))
    let uses = items.map { Rhythm.uses[String($0.prefix { $0 != ":" })] ?? 0 }
    expect("what music has most often comes first", zip(uses, uses.dropFirst()).allSatisfy { $0 >= $1 } && items.prefix(4) == ["quarters:1", "quarters:2", "quarters:5", "quarters:4"])
    let without = Skill.all.map(\.id).filter { !rhythmsInPieces.contains($0) }
    expect("every rhythm has a step on simple notes; without real pieces: \(without)", Skill.all.allSatisfy { items.contains("\($0.id):5") } && Ratio.ready.allSatisfy { items.contains("\($0.id):1") })
    expect("simple notes are one note, five fingers, broken chords and a scale", Set(Rhythm.simple(false)) == Set(Rhythm.On.allCases).subtracting([.tap, .pieces]) && Rhythm.simple(true).first == .broken && Set(Rhythm.simple(true)) == Set(Rhythm.simple(false)))
    expect("every rhythm ends in real pieces where there are some", rhythmsInPieces.allSatisfy { items.contains("\($0):4") && !items.contains("\($0):3") })
    expect("every item has a name and a tempo", items.allSatisfy { Rhythm.name($0) != nil && Rhythm.pace($0) > 0.1 && Rhythm.pace($0) <= 1 } && Set(items).count == items.count)
    print("    beginning tempo: " + ["eighths:1", "sixteenths:1", "sixteenths:3", "sevens:1", "compound16:1", "3v2:0", "4v3:0", "5v4:0", "9v8:0"].map { "\($0) \(Int(60 * Rhythm.pace($0)))" }.joined(separator: ", "))
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
