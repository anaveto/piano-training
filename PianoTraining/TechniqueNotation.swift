import Foundation

// Technical exercises (Technique.swift) as sheet music.

extension Drill {
    /// The exercise in a key, on as many lines as it needs, with the fingers above and below them.
    func piece(in key: MusicKey, _ engraver: Engraver, fingers: Technique.Fingers = .none) throws -> Piece {
        let piece = try sheet(in: key).engraved(engraver).piece, hands = hands(in: key), lengths = hands.enumerated().map { cut == nil ? self.lengths(in: key)[$0] : $1.isEmpty ? [] : timed(part($1).count) }
        if fingers == .none { return piece }
        return Piece(lines: [piece], numbers: (0...1).flatMap { staff -> [(staff: Int, tick: Int, fingers: [Int])] in
            let starts = Self.starts(lengths[staff])
            // Of some of its notes the fingers are those that the whole has there, each time.
            let all = numbers(staff, hands[staff], fingers), bars = Self.length(lengths[staff]) / time.ticks
            guard let cut else { return all.map { (staff, starts[$0.0], $0.1) } }
            return (0..<Self.times).flatMap { time in all.filter { cut.contains($0.0) }.map { (staff, starts[$0.0 - cut.lowerBound] + time * bars * self.time.ticks, $0.1) } }
        })
    }

    func sheet(in key: MusicKey) -> Sheet {
        let hands = hands(in: key).map(part), lengths = cut == nil ? lengths(in: key) : hands.map { $0.isEmpty ? [] : timed($0.count) }, thumbs = thumbs(in: key), bar = time.ticks
        var sheet = Sheet()
        (sheet.title, sheet.isMinor) = (name, source.isMinor)
        let voices = (0...1).map { staff in hands[staff].isEmpty ? [] : bars(hands[staff], lengths[staff], staff) }, count = max(voices[0].count, voices[1].count)
        for number in 0..<count {
            var own = Sheet.Bar()
            if number == 0 { (own.time, own.sharps) = (time, key.sharps) }
            for staff in 0...1 {
                if number < voices[staff].count { own.voices[staff].events = voices[staff][number] }
                if number < thumbs[staff].count { own.voices.append(Sheet.Voice(staff: staff, events: [Sheet.Event(pitches: [Self.pitch(thumbs[staff][number])], length: Sheet.Length(type: 1))])) }
            }
            sheet.bars.append(own)
        }
        Self.writeClefs(&sheet, within: form != .reach)
        if form.isPedalled {
            let step = form == .joined ? bar / 2 : bar, last = (sheet.bars.count - 1) * bar
            for tick in stride(from: 0, through: last, by: step) { Self.add(tick == 0 ? "pedal start" : "pedal change", 1, tick, to: &sheet, bar) }
            Self.add("pedal stop", 1, last + bar / 2, to: &sheet, bar)
        }
        if cut != nil {
            var again = sheet.bars
            (again[0].time, again[0].sharps) = (nil, nil)
            for _ in 1..<Self.times { sheet.bars += again }
            return sheet
        }
        louder(&sheet, bar, last: lengths.enumerated().filter { !hands[$0.offset].isEmpty }.map { Self.starts($0.element)[min($0.element.count, hands[$0.offset].count) - 1] }.max() ?? 0)
        return sheet
    }

