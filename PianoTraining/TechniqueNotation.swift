import Foundation

// Technical exercises (Technique.swift) as sheet music.

extension Drill {
    /// The exercise in a key, on as many lines as it needs, with the fingers above and below them.
    func piece(in key: MusicKey, _ engraver: Engraver, fingers: Technique.Fingers = .none) throws -> Piece {
        let hands = hands(in: key), beat = Piece.quarter, bar = 4 * beat, length = beat / figure
        let count = max(hands[0].count, hands[1].count), begun = (count - 1) * length, rest = bar - begun % bar
        // The last note lasts to the end of the bar; off the beat it is as long as the others.
        let last = rest % beat == 0 ? rest : length, bars = (begun + bar) / bar
        var pieces: [Piece] = [], first = 0
        while first < bars {
            var number = min(4, bars - first)
            while true {
                do {
                    let part = try music(hands, key, first..<first + number, length: length, last: last)
                    pieces.append(try engraver.engrave(part, exercise: 0, key: key))
                    break
                } catch is Engraver.Wide where number > 1 { number -= 1 }
            }
            first += number
        }
        return Piece(lines: pieces, numbers: fingers == .none ? [] : (0...1).flatMap { staff in numbers(staff, hands[staff], fingers).map { (staff, $0.0 * length, $0.1) } })
    }

    private func music(_ hands: [[[Tone]]], _ key: MusicKey, _ bars: Range<Int>, length: Int, last: Int) throws -> Music {
        let beat = Piece.quarter, bar = 4 * beat, perBar = bar / length
        let part = Node("part", ["id": "P1"]), root = Node("score-partwise", ["version": "4.0"], [Node("part-list", [:], [Node("score-part", ["id": "P1"], [Node("part-name")])]), part])
        var clefs = ["", ""], octaves: [Int] = []
        for number in bars {
            let measure = Node("measure", ["number": "\(number + 1)"]), here = hands.map { Array($0.enumerated().dropFirst(number * perBar).prefix(perBar)) }
            var changed: [Node] = []
            for staff in 0...1 {
                let steps = here[staff].flatMap { $0.element.map(\.step) }
                // Another clef only where the notes of a bar lie well outside the staff, more than two ledger lines, and less so with it.
                func beyond(_ clef: String) -> [Int] { let low = clef == "G" ? 30 : 18; return steps.map { max(0, low - 1 - $0, $0 - low - 9) } }
                let now = clefs[staff].isEmpty ? ["G", "F"][staff] : clefs[staff], other = now == "G" ? "F" : "G"
                let here = beyond(now), there = beyond(other), sign = here.max() ?? 0 > 4 && here.reduce(0, +) > there.reduce(0, +) + steps.count ? other : now
                if sign != clefs[staff] {
                    changed.append(Node("clef", ["number": "\(staff + 1)"], [Node("sign", text: sign), Node("line", text: sign == "G" ? "2" : "4")]))
                    clefs[staff] = sign
                }
            }
            if number == bars.lowerBound {
                let time = Node("time", number == 0 ? [:] : ["print-object": "no"], [Node("beats", text: "4"), Node("beat-type", text: "4")])
                measure.children.append(Node("attributes", [:], [Node("divisions", text: "\(beat)"), Node("key", [:], [Node("fifths", text: "\(key.sharps)")]), time, Node("staves", text: "2")] + changed))
            } else if !changed.isEmpty { measure.children.append(Node("attributes", [:], changed)) }
            for staff in 0...1 {
                if staff == 1 { measure.children.append(Node("backup", [:], [Node("duration", text: "\(bar)")])) }
                let voice = staff == 0 ? "1" : "5"
                guard !hands[staff].isEmpty, !here[staff].isEmpty else {
                    measure.children.append(Node("note", [:], [Node("rest", ["measure": "yes"]), Node("duration", text: "\(bar)"), Node("voice", text: voice), Node("staff", text: "\(staff + 1)")]))
                    continue
                }
                // Far above the staff an octave line takes the notes down.
                let start = (number - bars.lowerBound) * bar, top = here[staff].flatMap { $0.element.map(\.step) }.max()!, lift = staff == 0 && clefs[staff] == "G" && top > 49 ? 1 : 0
                if lift > 0 { octaves += [start, start + bar, staff, 1] }
                var filled = 0
                for (index, tones) in here[staff] {
                    let isLast = index == hands[staff].count - 1, ticks = isLast ? last : length, place = index % figure
                    for (order, tone) in tones.enumerated() {
                        measure.children.append(note(tone, lift: lift, chord: order > 0, ticks: ticks, voice: voice, staff: staff, isLast: isLast, place: place,
                                                     index: index, ends: index == hands[staff].count - 1 || (index + 1) % (perBar * (bars.upperBound)) == 0, begins: index == perBar * bars.lowerBound))
                    }
                    filled += ticks
                }
                // Rests to the end of the beat, then of the bar, after a last note that is off the beat.
                while filled < bar {
                    let short = filled % beat != 0, ticks = short ? length : beat
                    var rest = [Node("rest"), Node("duration", text: "\(ticks)"), Node("voice", text: voice), Node("type", text: value(ticks).type)]
                    if short, figure % 3 == 0 { rest.append(ratio) }
                    rest.append(Node("staff", text: "\(staff + 1)"))
                    filled += ticks
                    if short, figure % 3 == 0, filled % beat == 0 { rest.append(Node("notations", [:], [Node("tuplet", ["type": "stop", "bracket": "no"])])) }
                    measure.children.append(Node("note", [:], rest))
                }
            }
            part.children.append(measure)
        }
        try Music.writeSigns(part, key.sharps)
        if !octaves.isEmpty { root.attributes["octaves"] = octaves.map(String.init).joined(separator: " ") }
        return Music(root: root)
    }

