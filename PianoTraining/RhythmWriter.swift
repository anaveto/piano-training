import Foundation

/// An exercise of Rhythm: its notes, and how they are played.
struct RhythmExercise: Codable, Equatable {
    struct Word: Codable, Equatable { let tick: Int, name: String, part: Double? }
    /// What it counts for: "eighths:1".
    var item: String
    let title: String
    var details: [String]
    /// By quarter notes a minute; in it one tone for each hand where any key counts.
    var sheet: Sheet
    var hand: Int?
    /// The app plays the other hand.
    var isAccompanied = false
    var on: Rhythm.On
    let level: Double
    /// How it is counted; where that changes, by quarters.
    var metre: Metre
    /// Where the tempo changes, and what stands above the staves there; `part`: to which part of the tempo.
    var bends: [Bend] = [], words: [Word] = []
    /// Beats a minute that make so many quarter notes.
    var share = 1.0
    /// An extract of the library in place of the sheet, which has only its tempo. `single`: the only hand that has the rhythm there.
    struct Extract: Codable, Equatable { let extract: Int, id: String; var key: MusicKey }
    var piece: Extract?, single: Int?
    /// How many bars were asked for; a pattern may need more. Over how many beats a round of one rhythm against another goes, where that is not one.
    var asked: Int?, beats: Int?
    /// Which step of its figure it is, by the number in `Rhythm.steps`; nothing for bars of all kinds.
    var step: Int?
    /// Straight eighths that are played with swing.
    var isSwung: Bool?
    var swings: Bool { isSwung == true || Rhythm.split(item)?.skill?.swings ?? false }

    /// The same bars, now swung.
    func swung(_ step: Int) -> RhythmExercise {
        var own = self
        (own.step, own.isSwung, own.details) = (step, true, details.map { $0 == Step.mixed.name ? Step.swung.name : $0 })
        return own
    }

    /// The ticks at which each hand has an accent; nothing where there is none.
    var accents: [Set<Int>] {
        if piece != nil { return [] }
        let begins = sheet.begins, all = (0...1).map { staff in
            Set(sheet.bars.indices.flatMap { bar in
                let events = sheet.bars[bar].voices[staff].events
                return zip(events, Sheet.starts(events, bar: sheet.ticks(of: bar))).filter { $0.0.marks.contains("accent") }.map { begins[bar] + $0.1 }
            })
        }
        return all.allSatisfy(\.isEmpty) ? [] : all
    }

    /// The same rhythm on any key.
    var tapped: RhythmExercise {
        var own = self
        own.on = .tap
        Rhythm.put(&own.sheet, .tap, sheet.key(at: 0))
        return own
    }

    /// The same on the keys that there are: where the hands lie too far apart, one of them an octave nearer to the other. Nothing where that does not do. Of a real piece its extract tells.
    func lying(on room: Room) -> RhythmExercise? {
        if room.isWhole || on == .tap || piece != nil { return self }
        func keys(_ sheet: Sheet, _ staff: Int) -> [Int] { hand.map { $0 == staff } ?? true ? sheet.bars.flatMap { $0.voices.filter { $0.staff == staff }.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } } : [] }
        for (staff, steps) in [(0, 0), (1, 7), (0, -7)] {
            var own = self
            for bar in own.sheet.bars.indices {
                for voice in own.sheet.bars[bar].voices.indices where own.sheet.bars[bar].voices[voice].staff == staff {
                    for event in own.sheet.bars[bar].voices[voice].events.indices {
                        for pitch in own.sheet.bars[bar].voices[voice].events[event].pitches.indices { own.sheet.bars[bar].voices[voice].events[event].pitches[pitch].step += steps }
                    }
                }
            }
            let right = keys(own.sheet, 0), left = keys(own.sheet, 1)
            // The hands never share a key.
            if room.fits(right + left), (left.max() ?? 0) < right.min() ?? 128 { return own }
        }
        return nil
    }
}

