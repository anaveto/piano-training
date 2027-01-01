import Foundation

// The technical tests of the syllabus (Syllabus.swift) as exercises: the notes and fingers that the app's own scales and chords do not have, and what comes one after the other in a test.

extension Drill {
    /// What makes an exercise a technical test.
    struct Exam: Codable, Hashable {
        /// `steps`: a triad on each note of the scale. `Full`: chords of four notes, the lowest one doubled at the octave.
        enum Shape: String, Codable, CaseIterable {
            case pentascale, scale, contrary, third, sixth, formula, octaves, brokenOctaves, steps, brokenSteps, solid, solidFull, broken, brokenFull, alternate, alternateFull, arpeggio
            /// The app's own form that is nearest to it.
            var form: Form {
                switch self {
                case .pentascale: .five
                case .scale, .contrary, .third, .sixth, .formula, .arpeggio: .run
                case .octaves: .octaves
                case .brokenOctaves: .brokenOctaves
                case .steps, .solid: .solid
                case .solidFull: .full
                case .brokenSteps, .broken, .brokenFull, .alternate, .alternateFull: .broken
                }
            }
            /// Made of the notes of one chord.
            var isChord: Bool { [.solid, .solidFull, .broken, .brokenFull, .alternate, .alternateFull, .arpeggio].contains(self) }
            var isFull: Bool { [.solidFull, .brokenFull, .alternateFull].contains(self) }
            /// The notes of a position one by one.
            var isBroken: Bool { form == .broken }
        }
        /// The chords at its end, in halves.
        enum Close: String, Codable, CaseIterable { case fifth = "I–V–I", fourth = "I–IV–V–I", cadential = "I–IV–V6/4–5/3–I", long = "I–vi–IV–V6/4–V8–7–I"
            var inMinor: String { [.fifth: "i–V–i", .fourth: "i–iv–V–i", .cadential: "i–iv–V6/4–5/3–i", .long: "i–VI–iv–V6/4–V8–7–i"][self]! }
        }

        var shape: Shape
        /// Each hand by itself, first the right one, then the left one.
        var isApart = false
        /// A quarter rest after each chord.
        var rests = false
        /// An arpeggio from each note of the chord in turn: the root position, then the inversions.
        var inverts = false
        /// Another scale on the same note after the first one.
        var next: String?
        var close: Close?
    }

    /// The name of a test after its notes: "scale-2-apart". Note values and rests are no part of it.
    var testName: String? {
        guard let exam else { return nil }
        return [exam.shape.rawValue, exam.next, touch == .staccato ? "staccato" : nil, exam.inverts ? "inverted" : nil, exam.close.map { "\($0)" }, "\(octaves)", exam.isApart ? "apart" : "both"].compactMap { $0 }.joined(separator: "-")
    }

    /// Notes or chords to a beat: with a rest after each chord there is one on every second beat.
    var perBeat: Double { exam?.rests == true ? 0.5 : Double(figure) }

    /// The key in which a test is written. A chromatic scale is the same in a major and a minor key on the same note.
    func written(in key: MusicKey) -> MusicKey {
        guard exam != nil, key.isMinor, !source.isMinor else { return key }
        func first(_ key: MusicKey) -> Int { Self.pitch(of: Self.tonic(key)) }
        return Syllabus.keys.first { !$0.isMinor && first($0) == first(key) }!
    }
    private static func tonic(_ key: MusicKey) -> (letter: Int, alter: Int) { tonic(key.sharps, Material.named[key.isMinor ? "minor" : "major"]!) }

    // MARK: Its words

