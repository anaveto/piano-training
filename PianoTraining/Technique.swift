import Foundation

/// What a technical exercise is made of: the notes of a scale or a chord by their steps from the tonic.
struct Material: Identifiable {
    enum Group: String, CaseIterable { case scales = "Scales", modes = "Modes", pentatonic = "Pentatonic and blues", symmetric = "Symmetric", triads = "Triads", sevenths = "Seventh chords" }
    let id: String
    let name: String
    let group: Group
    /// Step from 0, and its sign against the major scale on the same tonic: (2, -1) is the minor third. Going down it may differ.
    let steps: [(step: Int, alter: Int)]
    var down: [(step: Int, alter: Int)]?
    /// Where the tonic lies in the key signature, in fifths from the major tonic: 0 major, 3 minor, 2 Dorian and so on.
    let fifths: Int
    /// 1 to 10, as the Royal Conservatory's lists and the books place it.
    let level: Double
    var isMinor: Bool { steps.contains { $0 == (2, -1) } }
    var isChord: Bool { group == .triads || group == .sevenths }

    private init(_ id: String, _ name: String, _ group: Group, _ steps: String, down: String? = nil, fifths: Int, _ level: Double) {
        /// "1 2 b3 #4 bb7"
        func read(_ text: String) -> [(step: Int, alter: Int)] {
            text.split(separator: " ").map { part in
                (Int(part.filter(\.isNumber))! - 1, part.filter { $0 == "#" }.count - part.filter { $0 == "b" }.count)
            }
        }
        (self.id, self.name, self.group, self.steps, self.down, self.fifths, self.level) = (id, name, group, read(steps), down.map(read), fifths, level)
    }