extension Rhythm {
    /// A rhythm of the skill, mixed with others, the same each time for the same `seed`. `tempo`: beats a minute, in 6/8 dotted quarters. `step`: the skill's figures have their places in the bar.
    static func exercise(_ skill: Skill, with others: [Skill], in chosen: [Metre], bars count: Int, _ hands: Hands, on: On, key: MusicKey, tempo: Double, step: Step? = nil, seed: Int) -> RhythmExercise {
        // What is chosen comes in no order.
        var dice = Leap.Dice(state: UInt64(bitPattern: Int64(seed)))
        let open = chosen.filter(skill.fits).sorted { ($0.unit, $0.beats, "\($0.groups)") < ($1.unit, $1.beats, "\($1.groups)") }, others = others.sorted { $0.id < $1.id }
        let metres = open.isEmpty ? skill.metres : open, first = metres.randomElement(using: &dice)!
        // A pattern takes turns with itself only. The bossa nova clave begins with either of its bars.
        let size = max(1, skill.bars.count), number = skill.group == .tempo ? max(4, count) : skill.bars.isEmpty ? count : max(size, (count + size - 1) / size * size)
        let turn = skill.id == "bossa" ? Int.random(in: 0...1, using: &dice) : 0
        let own = (0..<number).map { _ in skill.id == "changing" ? metres.randomElement(using: &dice)! : first }
        let figures = others.filter { $0.id != skill.id && $0.level <= max(2, skill.level) }.flatMap(\.figures)
        let ties = skill.id == "ties" ? 0.6 : others.contains { $0.id == "ties" } && skill.bars.isEmpty ? 0.15 : 0

        func voice() -> [[Sheet.Event]] {
            var bars: [[Figure]] = []
            for (index, metre) in own.enumerated() {
                if !skill.bars.isEmpty { bars.append([skill.bars[(index + turn) % size]]) } else if index % 4 == 2, own[index - 2] == metre { bars.append(bars[index - 2]) } else {
                    bars.append(fill(metre, skill.figures, figures, ends: index == number - 1 && number > 1, &dice))
                }
            }
            let all = tied(zip(bars, own).map { bar, metre in bar.map { events($0, halved: metre.unit == 16) } }, ties, &dice)
            return skill.bars.isEmpty ? zip(all, own).map { parted($0, $1) } : all
        }
        /// `hand`: with both hands the figure goes from one to the other, and the one that has it not plays the plain beat.
        func placed(_ step: Step, _ hand: Int?) -> [[Sheet.Event]] {
            let first = if case .beat(let beat) = step { beat * number } else { 0 }
            return own.enumerated().map { index, metre in
                var turn = index
                return parted(skill.bar(step, first + index, in: metre).flatMap { figure, isOwn -> [Sheet.Event] in
                    if isOwn { turn += 1 }
                    guard isOwn, let hand, turn % 2 == hand else { return events(figure, halved: metre.unit == 16) }
                    let part = Skill.isThree(figure) ? 720 : 480
                    return (0..<figure.ticks / part).flatMap { _ in events(skill.plain(part), halved: metre.unit == 16) }
                }, metre)
            }
        }
        func voice(_ hand: Int?) -> [[Sheet.Event]] { step.flatMap { $0.isPlaced ? placed($0, hand) : nil } ?? voice() }
        func beat() -> [[Sheet.Event]] {
            own.map { metre in metre.plain.parts.flatMap { events(Figure($0 == 720 ? "4." : "4"), halved: metre.unit == 16) } }
        }
        let staves: [[[Sheet.Event]]?] = switch hands {
        case .right: [voice(nil), nil]
        case .left: [nil, voice(nil)]
        case .beatLeft: [voice(nil), beat()]
        case .beatRight: [beat(), voice(nil)]
        case .both: skill.bars.isEmpty ? [voice(0), voice(1)] : [voice(nil), beat()]
        }
        var sheet = Sheet()
        for (index, metre) in own.enumerated() {
            var bar = Sheet.Bar()
            for staff in 0...1 { if let events = staves[staff]?[index] { bar.voices[staff].events = events } }
            if index == 0 || own[index - 1] != metre { bar.time = Sheet.Time(beats: metre.beats, unit: metre.unit, groups: metre.groups) }
            sheet.bars.append(bar)
        }
        let isThree = own.allSatisfy { $0.parts.allSatisfy { $0 % 360 == 0 && $0 % 480 != 0 } }, metre = Set(own.map(\.quarters)).count == 1 ? first : Metre([4], 4)
        sheet.tempo = max(10, Int((isThree ? 1.5 * tempo : tempo).rounded()))
        put(&sheet, on, key)
        let way = hands.alone != nil ? 1 : hands == .both && skill.bars.isEmpty ? 3 : 2, item = "\(skill.id):\(way)"
        let (bends, words) = skill.bends(number, of: first.ticks, by: &dice)
        return RhythmExercise(item: item, title: name(item)!, details: [step?.name ?? "", skill.id == "changing" ? "" : first.name, metre.tempo(sheet.tempo)].filter { !$0.isEmpty },
                              sheet: sheet, hand: hands.alone, on: on, level: skill.level, metre: metre, bends: bends, words: words.map { .init(tick: $0.tick, name: $0.name, part: $0.part) }, share: isThree ? 1.5 : 1, isSwung: step == .swung ? true : nil)
    }