    /// The clefs of both staves: another one where the notes have far fewer ledger lines with it, at a bar where it can, else at a beat on which a note begins.
    /// What lies far above a treble clef or far below a bass clef has an octave line. `within`: also inside a bar; of leaps not, it would change at each note.
    private static func writeClefs(_ sheet: inout Sheet, within: Bool) {
        for staff in 0...1 {
            var parts: [(bar: Int, tick: Int, steps: [Int])] = []
            for (number, bar) in sheet.bars.enumerated() {
                let voices = bar.voices.filter { $0.staff == staff }
                parts.append((number, 0, []))
                for voice in voices {
                    var now = 0.0
                    for event in voice.events {
                        let tick = Int(now.rounded())
                        if within, voices.count == 1, tick > 0, tick % 480 == 0 { parts.append((number, tick, [])) }
                        parts[parts.count - 1].steps += event.pitches.map(\.step)
                        now += event.length.ticks
                    }
                }
            }
            func weight(_ steps: [Int], _ sign: String) -> Double {
                steps.map { step in
                    let low = sign == "G" ? 30 : 18, above = max(0, (step - low - 8) / 2), below = max(0, (low - step) / 2), (near, far) = sign == "G" ? (above, below) : (below, above)
                    return 0.1 * Double(min(3, near + far)) + 0.2 * Double(max(0, near - 3)) + 1.2 * Double(max(0, far - 3))
                }.reduce(0, +)
            }
            let usual = ["G", "F"][staff]
            var best = ["G": (weight: usual == "G" ? 0.0 : 1, way: [String]()), "F": (weight: usual == "F" ? 0.0 : 1, way: [String]())]
            for (index, part) in parts.enumerated() {
                let change = index == 0 ? 9.0 : part.tick == 0 ? 1.5 : part.tick % 960 == 0 ? 1.8 : 2.2
                best = Dictionary(uniqueKeysWithValues: ["G", "F"].map { sign in
                    let own = best[sign]!, other = best[sign == "G" ? "F" : "G"]!, from = other.weight + change < own.weight ? (weight: other.weight + change, way: other.way) : own
                    return (sign, (from.weight + weight(part.steps, sign), from.way + [sign]))
                })
            }
            var last = ""
            for (part, sign) in zip(parts, best[usual]!.weight <= best[usual == "G" ? "F" : "G"]!.weight ? best[usual]!.way : best[usual == "G" ? "F" : "G"]!.way) where sign != last {
                sheet.bars[part.bar].clefs.append(Sheet.Clef(staff: staff, tick: part.tick, sign: sign, line: sign == "G" ? 2 : 4))
                last = sign
            }
        }
    }

    /// How often some notes of it come in a row.
    private static let times = 3
    /// In ticks, to the end of the last bar.
    private static func length(_ lengths: [Sheet.Length]) -> Int { Int((lengths.reduce(0) { $0 + $1.ticks } / 1920).rounded(.up)) * 1920 }

    private static func pitch(_ tone: Tone) -> Sheet.Pitch { Sheet.Pitch(step: tone.step, alter: tone.alter) }

    /// What a hand plays, bar by bar, with its touch, and rests after a last note that ends before the bar.
    private func bars(_ groups: [[Tone]], _ lengths: [Sheet.Length], _ staff: Int) -> [[Sheet.Event]] {
        let starts = Self.starts(lengths), bar = time.ticks, last = groups.count - 1, touch = staff == 1 ? leftTouch ?? touch : touch
        let isHeld = staff == 1 && hands == 2 && !motion.isParallel
        // Of leaps some places are rests.
        let played = groups.indices.filter { !groups[$0].isEmpty }, first = played.first ?? 0, final = played.last ?? last, rests = played.count < groups.count
        var out: [[Sheet.Event]] = Array(repeating: [], count: starts[last] / bar + 1)
        for (index, tones) in groups.enumerated() {
            var event = Sheet.Event(pitches: tones.map(Self.pitch).sorted { $0.step < $1.step }, length: lengths[index])
            if !isHeld, !tones.isEmpty {
                switch touch {
                case .legato:
                    if index == first { event.slurBegins = 1 } else if index == final { event.slurEnds = 1 }
                case .pairs: if index < last, !rests { if index % 2 == 0 { event.slurBegins = index + 1 < last ? 1 : 0 } else { event.slurEnds = 1 } }
                case .staccato: if index < last { event.marks.insert("staccato") }
                case .rolled: if tones.count > 1 { event.marks.insert("arpeggiate") }
                case .plain: break
                }
                if accent > 0, index % accent == 0 { event.marks.insert("accent") }
            }
            out[starts[index] / bar].append(event)
        }
        // To the end of the beat, then of the bar.
        let end = Int((Double(starts[last]) + lengths[last].ticks).rounded())
        var now = Double(starts[last]) + lengths[last].ticks
        if end % 480 != 0 {
            let own = lengths[last], rest = Double(480 - end % 480)
            let number = max(1, Int((rest / own.ticks).rounded()))
            if abs(Double(number) * own.ticks - rest) < 2 { out[out.count - 1] += Array(repeating: Sheet.Event(length: own), count: number) } else { out[out.count - 1].append(Sheet.Event(length: Sheet.Length(type: rest < 70 ? 32 : rest < 130 ? 16 : 8, dots: rest == 360 || rest == 180 ? 1 : 0))) }
            now = Double((end / 480 + 1) * 480)
        }
        while Int(now.rounded()) % bar != 0 { out[out.count - 1].append(Sheet.Event()); now += 480 }
        // A bar without a note is written as such, and two rests as one.
        return out.map { events in
            guard rests else { return events }
            if events.allSatisfy(\.pitches.isEmpty) { return [] }
            guard events.count == 4, bar == 4 * 480, events.allSatisfy({ $0.length == Sheet.Length(type: 4) }) else { return events }
            return stride(from: 0, to: 4, by: 2).flatMap { first in
                events[first].pitches.isEmpty && events[first + 1].pitches.isEmpty ? [Sheet.Event(length: Sheet.Length(type: 2))] : Array(events[first...first + 1])
            }
        }
    }