    static let all: [Material] = [
        Material("major", "Major", .scales, "1 2 3 4 5 6 7", fifths: 0, 1),
        Material("minor", "Natural minor", .scales, "1 2 b3 4 5 b6 b7", fifths: 3, 1.5),
        Material("harmonic", "Harmonic minor", .scales, "1 2 b3 4 5 b6 7", fifths: 3, 1.5),
        Material("melodic", "Melodic minor", .scales, "1 2 b3 4 5 6 7", down: "1 2 b3 4 5 b6 b7", fifths: 3, 2),
        Material("chromatic", "Chromatic", .scales, "1 #1 2 #2 3 4 #4 5 #5 6 #6 7", down: "1 b2 2 b3 3 4 b5 5 b6 6 b7 7", fifths: 0, 3),
        Material("dorian", "Dorian", .modes, "1 2 b3 4 5 6 b7", fifths: 2, 4),
        Material("phrygian", "Phrygian", .modes, "1 b2 b3 4 5 b6 b7", fifths: 4, 5),
        Material("lydian", "Lydian", .modes, "1 2 3 #4 5 6 7", fifths: -1, 4.5),
        Material("mixolydian", "Mixolydian", .modes, "1 2 3 4 5 6 b7", fifths: 1, 4),
        Material("locrian", "Locrian", .modes, "1 b2 b3 4 b5 b6 b7", fifths: 5, 5.5),
        Material("jazz", "Jazz minor", .modes, "1 2 b3 4 5 6 7", fifths: 3, 5),
        Material("lydianDominant", "Lydian dominant", .modes, "1 2 3 #4 5 6 b7", fifths: 0, 6),
        Material("locrian2", "Locrian ♮2", .modes, "1 2 b3 4 b5 b6 b7", fifths: 3, 6.5),
        Material("altered", "Altered", .modes, "1 b2 b3 b4 b5 b6 b7", fifths: 5, 7),
        Material("majorPentatonic", "Major pentatonic", .pentatonic, "1 2 3 5 6", fifths: 0, 3),
        Material("minorPentatonic", "Minor pentatonic", .pentatonic, "1 b3 4 5 b7", fifths: 3, 3),
        Material("minor6Pentatonic", "Minor 6 pentatonic", .pentatonic, "1 b3 4 5 6", fifths: 3, 5),
        Material("hirajoshi", "Hirajoshi", .pentatonic, "1 2 b3 5 b6", fifths: 3, 5),
        Material("kumoi", "Kumoi", .pentatonic, "1 2 b3 5 6", fifths: 3, 5),
        Material("minorBlues", "Minor blues", .pentatonic, "1 b3 4 #4 5 b7", down: "1 b3 4 b5 5 b7", fifths: 3, 3.5),
        Material("majorBlues", "Major blues", .pentatonic, "1 2 #2 3 5 6", down: "1 2 b3 3 5 6", fifths: 0, 4),
        Material("bebop", "Bebop dominant", .pentatonic, "1 2 3 4 5 6 b7 7", fifths: 0, 6),
        Material("wholeTone", "Whole tone", .symmetric, "1 2 3 #4 #5 b7", fifths: 0, 5),
        Material("wholeHalf", "Whole-half diminished", .symmetric, "1 2 b3 4 b5 b6 6 7", fifths: 3, 7),
        Material("halfWhole", "Half-whole diminished", .symmetric, "1 b2 b3 3 #4 5 6 b7", fifths: 0, 7),
        Material("augmentedScale", "Augmented", .symmetric, "1 #2 3 5 #5 7", fifths: 0, 7),
        Material("M", "Major triad", .triads, "1 3 5", fifths: 0, 1.5),
        Material("m", "Minor triad", .triads, "1 b3 5", fifths: 3, 1.5),
        Material("dim", "Diminished triad", .triads, "1 b3 b5", fifths: 3, 3.5),
        Material("aug", "Augmented triad", .triads, "1 3 #5", fifths: 0, 4),
        Material("7", "Dominant seventh", .sevenths, "1 3 5 b7", fifths: 0, 4),
        Material("dim7", "Diminished seventh", .sevenths, "1 b3 b5 bb7", fifths: 3, 4.5),
        Material("maj7", "Major seventh", .sevenths, "1 3 5 7", fifths: 0, 5),
        Material("m7", "Minor seventh", .sevenths, "1 b3 5 b7", fifths: 3, 5),
        Material("m7b5", "Half-diminished seventh", .sevenths, "1 b3 b5 b7", fifths: 3, 5.5),
        Material("mMaj7", "Minor with major seventh", .sevenths, "1 b3 5 7", fifths: 3, 6),
    ]
    static let named = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// One technical exercise as it is set: what, how, and in what rhythm. Written for a key by `piece` (TechniqueNotation.swift).
struct Drill: Codable, Hashable {
    enum Form: String, Codable, CaseIterable {
        case run = "Scale or arpeggio", solid = "Block chords", broken = "Broken chords", octaves = "Octaves", brokenOctaves = "Broken octaves"
    }
    enum Motion: String, Codable, CaseIterable { case octave = "An octave apart", third = "A tenth apart", sixth = "A sixth apart", contrary = "Contrary" }
    enum Touch: String, Codable, CaseIterable { case plain = "As written", legato = "Legato", staccato = "Staccato", pairs = "Two-note slurs" }

    var material = "major"
    var form = Form.run
    /// 0 right, 1 left, 2 both.
    var hands = 2
    var motion = Motion.octave
    var octaves = 2
    /// The note of the scale or chord that it begins on and turns at.
    var start = 0
    /// Notes to a beat: 1, 2, 3, 4, 6 or 8.
    var figure = 2
    var touch = Touch.plain
    /// An accent on every so many notes; 0 for none.
    var accent = 0

    var source: Material { Material.named[material]! }

    /// The key signatures that it can have, major or minor ones; a mode has that of the scale it is a part of.
    var keys: [MusicKey] { (0..<15).map { MusicKey(rawValue: $0 + (source.isMinor ? 15 : 0)) } }