    /// Notes of the right hand against those of the left, over and over, and one stroke of both at the end. `other`: a ratio that takes turns with it.
    /// On broken chords each round begins with the lowest note: C E G against C E.
    static func exercise(_ ratio: Ratio, _ other: Ratio? = nil, bars count: Int, alone: Int?, on: On, key: MusicKey, tempo: Double) -> RhythmExercise {
        let beats = min(4, max(1, ratio.beats)), time = Sheet.Time(beats: max(2, beats), unit: 4), rounds = beats == 1 ? 2 : 1
        var sheet = Sheet()
        for index in 0..<count {
            var bar = Sheet.Bar()
            let own = index % 2 == 1 ? other ?? ratio : ratio
            for (staff, notes) in [own.right, own.left].enumerated() where alone == nil || alone == staff {
                bar.voices[staff].events = (0..<rounds).flatMap { _ in lengths(notes, beats: beats).map { Sheet.Event(pitches: [any], length: $0) } }
            }
            if index == 0 { bar.time = time }
            sheet.bars.append(bar)
        }
        var last = Sheet.Bar()
        for staff in 0...1 { last.voices[staff].events = [Sheet.Event(pitches: alone == nil || alone == staff ? [any] : [], length: Sheet.Length(type: 4))] }
        last.ticks = 480
        sheet.bars.append(last)
        sheet.tempo = max(10, Int(tempo.rounded()))
        put(&sheet, on, key, rounds: [ratio.right, ratio.left])
        let item = "\(ratio.id):\(on == .tap ? 0 : 1)"
        let details = [beats == 1 ? "" : "over \(beats) beats", "\(Int(tempo.rounded())) quarter notes a minute", other == nil && alone == nil ? ratio.grid ?? "" : ""]
        return RhythmExercise(item: item, title: Ratio(right: ratio.right, left: ratio.left).name + (other.map { ", then \($0.right) against \($0.left)" } ?? ""), details: details.filter { !$0.isEmpty },
                              sheet: sheet, hand: alone, on: on, level: ratio.level, metre: Metre(time.beats, time.unit))
    }

    /// Stands for the tone that a note gets at the end.
    private static let any = Sheet.Pitch(step: 34, alter: 0)

    private static func events(_ figure: Figure, halved: Bool) -> [Sheet.Event] {
        figure.signs.map { sign in
            var pitch = any, length = sign.length
            pitch.isTied = sign.isTied
            if halved { length.type *= 2 }
            return Sheet.Event(pitches: sign.isRest ? [] : [pitch], length: length, marks: sign.isAccented ? ["accent"] : [])
        }
    }

    /// A bar of the skill's figures, some of the others among them. The last one ends with a long note.
    private static func fill(_ metre: Metre, _ main: [Figure], _ others: [Figure], ends: Bool, _ dice: inout Leap.Dice) -> [Figure] {
        let parts = metre.plain.parts, main = Set(main).count == 1 ? [main[0]] : main
        var best: [Figure] = []
        for _ in 0..<60 {
            var bar: [Figure] = [], at = 0, isGood = false
            while at < parts.count {
                let part = parts[at], long = Figure(part == 720 ? "4." : "4")
                let own = main.filter { $0.fits(at: at, of: parts) }, rest = others.filter { $0.fits(at: at, of: parts) }
                let isMain = !own.isEmpty && (rest.isEmpty || Int.random(in: 0..<10, using: &dice) < 7)
                let next = ends && at == parts.count - 1 && at > 0 ? long : isMain ? own.randomElement(using: &dice)! : rest.randomElement(using: &dice) ?? long
                if isMain, next != long || main.contains(long) { isGood = true }
                bar.append(next)
                at += next.ticks / part
            }
            let signs = bar.flatMap(\.signs), silent = signs.filter(\.isRest).reduce(0) { $0 + $1.length.ticks }
            best = bar
            if isGood, signs.contains(where: { !$0.isRest }), silent <= 0.6 * Double(parts.reduce(0, +)) { break }
        }
        return best
    }

    /// A note off the beat that sounds over the middle of the bar is written as two, so that the middle is seen; in 5/4 over the border of its groups.
    private static func parted(_ events: [Sheet.Event], _ metre: Metre) -> [Sheet.Event] {
        guard metre.unit == 4, metre.beats > 3 else { return events }
        let border = (metre.groups.count > 1 ? metre.groups[0] : 2) * 480, plain = [240: Sheet.Length(type: 8), 480: Sheet.Length(type: 4), 720: Sheet.Length(type: 4, dots: 1)]
        var at = 0.0
        return events.flatMap { event -> [Sheet.Event] in
            let start = Int(at.rounded()), end = Int((at + event.length.ticks).rounded())
            at += event.length.ticks
            guard start % 480 != 0, start < border, end > border, !event.pitches.isEmpty, let first = plain[border - start], let second = plain[end - border] else { return [event] }
            var held = event, rest = event
            (held.length, rest.length) = (first, second)
            for index in held.pitches.indices { held.pitches[index].isTied = true }
            return [held, rest]
        }
    }