    func name(_ exam: Exam) -> String {
        let kinds = source.isMinor ? ", " + [material, exam.next].compactMap { $0.map { $0 == "minor" ? "natural" : $0 } }.joined(separator: " and ") : ""
        let scale = material == "chromatic" ? "Chromatic scale" : "Scale", chords = source.steps.count > 3 ? source.name + "s" : exam.shape.isFull ? "Four-note chords" : "Triads"
        return switch exam.shape {
        case .pentascale: touch.rawValue + " pentascale"
        case .scale: scale + kinds
        case .contrary: scale + " in contrary motion" + kinds
        case .third: scale + " a third apart"
        case .sixth: scale + " a sixth apart"
        case .formula: "Formula pattern"
        case .octaves: scale + " in octaves" + kinds
        case .brokenOctaves: scale + " in broken octaves" + kinds
        case .steps: "Solid triads on every step"
        case .brokenSteps: "Broken triads on every step"
        case .solid, .solidFull: chords + ", solid"
        case .broken, .brokenFull: chords + ", broken"
        case .alternate, .alternateFull: chords + ", alternate notes"
        case .arpeggio: source.steps.count > 3 ? source.name + " arpeggio" : "Arpeggio"
        }
    }
    /// "A minor scale, harmonic and melodic", by the key, also where the chord is built on another note of it.
    func title(_ exam: Exam, in key: MusicKey) -> String {
        let name = name(exam)
        return Self.name(of: Self.tonic(written(in: key))) + " " + (material == "chromatic" ? "" : key.isMinor ? "minor " : "major ") + name.prefix(1).lowercased() + name.dropFirst()
    }
    func details(_ exam: Exam) -> [String] {
        [exam.isApart ? "each hand alone, first the right one" : "", exam.shape == .pentascale ? "" : octaves == 1 ? "1 octave" : "\(octaves) octaves", exam.inverts ? "root position and inversions" : "",
         exam.rests ? "a rest after each chord" : "", exam.close.map { "at the end " + (source.isMinor ? $0.inMinor : $0.rawValue) } ?? ""].filter { !$0.isEmpty }
    }
    func help(_ exam: Exam) -> String {
        switch exam.shape {
        case .pentascale: "The first five notes of the scale, a finger on each, up and down, then the chord of the key."
        case .steps: "A triad on each note of the scale, all its notes together, one octave upward."
        case .brokenSteps: "A triad on each note of the scale, its notes one after the other, one octave upward."
        case .formula: "Both hands go up together, away from each other and back, up and down together, away from each other and back once more, and down."
        case .broken, .brokenFull: "The notes of the chord one after the other, then the same in its next position; the highest position goes up and down."
        case .alternate, .alternateFull: "The notes of each position in the order first, third, second, fourth, and down again the same way back."
        // "May be substituted … for students with small hands": the syllabus, pages 77 and 86.
        case .solidFull: Form.full.about + " On level 9 the syllabus lets a small hand play them broken, in alternate notes, instead; that comes as an exercise of its own."
        case .octaves: Form.octaves.about + " The syllabus lets a small hand play broken octaves instead; they come as an exercise of their own."
        // Pages 19 and 24: C major alone.
        case .contrary: exam.shape.form.about + " The syllabus asks contrary motion in C major alone; the other keys are added here."
        default: exam.shape.form.about
        }
    }

    // MARK: Its notes

    /// What a hand plays where the app's own exercise has other notes. `at`: the note so many steps from the first one; `chord`: the steps of a chord on it.
    func testLine(_ chord: [Int], left: Bool, _ at: (Int) -> Tone) -> [[Tone]]? {
        let places = 0...source.steps.count * range
        switch exam?.shape {
        case .pentascale: return [0, 1, 2, 3, 4, 3, 2, 1, 0].map { [at($0)] } + [[0, 2, 4].map(at)]
        case .formula: return formula(left).map { [at($0)] }
        case .steps: return places.map { place in chord.map { at(place + $0) } }
        case .solidFull:
            let up = places.map { place in chord.map { at(place + $0) } }
            return up + up.dropLast().reversed()
        case .brokenSteps: return places.flatMap { place in chord.map { [at(place + $0)] } }
        case .broken, .brokenFull, .alternate, .alternateFull:
            let order = [.alternate, .alternateFull].contains(exam!.shape) ? [0, 2, 1, 3].map { chord[$0] } : chord, up = places.flatMap { place in order.map { [at(place + $0)] } }
            return up + up.reversed()
        default: return nil
        }
    }

    /// Both hands up, away from each other and back, up, down, away and back, down: each way an octave, of four octaves two.
    private func formula(_ left: Bool) -> [Int] {
        let turns = (left ? [0, 1, 0, 1, 2, 1, 0, 1, 0] : [0, 1, 2, 1, 2, 1, 2, 1, 0]).map { $0 * range / 2 * source.steps.count }
        return zip(turns, turns.dropFirst()).flatMap { Array(stride(from: $0, to: $1, by: ($1 - $0).signum())) } + [0]
    }