    var name: String {
        let own = source, chord = own.isChord
        let what = switch form {
        case .run: chord ? own.name.replacingOccurrences(of: " triad", with: "") + " arpeggio" : own.group == .modes || own.group == .scales || own.group == .symmetric ? own.name + " scale" : own.name
        case .solid: chord ? own.name + ", block chords" : own.name + ", sevenths on every step"
        case .broken: own.name + (chord ? ", broken chords" : ", broken sevenths on every step")
        case .octaves: own.name + " in octaves"
        case .brokenOctaves: own.name + " in broken octaves"
        }
        return what
    }

    /// A tone as it is written: letters counted from C0, and the sign.
    struct Tone: Hashable {
        let step: Int, alter: Int
        var key: Int { 12 * (step / 7 + 1) + [0, 2, 4, 5, 7, 9, 11][step % 7] + alter }
        var letter: String { ["C", "D", "E", "F", "G", "A", "B"][step % 7] }
    }

    /// The tonic for a signature: its letter 0 to 6 and its sign.
    static func tonic(_ sharps: Int, _ material: Material) -> (letter: Int, alter: Int) {
        let place = sharps + 1 + material.fifths       // F is 0
        let letter = [3, 0, 4, 1, 5, 2, 6][((place % 7) + 7) % 7]
        return (letter, Int((Double(place) / 7).rounded(.down)))
    }

    /// "F♯ Dorian scale": by the note that it is built on.
    func title(in key: MusicKey) -> String {
        let proper = ["Dorian", "Phrygian", "Lydian", "Mixolydian", "Locrian", "Hirajoshi", "Kumoi"].contains { name.hasPrefix($0) }
        return Self.name(of: Self.tonic(key.sharps, source)) + " " + (proper ? name : name.prefix(1).lowercased() + name.dropFirst())
    }

    static func name(of tonic: (letter: Int, alter: Int)) -> String {
        ["C", "D", "E", "F", "G", "A", "B"][tonic.letter] + String(repeating: tonic.alter < 0 ? "♭" : "♯", count: abs(tonic.alter))
    }

    static func pitch(of tonic: (letter: Int, alter: Int)) -> Int { (([0, 2, 4, 5, 7, 9, 11][tonic.letter] + tonic.alter) % 12 + 12) % 12 }

    /// Its signatures for the chosen keys, each of which stands for its first note: F♯m for F♯ Dorian.
    func keys(for chosen: Set<MusicKey>) -> [MusicKey] {
        let plain = Material.named[source.isMinor ? "minor" : "major"]!, tonics = (0..<15).map { Self.tonic($0 - 7, plain) }
        let open = tonics.enumerated().filter { chosen.contains(MusicKey(rawValue: $0.offset + (source.isMinor ? 15 : 0))) }.map(\.element)
        return keys.filter { key in
            let own = Self.tonic(key.sharps, source)
            // One that no key is written as, such as G♯ Phrygian's in flats, goes with the one that sounds the same.
            return tonics.contains { $0 == own } ? open.contains { $0 == own } : open.contains { Self.pitch(of: $0) == Self.pitch(of: own) }
        }
    }