    private static func add(_ name: String, _ staff: Int, _ tick: Int, to sheet: inout Sheet, _ bar: Int) {
        let number = min(sheet.bars.count - 1, tick / bar)
        sheet.bars[number].signs = (sheet.bars[number].signs ?? []) + [Sheet.Sign(name: name, staff: staff, tick: tick - number * bar)]
    }

    /// The signs for the loudness. `last`: where the last note begins.
    private func louder(_ sheet: inout Sheet, _ bar: Int, last: Int) {
        func add(_ name: String, _ staff: Int, _ tick: Int) { Self.add(name, staff, tick, to: &sheet, bar) }
        guard let shade, hands == 2 || ![.right, .left].contains(loudness) else { return }
        for sign in shade.signs(sheet.bars.count * bar, last: last, bar: bar) {
            switch sign.kind {
            case .level(let level): add(Shade.names[Int(level)]!, sign.staff, sign.start)
            case .louder, .softer:
                add(sign.kind == .louder ? "crescendo" : "diminuendo", 0, sign.start)
                add("stop", 0, sign.end)
            case .down, .up: break
            }
        }
    }
}

extension Piece {
    /// Lines that were engraved one by one, as one piece. `numbers`: the fingers at a tick, from the lowest note up, in a row above
    /// the upper staff or below the lower one.
    init(lines parts: [Piece], numbers: [(staff: Int, tick: Int, fingers: [Int])] = []) {
        var notes: [Note] = [], lines: [Line] = [], ticks = 0, signs: [Sign] = []
        for part in parts {
            let first = notes.count, start = ticks
            func moved(_ note: Int) -> Int { note < -1 ? note - first : note < 0 ? note : note + first }
            notes += part.notes.map { Note(key: $0.key, start: $0.start + start, end: $0.end + start, staff: $0.staff, voice: $0.voice, touch: $0.touch, last: $0.last.map { $0 + start }) }
            lines += part.lines.map { line in
                let here = numbers.filter { $0.tick >= line.start + start && $0.tick < line.end + start }, step = Engraver.space * 2
                // The rows' room, for as many as stand above each other.
                let room = (0...1).map { staff in (here.filter { $0.staff == staff }.map(\.fingers.count).max() ?? 0) * step }, down = room[0]
                let signs = here.flatMap { staff, tick, fingers in
                    fingers.enumerated().map { place, finger in
                        Glyph(note: -1, code: 0xED10 + finger, x: Int(line.x(Double(tick - start)) + Double(Engraver.space) * 0.3),
                              y: staff == 0 ? down - place * step - Engraver.space / 4 : down + line.height + (fingers.count - place) * step - Engraver.space / 4)
                    }
                }
                return Line(start: line.start + start, end: line.end + start, height: line.height + room[0] + room[1], staves: line.staves.map { $0 + down },
                     columns: line.columns.map { Column(tick: $0.tick + start, x: $0.x) },
                     glyphs: line.glyphs.map { Glyph(note: moved($0.note), code: $0.code, x: $0.x, y: $0.y + down) } + signs,
                     strokes: line.strokes.map { Stroke(note: moved($0.note), x1: $0.x1, y1: $0.y1 + down, x2: $0.x2, y2: $0.y2 + down, width: $0.width) },
                     shapes: line.shapes.map { Shape(note: moved($0.note), curved: $0.curved, points: $0.points.map { CGPoint(x: $0.x, y: $0.y + CGFloat(down)) }) }, words: line.words.map { $0.moved(down) })
            }
            signs += part.signs.map { Sign(kind: $0.kind, staff: $0.staff, start: $0.start + start, end: $0.end + start) }
            ticks += part.ticks
        }
        self.init(exercise: parts[0].exercise, key: parts[0].key, beats: parts[0].beats, unit: parts[0].unit, upbeat: 0, ticks: ticks, notes: notes, lines: lines, signs: signs)
    }
}