    /// The fingers of a hand for them.
    func testFingers(_ staff: Int, _ line: [[Tone]], _ size: Int) -> [[Int]]? {
        guard let exam else { return nil }
        let left = staff == 1
        var solid = self
        (solid.exam, solid.form) = (nil, exam.shape.isFull ? .full : .solid)
        if exam.shape == .pentascale { return [1, 2, 3, 4, 5, 4, 3, 2, 1].map { [left ? 6 - $0 : $0] } + solid.fingers(staff, [line.last!]) }
        if exam.shape.isBroken {
            // Those of the whole position.
            return stride(from: 0, to: line.count, by: size).flatMap { first -> [[Int]] in
                let own = line[first..<first + size].map { $0[0] }, sorted = own.sorted { $0.key < $1.key }, all = solid.fingers(staff, [sorted])[0]
                return own.map { [all[sorted.firstIndex(of: $0)!]] }
            }
        }
        guard exam.shape == .formula else { return nil }
        // Those of the scale, whichever way it goes on; the outermost note has no thumb after it.
        let places = formula(left), own = Self.cycle(line.prefix(source.steps.count).map { $0[0].key }, left: left), end = left ? 0 : places.max()!
        var fingers = places.map { own[$0 % own.count] }
        for index in places.indices where places[index] == end && fingers[index] == 1 { fingers[index] = min(5, fingers[index > 0 ? index - 1 : 1] + 1) }
        if !left, fingers[0] == 4, fingers[1] == 1 { (fingers[0], fingers[fingers.count - 1]) = (2, 2) }
        return fingers.map { [$0] }
    }

    // MARK: One after the other

    /// What one hand plays from the beginning of a bar to the end of one: what it strikes, nothing for a rest, with lengths and fingers. `turns`: where a finger stands when only the turns are shown;
    /// `touched`: so many of them have the touch of the exercise.
    struct Stretch { var tones: [[Tone]], lengths: [Sheet.Length], fingers: [[Int]], turns: [Int], touched: Int? = nil }

    /// The parts of a test: each scale, each position of an arpeggio, each hand by itself. For both hands what they play in it.
    func stretches(in key: MusicKey) -> [(drill: Drill, hands: [Stretch])] {
        guard let exam else { return [] }
        let key = written(in: key)
        var parts: [(drill: Drill, base: Int, lines: [[[Tone]]])] = []
        for scale in [material, exam.next].compactMap({ $0 }) { for first in exam.inverts ? Array(source.steps.indices) : [start] { for hands in exam.isApart ? [0, 1] : [2] {
            var own = self
            (own.material, own.start, own.hands) = (scale, first, hands)
            let placed = own.placed(in: key)
            parts.append((own, placed.base, placed.hands))
        } } }
        if exam.inverts {
            // Each position begins less than an octave above the root position, all of them an octave lower where the keyboard ends.
            func low(_ part: Int) -> Int { parts[part].lines[0].joined().map(\.key).min()! }
            func move(_ part: Int, _ octaves: Int) { parts[part].lines = parts[part].lines.map { $0.map { $0.map { Tone(step: $0.step + 7 * octaves, alter: $0.alter) } } } }
            for part in parts.indices.dropFirst() { move(part, Int((Double(low(0) - low(part)) / 12).rounded(.up))) }
            if parts.contains(where: { $0.lines.joined().joined().contains { $0.key > 108 } }) { parts.indices.forEach { move($0, -1) } }
        }
        return parts.map { own, base, lines in
            var hands = lines.enumerated().map { staff, line in line.isEmpty ? Stretch(tones: [], lengths: [], fingers: [], turns: []) : own.stretch(staff, line, base, key) }
            // The other hand rests, bar by bar.
            let bars = Int((hands.map { $0.lengths.reduce(0) { $0 + $1.ticks } }.max()! / 1920).rounded())
            for staff in 0...1 where lines[staff].isEmpty { hands[staff] = Stretch(tones: Array(repeating: [], count: bars), lengths: Array(repeating: Sheet.Length(type: 1), count: bars), fingers: Array(repeating: [], count: bars), turns: []) }
            return (own, hands)
        }
    }