    /// Ties the last note of a beat, or of a bar, to the next one, by this chance.
    private static func tied(_ bars: [[[Sheet.Event]]], _ chance: Double, _ dice: inout Leap.Dice) -> [[Sheet.Event]] {
        var figures = bars.enumerated().flatMap { bar, figures in figures.map { (bar: bar, events: $0) } }, wasTied = false
        if chance > 0 {
            for index in figures.indices.dropLast() {
                let next = figures[index + 1], last = figures[index].events.last!
                let isLong = last.length.type <= 4 && next.events[0].length.type <= 4 && figures[index].bar == next.bar
                guard !wasTied || figures[index].events.count > 1, !last.pitches.isEmpty, !next.events[0].pitches.isEmpty, !isLong, Double.random(in: 0..<1, using: &dice) < chance else { wasTied = false; continue }
                figures[index].events[figures[index].events.count - 1].pitches[0].isTied = true
                wasTied = true
            }
        }
        return bars.indices.map { bar in figures.filter { $0.bar == bar }.flatMap(\.events) }
    }

    /// So many equal notes over so many beats, as they are usually written: in beats of their own where they divide, plain or dotted where they can be, otherwise more of
    /// them in the time of the next lower number of plain ones.
    static func lengths(_ count: Int, beats: Int) -> [Sheet.Length] {
        let groups = Ratio.divisor(count, beats)
        if groups > 1 { return (0..<groups).flatMap { _ in lengths(count / groups, beats: beats / groups) } }
        let ticks = 480 * beats
        for type in [1, 2, 4, 8, 16, 32, 64] {
            for dots in 0...1 where Sheet.Length(type: type, dots: dots).ticks * Double(count) == Double(ticks) { return Array(repeating: Sheet.Length(type: type, dots: dots), count: count) }
        }
        let type = [64, 32, 16, 8, 4, 2, 1].first { ticks * $0 % 1920 == 0 && ticks * $0 / 1920 < count } ?? 4
        return Array(repeating: Sheet.Length(type: type, actual: count, normal: ticks * type / 1920), count: count)
    }

    /// Gives each struck note its tone; one held by a tie keeps it.
    fileprivate static func put(_ sheet: inout Sheet, _ on: On, _ key: MusicKey, rounds: [Int] = [4, 4]) {
        sheet.bars[0].sharps = on == .tap ? 0 : key.sharps
        sheet.isMinor = on != .tap && key.isMinor
        for staff in 0...1 {
            var number = -1, holds = false
            for bar in sheet.bars.indices {
                for event in sheet.bars[bar].voices[staff].events.indices where !sheet.bars[bar].voices[staff].events[event].pitches.isEmpty {
                    let isTied = sheet.bars[bar].voices[staff].events[event].pitches[0].isTied
                    if !holds { number += 1 }
                    var pitch = tone(number, on, key, staff, round: rounds[staff])
                    pitch.isTied = isTied
                    sheet.bars[bar].voices[staff].events[event].pitches = [pitch]
                    holds = isTied
                }
            }
        }
    }

    /// The tone of a note by its number. For any key: the middle line.
    static func tone(_ number: Int, _ on: On, _ key: MusicKey, _ staff: Int, round: Int = 4) -> Sheet.Pitch {
        guard on != .tap else { return Sheet.Pitch(step: staff == 0 ? 34 : 22, alter: 0) }
        let letter = (((key.sharps * 4) % 7 + 7) % 7 + (key.isMinor ? 5 : 0)) % 7
        // The hands never share a key.
        let base = staff == 0 ? 28 + letter + (on == .one && letter < 3 ? 7 : 0) : 21 + letter - (letter > 2 || on == .scale || on == .broken ? 7 : 0)
        let degree = switch on {
        case .tap, .one, .pieces: 0
        case .five: [0, 1, 2, 3, 4, 3, 2, 1][number % 8]
        // Up through the chord, as many notes as a round has; more of them up and down.
        case .broken: round <= 4 ? [0, 2, 4, 7][number % round] : [0, 2, 4, 7, 4, 2][number % 6]
        case .scale: number % 14 < 8 ? number % 14 : 14 - number % 14
        }
        let step = base + degree, signs = [3, 0, 4, 1, 5, 2, 6]
        let isSigned = key.sharps > 0 ? signs.prefix(key.sharps).contains(step % 7) : signs.suffix(-key.sharps).contains(step % 7)
        return Sheet.Pitch(step: step, alter: isSigned ? key.sharps.signum() : 0)
    }
}