    /// The notes of the material upward from the tonic in this octave, `number` counting through the octaves.
    private func tone(_ number: Int, _ sharps: Int, base: Int, down: Bool = false) -> Tone {
        let own = source, steps = down ? own.down ?? own.steps : own.steps, count = steps.count
        let octave = Int((Double(number) / Double(count)).rounded(.down)), (step, alter) = steps[number - octave * count]
        let (letter, sign) = Self.tonic(sharps, own), written = base * 7 + letter + step + 7 * octave
        // The sign that the major scale on this tonic has on that letter.
        let place = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: letter)! + 7 * sign, major = place - 1
        let order = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: written % 7)!
        let usual = Int((Double(major - order + 6) / 7).rounded(.down))
        return Tone(step: written, alter: usual + alter)
    }

    /// The tones of a chord from any of them on: its inversions; in a scale of seven notes the seventh chord on every step.
    private var chord: [Int] { source.isChord ? Array(source.steps.indices) : [0, 2, 4, 6] }

    /// The forms that make sense for this material.
    static func forms(_ material: Material) -> [Form] { material.isChord || material.steps.count == 7 ? Form.allCases : [.run, .octaves, .brokenOctaves] }

    /// What one hand plays: groups of tones struck together, one after the other.
    private func line(_ sharps: Int, base: Int, upward: Bool, shift: Int = 0) -> [[Tone]] {
        let count = source.steps.count, top = count * range
        func at(_ number: Int, _ down: Bool) -> Tone { tone(number + start + shift, sharps, base: base, down: down) }
        let sign = upward ? 1 : -1, there = (0...top).map { (sign * $0, !upward) }, back = (0..<top).reversed().map { (sign * $0, upward) }
        switch form {
        case .run: return (there + back).map { [at($0.0, $0.1)] }
        case .octaves: return (there + back).map { [at($0.0, $0.1), at($0.0 + count, $0.1)] }
        case .brokenOctaves: return (there + back).flatMap { [[at($0.0, $0.1)], [at($0.0 + count, $0.1)]] }
        case .solid: return (there + back).map { place in chord.map { at(place.0 + $0, place.1) } }
        case .broken:
            return there.dropLast().flatMap { place in chord.map { [at(place.0 + $0, false)] } } + there.dropFirst().reversed().flatMap { place in chord.reversed().map { [at(place.0 + $0, true)] } } + [[at(0, false)]]
        }
    }
}

extension Drill {
    /// How far the other hand begins from the tonic in thirds and sixths apart, in tones of the scale or chord.
    private var third: Int { source.steps.count > 5 ? 2 : 1 }

    /// Octaves, as many as the keyboard has for both hands.
    var range: Int { motion == .contrary && hands == 2 ? min(octaves, form == .run ? 3 : 2) : octaves }

    /// The tones of the right and the left hand; nothing for a hand that rests.
    func hands(in key: MusicKey) -> [[[Tone]]] {
        let letter = Self.tonic(key.sharps, source).letter
        var base = range > 2 ? 3 : letter > 3 ? 3 : 4
        func both(_ base: Int) -> [[[Tone]]] {
            let right = line(key.sharps, base: base, upward: true, shift: motion == .third && hands == 2 ? third : 0)
            let left = motion == .contrary && hands == 2 ? line(key.sharps, base: base - (form == .run ? 0 : 1), upward: false)
                : line(key.sharps, base: base - 1, upward: true, shift: motion == .sixth && hands == 2 ? third : 0)
            return [hands == 1 ? [] : right, hands == 0 ? [] : left]
        }
        while both(base).joined().joined().contains(where: { $0.key > 108 }) { base -= 1 }
        while both(base).joined().joined().contains(where: { $0.key < 21 }) { base += 1 }
        return both(base)
    }
}

// MARK: Fingers

extension Drill {
    /// The finger, 1 for the thumb, of each note of a scale or an arpeggio that goes on over the octaves. The thumb takes white
    /// keys, the tonic first; the fourth finger takes a black one if it can. That gives the usual fingering of all major and
    /// minor scales and of all arpeggios.
    static func cycle(_ keys: [Int], left: Bool) -> [Int] {
        let count = keys.count
        func black(_ key: Int) -> Bool { [1, 3, 6, 8, 10].contains((key % 12 + 12) % 12) }
        if count == 12 {
            return keys.map { black($0) ? 3 : [left ? 4 : 5, left ? 11 : 0].contains($0 % 12) ? 2 : 1 }
        }
        func key(_ number: Int) -> Int { keys[number % count] + 12 * (number / count) }
        var best = (cost: Double.infinity, fingers: [Int]())
        for set in 1..<(1 << count) {
            let thumbs = (0..<count).filter { set >> $0 & 1 == 1 }
            var cost = black(keys[0]) && !keys.allSatisfy(black) || thumbs.contains(0) ? 0.0 : 10, fingers = Array(repeating: 0, count: count)
            for (index, thumb) in thumbs.enumerated() {
                // The right hand's group goes from its thumb up to the next one, the left hand's from the one before up to it.
                let next = index + 1 < thumbs.count ? thumbs[index + 1] : thumbs[0] + count
                let group = left ? (thumb + 1...next).reversed().map { $0 } : Array(thumb..<next)
                guard group.count <= 4 else { cost = .infinity; break }
                cost += (black(key(group[0])) ? 100 : 0) + 12 + (count > 4 ? group.count < 2 ? 120 : group.count < 3 ? 8 : 0 : 0) + (group.count == 2 && group[0] % count == 0 ? 0.5 : 0)
                if group.count == 4, count > 4 { cost += (black(key(group[3])) ? 0 : 3) + (group[0] % count == 0 ? 0.5 : 0) }
                if count <= 4 { cost += 0.3 * Double(abs(key(group.last!) - key(group[0]))) }
                for (finger, number) in group.enumerated() { fingers[number % count] = finger + 1 }
                if count == 3, group.count == 3 {
                    // Over a fourth it is the fourth finger; the left hand's third one takes a black key a major third up.
                    let last = group[2], before = key(last + count) - key(last + count - 1), wide = abs(key(last) - key(group[1])) >= 5
                    fingers[last % count] = wide || left && !(before >= 4 && black(key(last))) ? 4 : 3
                }
            }
            if cost < best.cost { best = (cost, fingers) }
        }
        return best.fingers
    }