    private func stretch(_ staff: Int, _ line: [[Tone]], _ base: Int, _ key: MusicKey) -> Stretch {
        let exam = exam!, quarter = Sheet.Length(), half = Sheet.Length(type: 2)
        var out = Stretch(tones: line, lengths: timed(line.count), fingers: fingers(staff, line), turns: numbers(staff, line, .turns).map(\.0))
        if exam.shape == .pentascale { (out.lengths, out.turns, out.touched) = (timed(9).dropLast() + [half, half], Array(0..<5) + [9], 9) }
        if exam.rests {
            out = Stretch(tones: line.flatMap { [$0, []] }, lengths: Array(repeating: quarter, count: 2 * line.count), fingers: out.fingers.flatMap { [$0, []] }, turns: out.turns.map { 2 * $0 })
        }
        if let close = exam.close {
            if !exam.shape.isBroken { out.lengths[line.count - 1] = half }
            var scale = Drill()
            scale.material = source.isMinor ? "harmonic" : "major"
            func add(_ steps: [Int], _ length: Sheet.Length, _ fingers: [Int]? = nil) {
                let tones = steps.map { scale.tone($0, key.sharps, base: base) }
                out.turns.append(out.tones.count)
                out.tones.append(tones); out.lengths.append(length); out.fingers.append(fingers ?? Self.shape(tones.map(\.key), left: false))
            }
            for (chord, low, finger) in Self.closes[close]! {
                if staff == 1 { add([low], half, [finger]) } else if chord == Self.seventh { add(Self.fifth, quarter); add([3], quarter, [2]) } else { add(chord, half) }
            }
        }
        // The last chord lasts to the end of its bar, unless its length is asked for; else a rest does.
        let end = Int(out.lengths.reduce(0) { $0 + $1.ticks }.rounded()), rest = (1920 - end % 1920) % 1920
        if rest > 0 {
            if exam.close != nil { out.lengths[out.lengths.count - 1] = .filling(rest + 960) } else { out.tones.append([]); out.lengths.append(.filling(rest)); out.fingers.append([]) }
        }
        return out
    }

    /// The chords at the end by the steps of the scale from the note on which the right hand began: those of the right hand, the bass note and its finger. As on page 105, but the last one with its bass an octave
    /// lower: there the left hand would begin on the key that the right one has just left. After four-note chords the thumb takes the first bass note, an octave above the last note of the little finger.
    private static let closes: [Exam.Close: [(chord: [Int], low: Int, finger: Int)]] = [
        .fifth: [(first, -7, 5), (fifth, -3, 1), (first, -7, 5)],
        .fourth: [(first, -7, 1), (fourth, -4, 2), (fifth, -3, 1), (first, -7, 5)],
        .cadential: [(first, -7, 1), (fourth, -4, 2), (first, -3, 1), (fifth, -3, 1), (first, -7, 5)],
        .long: [(first, -7, 1), (sixth, -9, 2), (fourth, -11, 3), (first, -10, 2), (seventh, -10, 1), (first, -14, 5)]]
    private static let first = [2, 4, 7], fourth = [3, 5, 7], fifth = [1, 4, 6], sixth = [2, 5, 7]
    /// The fifth step's chord, whose root goes down to the seventh.
    private static let seventh = [1, 4, 6, 3]

    /// The fingers that stand at the notes of a hand, by their place in all that it plays. Those of a test go part by part: in the whole line a hand rests while the other one plays.
    func numbers(_ staff: Int, in key: MusicKey, _ show: Technique.Fingers) -> [(Int, [Int])] {
        guard exam != nil else { return show == .none ? [] : numbers(staff, hands(in: key)[staff], show) }
        var from = 0
        return stretches(in: key).flatMap { _, hands -> [(Int, [Int])] in
            let own = hands[staff]
            defer { from += own.tones.count }
            return show == .none ? [] : (show == .turns ? own.turns : Array(own.fingers.indices)).filter { !own.fingers[$0].isEmpty }.map { (from + $0, own.fingers[$0]) }
        }
    }
}