    /// Threes and sixes are written as twos and fours.
    private var ratio: Node { Node("time-modification", [:], [Node("actual-notes", text: "\(figure)"), Node("normal-notes", text: "\(figure * 2 / 3)")]) }

    private func value(_ ticks: Int) -> (type: String, dotted: Bool, beams: Int) {
        let beat = Piece.quarter, written = figure % 3 == 0 && ticks < beat ? ticks * 3 / 2 : ticks, dotted = written == 3 * beat, plain = dotted ? 2 * beat : written
        let (type, beams) = [4 * beat: ("whole", 0), 2 * beat: ("half", 0), beat: ("quarter", 0), beat / 2: ("eighth", 1), beat / 4: ("16th", 2), beat / 8: ("32nd", 3)][plain]!
        return (type, dotted, beams)
    }

    private func note(_ tone: Tone, lift: Int, chord: Bool, ticks: Int, voice: String, staff: Int, isLast: Bool, place: Int, index: Int, ends: Bool, begins: Bool) -> Node {
        let beat = Piece.quarter, node = Node("note", ["key": "\(tone.key)"])
        if chord { node.children.append(Node("chord")) }
        node.children.append(Node("pitch", [:], [Node("step", text: tone.letter), Node("alter", text: "\(tone.alter)"), Node("octave", text: "\(tone.step / 7 - lift)")]))
        node.children += [Node("duration", text: "\(ticks)"), Node("voice", text: voice)]
        let tuplet = figure % 3 == 0 && ticks < beat, value = value(ticks)
        node.children.append(Node("type", text: value.type))
        if value.dotted { node.children.append(Node("dot")) }
        if tuplet { node.children.append(ratio) }
        node.children.append(Node("staff", text: "\(staff + 1)"))
        if ticks < beat, !chord, !(isLast && place == 0) {
            for level in 1...value.beams {
                node.children.append(Node("beam", ["number": "\(level)"], text: place == 0 ? "begin" : place == figure - 1 || isLast ? "end" : "continue"))
            }
        }
        var marks: [Node] = []
        if !chord {
            if tuplet, place == 0 || place == figure - 1 { marks.append(Node("tuplet", ["type": place == 0 ? "start" : "stop", "bracket": "no"])) }
            switch touch {
            case .legato: if begins != ends { marks.append(Node("slur", ["type": begins ? "start" : "stop", "number": "\(staff + 1)"])) }
            case .pairs: if !isLast { marks.append(Node("slur", ["type": index % 2 == 0 ? "start" : "stop", "number": "\(staff + 1)"])) }
            case .plain, .staccato: break
            }
            var signs: [Node] = []
            if touch == .staccato, !isLast { signs.append(Node("staccato")) }
            if accent > 0, index % accent == 0 { signs.append(Node("accent")) }
            if !signs.isEmpty { marks.append(Node("articulations", [:], signs)) }
        }
        if !marks.isEmpty { node.children.append(Node("notations", [:], marks)) }
        return node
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
            notes += part.notes.map { Note(key: $0.key, start: $0.start + start, end: $0.end + start, staff: $0.staff, voice: $0.voice, touch: $0.touch) }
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
                     shapes: line.shapes.map { Shape(note: moved($0.note), curved: $0.curved, points: $0.points.map { CGPoint(x: $0.x, y: $0.y + CGFloat(down)) }) })
            }
            signs += part.signs.map { Sign(kind: $0.kind, staff: $0.staff, start: $0.start + start, end: $0.end + start) }
            ticks += part.ticks
        }
        self.init(exercise: parts[0].exercise, key: parts[0].key, beats: parts[0].beats, unit: parts[0].unit, upbeat: 0, ticks: ticks, notes: notes, lines: lines, signs: signs)
    }
}