    /// For the tones of a chord, from the lowest up.
    static func shape(_ keys: [Int], left: Bool) -> [Int] {
        if keys.count == 4 { return left ? [5, 3, 2, 1] : [1, 2, 3, 5] }
        let wide = left ? keys[1] - keys[0] : keys[2] - keys[1]
        return left ? [5, wide >= 5 ? 2 : 3, 1] : [1, wide >= 5 ? 2 : 3, 5]
    }

    /// The fingers of a hand for all that it plays.
    func fingers(_ staff: Int, _ line: [[Tone]]) -> [[Int]] {
        let left = staff == 1, count = source.steps.count
        func outer(_ tone: Tone) -> Int { tone.alter == 0 ? 5 : 4 }
        switch form {
        case .octaves: return line.map { left ? [outer($0[0]), 1] : [1, outer($0[1])] }
        case .brokenOctaves: return line.enumerated().map { [($0 % 2 == 0) == left ? outer($1[0]) : 1] }
        case .solid: return line.map { Self.shape($0.map(\.key), left: left) }
        case .broken:
            let size = chord.count
            return stride(from: 0, to: line.count, by: size).flatMap { first -> [[Int]] in
                guard first + size <= line.count else { return [[left ? 5 : 1]] }
                let keys = line[first..<first + size].map { $0[0].key }, falls = keys[1] < keys[0], fingers = Self.shape(keys.sorted(), left: left)
                return (falls ? fingers.reversed() : fingers).map { [$0] }
            }
        case .run:
            let keys = line.map { $0[0].key }, turn = keys.count / 2, rises = keys[1] > keys[0]
            // By the degree that the first note is, up and down on their own: melodic minor differs.
            func degrees(_ part: ArraySlice<Int>, rises: Bool) -> [Int] {
                let up = rises ? Array(part) : part.reversed(), tonic = (count - start % count) % count
                let shift = up.count > count ? tonic : 0, own = Self.cycle((0..<count).map { up[(shift + $0) % count] + (shift + $0) / count * 12 }, left: left)
                let all = up.indices.map { own[(($0 - shift) % count + count) % count] }
                return rises ? all : all.reversed()
            }
            var fingers = degrees(keys[...turn], rises: rises).dropLast() + degrees(keys[turn...], rises: !rises)
            // The outermost note has no thumb after it.
            let outermost = left ? keys.min()! : keys.max()!
            for index in keys.indices where keys[index] == outermost && fingers[index] == 1 {
                fingers[index] = source.isChord ? 5 : min(5, fingers[index > 0 ? index - 1 : 1] + 1)
            }
            // The usual fingering begins with the second finger where the fourth one would have a thumb after it.
            if !left, fingers[0] == 4, fingers[1] == 1 { (fingers[0], fingers[fingers.count - 1]) = (2, 2) }
            return fingers.map { [$0] }
        }
    }

