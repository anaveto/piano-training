import Foundation

/// What the hand has to do in passages of real pieces, as Theory asks about it: where a note wants to go, how an ornament is played, what a sign or a word means
/// (tools/make-hand-passages.py).
extension Sheet {
    struct Struck { let tick: Int, bar: Int, voice: Int, event: Int, pitch: Pitch }

    /// The notes of one hand that begin at a tick, from the lowest one up.
    func struck(at tick: Int, staff: Int) -> [Struck] {
        guard let bar = bar(at: tick) else { return [] }
        let here = tick - begins[bar]
        let all: [Struck] = bars[bar].voices.enumerated().flatMap { number, voice in
            zip(voice.events, Self.starts(voice.events, bar: ticks(of: bar))).enumerated().filter { !$0.element.0.isGrace && $0.element.1 == here }.flatMap { place, own in
                own.0.pitches.filter { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }.map { Struck(tick: here, bar: bar, voice: number, event: place, pitch: $0) }
            }
        }
        return all.sorted { $0.pitch.key < $1.pitch.key }.reduce(into: []) { if $0.last?.pitch.key != $1.pitch.key { $0.append($1) } }
    }
}

extension Question {
    /// A question on a note, an ornament, a sign or a word of an extract.
    mutating func ask(_ row: ExampleBook.Row, _ extract: Int) -> Bool {
        let rest = Quiz.rest(item), more = row.more
        guard var sheet = try? Library.shared.sheet(extract, in: example!.key) else { return false }
        func written(_ pitch: Sheet.Pitch) -> Written { Written(step: pitch.step, alter: pitch.alter) }
        func spoken(_ line: [[Written]]) -> String { line.map { $0.map(Chord.name).joined(separator: "+") }.joined(separator: " ") }
        // The note is named by its hand and by its place among those that begin with it.
        var own: Sheet.Struck?
        if more.count > 2, let staff = more[1] as? Int, let rank = more[2] as? Int {
            let notes = sheet.struck(at: row.from, staff: staff)
            guard notes.indices.contains(rank) else { return false }
            own = notes[rank]
            example!.only = (staff, [notes[rank].pitch.key])
        }
        switch kind {
        case .goes:
            guard let own, let step = more[3] as? Int, let end = more[4] as? Int, let chord = more.last as? String, let part = rest.split(separator: ":").last.map(String.init) else { return false }
            let from = written(own.pitch), to = Self.above(from, step.signum(), step)
            (example!.stop, example!.end, example!.tones, answer) = (row.to, end, [to.key % 12], [[to]])
            asks = "The coloured note wants to go on. Play the note that it leads to"
            says = "\(Chord.name(from)), the \(part == "leading" ? "leading note" : "seventh") of \(chord), goes \(step > 0 ? "up" : "down") to \(Chord.name(to))"
            return true
        case .ornament:
            guard let own else { return false }
            let event = sheet.bars[own.bar].voices[own.voice].events[own.event], main = [written(own.pitch)]
            let small = sheet.bars[own.bar].voices[own.voice].events[..<own.event].reversed().prefix { $0.isGrace }.reversed().flatMap(\.pitches).map { [written($0)] }
            func near(_ up: Bool) -> [Written] { [written(sheet.neighbour(of: own.pitch, up, event, bar: own.bar, tick: own.tick))] }
            let above = near(true), below = near(false)
            var lines: [[[Written]]] = switch rest {
            case "trill": [[main, above, main, above], [above, main, above, main]]
            case "short": [[main, above, main], [above, main, above]]
            case "mordent": [[main, below, main]]
            case "turn": [[above, main, below, main]]
            case "inverted-turn": [[below, main, above, main]]
            case "delayed-turn": [[main, above, main, below, main]]
            case "rolled": [event.pitches.map { [written($0)] }.sorted { $0[0].key < $1[0].key }]
            default: small.isEmpty ? [] : [small + [main]]
            }
            // Bach and his time begin on the note above.
            if lines.count > 1, more[3] as? Int == 1 { lines.reverse() }
            guard let first = lines.first, first.count > 1 else { return false }
            // The note below may be a leading note, a half step away.
            let raised = [Written(step: below[0].step, alter: below[0].alter + 1)], isWide = main[0].key - below[0].key == 2
            (answer, isLine) = (first, true)
            ways = Array(lines.dropFirst()) + (isWide ? lines.filter { $0.contains(below) && rest != "rolled" && small.isEmpty }.map { $0.map { $0 == below ? raised : $0 } } : [])
            if rest == "rolled" { example!.only!.keys = Set(event.pitches.map(\.key)) }
            asks = rest == "rolled" ? "Play the coloured chord as its sign asks, one note after the other" : ["crushed", "leaning", "several"].contains(rest) ? "Play the coloured note, with the small notes before it"
                : lines.count > 1 ? "How does the ornament at the coloured note begin? Play its first \(first.count == 3 ? "three" : "four") notes" : "Play the ornament at the coloured note, \(first.count == 3 ? "three" : first.count == 4 ? "four" : "five") notes"
            says = Quiz.name(item)! + ": " + spoken(first) + (rest == "crushed" ? ", the small note as short as possible" : rest == "leaning" ? ", the small note on the beat in older music, often just before it in later music" : "")
        case .sign where Sheet.Octaves.names[rest] != nil:
            guard let own, let staff = more[1] as? Int, let from = more[3] as? Int, let to = more[4] as? Int, let up = Sheet.Octaves.names[rest] else { return false }
            let begins = sheet.begins
            for bar in sheet.bars.indices {
                let whole = sheet.ticks(of: bar), first = max(0, from - begins[bar]), last = min(whole, to - begins[bar])
                if first < last { sheet.bars[bar].octaves = [Sheet.Octaves(staff: staff, from: first, to: last == whole ? nil : last, up: up)] }
            }
            (answer, isExact) = ([[written(own.pitch)]], true)
            (asks, says) = ("Play the coloured note in the octave in which it sounds", "\(rest): an octave \(up > 0 ? "higher" : "lower") than it stands")
        case .sign, .word:
            guard let begin = sheet.bar(at: row.from), let (all, right) = Quiz.meanings(for: rest) else { return false }
            let here = row.from - sheet.begins[begin]
            if kind == .word {
                guard let text = more[1] as? String else { return false }
                sheet.bars[begin].signs = (sheet.bars[begin].signs ?? []) + [Sheet.Sign(name: "words", staff: 0, tick: here, text: text, isAbove: true)]
                asks = "What does “\(text)” ask for?"
            } else if let own {
                guard sheet.bars[own.bar].voices[own.voice].events[own.event].marks.contains(rest) else { return false }
                asks = "What does the sign at the coloured note ask for?"
            } else {
                guard sheet.bars[begin].signs?.contains(where: { $0.tick == here && $0.name == (rest == "pedal" ? "pedal start" : rest) }) == true else { return false }
                asks = "What does the sign ask for that begins at the coloured notes?"
            }
            (choices, answer, says) = (all, [[Written(key: Self.keys[right])]], Quiz.name(item)! + ": " + all[right].prefix(1).lowercased() + all[right].dropFirst())
        default: return false
        }
        example!.sheet = sheet
        return true
    }
}

extension Sheet.Octaves {
    /// The lines that Theory asks for, and by how many octaves their notes sound higher than they stand.
    static let names = ["8va": 1, "8vb": -1]
}