    /// Where numbers stand: at each note, or only where the hand turns or takes another shape.
    func numbers(_ staff: Int, _ line: [[Tone]], _ show: Technique.Fingers) -> [(Int, [Int])] {
        guard !line.isEmpty else { return [] }
        let all = fingers(staff, line), keys = line.map { $0[0].key }
        return all.indices.filter { index in
            guard show == .turns, index > 0 else { return true }
            switch form {
            case .octaves, .solid: return all[index] != all[index - 1]
            case .brokenOctaves: return index == 1 || all[index] != all[index - 2]
            case .broken:
                let size = chord.count, group = index / size
                return group == 0 || (group + 1) * size > all.count || all[(group - 1) * size..<group * size] != all[group * size..<(group + 1) * size]
            case .run: return keys[index] == keys.max()! || keys[index] == keys.min()! || ((keys[index] > keys[index - 1]) == (staff == 0)) != (all[index][0] > all[index - 1][0])
            }
        }.map { ($0, all[$0]) }
    }
}

// MARK: What a session goes through

/// Technique by hand: every chosen material in every chosen form, each in all chosen keys, one after the other.
struct Technique: Codable, Equatable {
    enum Fingers: String, Codable, CaseIterable { case none = "None", turns = "Where the hand turns", all = "Every note" }
    /// The way from key to key.
    enum Order: String, Codable, CaseIterable {
        case fourths = "Fourths", half = "Half steps", whole = "Whole steps", thirds = "Minor thirds", random = "Random"

        /// By the first notes of the material, from C on.
        func sorted(_ keys: [MusicKey], _ material: Material) -> [MusicKey] {
            guard self != .random else { return keys.shuffled() }
            let step = [Order.fourths: 5, .half: 1, .whole: 2, .thirds: 3][self]!, circles = 12 % step == 0 ? step : 1
            let places = (0..<circles).flatMap { first in (0..<12 / circles).map { (first + $0 * step) % 12 } }
            func place(_ key: MusicKey) -> Int { places.firstIndex(of: Drill.pitch(of: Drill.tonic(key.sharps, material)))! }
            return keys.sorted { (place($0), abs($0.sharps), $0.sharps) < (place($1), abs($1.sharps), $1.sharps) }
        }
    }

    var materials: Set = ["major", "harmonic"]
    var forms: Set = [Drill.Form.run]
    /// Hands, octaves, rhythm and the rest, the same for all of them.
    var drill = Drill()
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Order.fourths
    /// Quarter notes a minute, and how often an exercise comes in each key.
    var tempo = 60
    var times = 1
    var fingers = Fingers.turns
    /// The automatic mode: only the chosen materials, forms and keys; notes a minute at the very start and at the most; per cent by
    /// which that changes, and of the exercises that come with something else about them once they are firm.
    var chosen = false
    var first = 120
    var most = 720
    var step = 5
    var varied = 50

    /// "major:run", in the order in which they are listed.
    var groups: [String] {
        Material.all.filter { materials.contains($0.id) }.flatMap { own in Drill.forms(own).filter(forms.contains).map { "\(own.id):\($0.short)" } }
    }

    /// Everything once.
    var list: [(drill: Drill, key: MusicKey)] {
        groups.flatMap { group in
            var next = Drill(group)!
            (next.hands, next.motion, next.octaves, next.start) = (drill.hands, drill.motion, drill.octaves, drill.start % next.source.steps.count)
            (next.figure, next.touch, next.accent) = (drill.figure, drill.touch, drill.accent)
            return order.sorted(next.keys(for: keys), next.source).flatMap { key in Array(repeating: (next, key), count: times) }
        }
    }

    /// All items of the automatic mode, the easy ones first: "major:run:7", the last number the key.
    var items: [String] {
        let every = chosen && !groups.isEmpty ? groups : Material.all.flatMap { own in Drill.forms(own).map { "\(own.id):\($0.short)" } }
        var all: [(level: Double, item: String)] = []
        for group in every {
            let drill = Drill(group)!, open = !chosen || keys.isEmpty ? drill.keys : drill.keys(for: keys)
            for key in open.sorted(by: { (abs($0.sharps), -$0.sharps) < (abs($1.sharps), -$1.sharps) }) {
                all.append((drill.source.level + drill.form.level + 0.35 * Double(abs(key.sharps)), "\(group):\(key.rawValue)"))
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }
}

extension Drill.Form {
    var short: String { ["run", "solid", "broken", "octaves", "brokenOctaves"][Self.allCases.firstIndex(of: self)!] }
    /// How much harder than the scale it is, and how many notes or chords of it are played in the time of one note of that.
    var level: Double { [0, 1, 1, 3, 3][Self.allCases.firstIndex(of: self)!] }
    var pace: Double { [1, 0.35, 0.9, 0.5, 0.7][Self.allCases.firstIndex(of: self)!] }
}

extension Drill {
    /// Of "major:run", also with a key behind it.
    init?(_ group: String) {
        let parts = group.split(separator: ":").map(String.init)
        guard parts.count > 1, Material.named[parts[0]] != nil, let form = Form.allCases.first(where: { $0.short == parts[1] }) else { return nil }
        (material, self.form) = (parts[0], form)
    }

    static func split(_ item: String) -> (group: String, key: MusicKey)? {
        let parts = item.split(separator: ":")
        guard parts.count == 3, let key = Int(parts[2]) else { return nil }
        return ("\(parts[0]):\(parts[1])", MusicKey(rawValue: key))
    }

    /// What can be different about an exercise of the automatic mode once it is firm.
    static func variation(_ group: String) -> String {
        let run = ["triplets", "contrary", "tenths", "sixths"], any = ["staccato", "legato", "pairs", "start", "accents"]
        return (Drill(group)!.form == .run ? any + run : any).randomElement()!
    }

    /// The exercise of the automatic mode: rhythm and octaves by the notes a minute.
    init(_ group: String, speed: Double, hand: Int?, variation: String?) {
        self.init(group)!
        hands = hand ?? 2
        figure = speed < 110 ? 1 : speed < 260 ? 2 : 4
        octaves = switch form {
        case .run: speed < 90 ? 1 : speed < 320 ? 2 : 4
        case .solid: speed < 60 ? 1 : 2
        case .broken: speed < 150 ? 1 : 2
        case .octaves, .brokenOctaves: speed < 100 ? 1 : 2
        }
        switch variation {
        case "staccato": touch = .staccato
        case "legato": touch = .legato
        case "pairs": touch = .pairs
        case "start": start = Int.random(in: 1..<source.steps.count)
        case "accents": accent = figure > 1 ? 3 : 2
        case "triplets": figure = speed < 400 ? 3 : 6
        case "contrary": motion = .contrary
        case "tenths": motion = .third
        case "sixths": motion = .sixth
        default: break
        }
    }

    /// The same in every version of the app, for the record.
    var id: String {
        let extra = [hands < 2 ? "h\(hands)" : "", motion == .octave ? "" : "\(motion)", start > 0 ? "s\(start)" : "", touch == .plain ? "" : "\(touch)", accent > 0 ? "a\(accent)" : ""]
        return "\(material):\(form.short):\(octaves)o\(figure)" + extra.filter { !$0.isEmpty }.map { ":" + $0 }.joined()
    }

    /// What is asked for beside its name.
    var details: [String] {
        [hands == 0 ? "right hand" : hands == 1 ? "left hand" : motion == .octave ? "" : motion == .contrary ? "contrary motion" : motion.rawValue.lowercased(),
         octaves == 1 ? "1 octave" : "\(range) octaves", start > 0 ? "from note \(start + 1)" : "", touch == .plain ? "" : touch.rawValue.lowercased(), accent > 0 ? "accent on every \(accent == 2 ? "2nd" : accent == 3 ? "3rd" : "\(accent)th") note" : ""].filter { !$0.isEmpty }
    }
}
