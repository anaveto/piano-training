import Foundation

extension MusicKey {
    /// "E♭ major", "C minor".
    var full: String { (isMinor ? String(name.dropLast()) : name) + (isMinor ? " minor" : " major") }
}

/// The questions of Theory: written ones, answered on the keys in every key.
extension Quiz {
    /// Chords by their place in the key, with how hard they are; of small letters are minor ones, and V7/ii is the dominant of ii.
    static let numerals: [(text: String, minor: Bool, level: Double)] = {
        func list(_ text: String, _ minor: Bool, _ level: Double) -> [(String, Bool, Double)] { text.split(separator: " ").enumerated().map { (String($1), minor, level + 0.25 * Double($0)) } }
        return list("I V IV vi ii iii vii°", false, 1.5) + list("V7 ii7 Imaj7 vi7 IVmaj7 iii7 viiø7", false, 3.5) + list("iv ♭VII ♭VI ♭III ♭II", false, 6)
            + list("V/V V7/V V7/IV V7/ii V7/vi V7/iii vii°7/V vii°7/ii vii°7/vi", false, 6.5) + list("It+6 Ger+6 Fr+6", false, 9)
            + list("i V iv ♭VI ♭VII ♭III v ii°", true, 2.5) + list("V7 i7 iv7 iiø7 vii°7 ♭VImaj7 ♭IIImaj7 ♭VII7", true, 4.5) + list("♭II V7/iv V7/V", true, 7) + list("It+6 Ger+6 Fr+6", true, 9)
            + list("I6 V6 V6/5 ii6 IV6 I6/4 V4/2 V4/3 ii6/5 vii°6", false, 3.8) + list("i6 V6 V6/5 iv6 i6/4 ii°6 V4/2 V4/3 iiø6/5", true, 4.8)
    }()
    /// The chord of a numeral with figures, "V6/5": V7 over its third.
    static func inverted(_ text: String) -> Numeral? {
        let figures = [("6/5", "7", 3), ("4/3", "7", 5), ("4/2", "7", 7), ("6/4", "", 5), ("6", "", 3)]
        guard !text.contains("+"), let own = figures.first(where: { text.hasSuffix($0.0) }) else { return nil }
        return Numeral(text.dropLast(own.0.count) + own.1 + "/\(own.2)")
    }
    /// Intervals by letters: with these names a fourth is a fourth, however wide.
    static let qualities: [(id: String, name: String, letters: Int, semitones: Int)] = [
        ("A4", "augmented fourth", 3, 6), ("d5", "diminished fifth", 4, 6), ("A2", "augmented second", 1, 3), ("d7", "diminished seventh", 6, 9), ("A5", "augmented fifth", 4, 8), ("A6", "augmented sixth", 5, 10), ("d4", "diminished fourth", 3, 4), ("d3", "diminished third", 2, 2)]
    static let cadences: [(id: String, name: String, major: String, minor: String, level: Double)] = [
        ("perfect", "Perfect cadence", "V I", "V i", 2.5), ("plagal", "Plagal cadence", "IV I", "iv i", 3), ("half", "Half cadence", "I V", "i V", 3.3), ("deceptive", "Deceptive cadence", "V vi", "V ♭VI", 4),
        ("full", "Cadence IV–V–I", "IV V I", "iv V i", 3.6), ("two", "ii–V–I", "ii7 V7 Imaj7", "iiø7 V7 i7", 5), ("neapolitan", "Neapolitan cadence", "♭II V I", "♭II V i", 7.5), ("backdoor", "Backdoor cadence", "iv7 ♭VII7 Imaj7", "", 8),
    ]
    /// The letters above the bass, one row for each chord; the bass on these degrees of the scale; # for the third of the last chord raised to the leading
    /// note, in minor. Without it the fifth degree of a minor key would have a chord that music does not use there.
    static let figures: [(id: String, chords: [[Int]], degrees: [Int], level: Double)] = [
        ("5/3", [[2, 4]], [0, 1, 3, 4, 5], 3.5), ("6", [[2, 5]], [2, 6, 3, 1, 5], 4), ("6/4", [[3, 5]], [4, 0, 3], 4.6), ("7", [[2, 4, 6]], [4, 1, 0, 3, 5], 5), ("6/5", [[2, 4, 5]], [6, 3, 2, 5], 5.8),
        ("4/3", [[2, 3, 5]], [1, 5, 4], 6.4), ("4/2", [[1, 3, 5]], [3, 0, 4], 6.8), ("4–3", [[3, 4], [2, 4]], [4, 0], 6), ("7–6", [[2, 6], [2, 5]], [2, 6, 1], 7), ("9–8", [[2, 4, 8], [2, 4, 7]], [0, 3, 4], 7.4),
        ("6/4–5/3", [[3, 5], [2, 4]], [4], 6.6), ("#", [[2, 4]], [4], 4.4), ("7/#", [[2, 4, 6]], [4], 5.4), ("4–#", [[3, 4], [2, 4]], [4], 6.2), ("6/4–5/#", [[3, 5], [2, 4]], [4], 6.8),
    ]
    static let tones: [(type: String, level: Double)] = [("7", 4), ("maj7", 4.3), ("m7", 4.6), ("m7♭5", 6), ("m(maj7)", 7), ("dim7", 6.5)]

    static let theory: [String] = {
        var all: [(level: Double, item: String)] = []
        for (rank, name) in ["C", "F", "G", "D", "A", "E", "B"].enumerated() { all.append((-1 + 0.05 * Double(rank), "name:\(name)")) }
        for (rank, name) in ["F♯", "B♭", "C♯", "E♭", "G♯", "A♭", "D♯", "D♭", "A♯", "G♭"].enumerated() { all.append((-0.3 + 0.05 * Double(rank), "name:\(name)")) }
        for (rank, name) in ["E♯", "C♭", "B♯", "F♭"].enumerated() { all.append((4 + 0.1 * Double(rank), "name:\(name)")) }
        // From the note that each clef points at.
        for (clef, home) in [(Clef.treble, 2), (.bass, 6)] {
            all += (-1...9).sorted { (abs($0 - home), $0) < (abs($1 - home), $1) }.enumerated().map { (-0.8 + (clef == .bass ? 0.4 : 0) + 0.06 * Double($0), "staff:\(clef):\($1)") }
        }
        for number in 0..<30 {
            let signs = Double(abs(number % 15 - 7)), more = number >= 15 ? 1.0 : 0
            all.append((0.4 * signs + more, "signature:tonic\(number)"))
            if signs > 0 { all.append((0.7 + 0.4 * signs + more, "signature:signs\(number)")) }
        }
        for (rank, size) in [7, 5, 4, 3, 2, 12, 1, 9, 8, 10, 11, 6].enumerated() { all += [(1.3 + 0.4 * Double(rank), "above:u\(size)"), (3 + 0.4 * Double(rank), "above:d\(size)")] }
        for (rank, own) in qualities.enumerated() { all += [(5 + 0.4 * Double(rank), "above:u\(own.id)"), (6.6 + 0.4 * Double(rank), "above:d\(own.id)")] }
        for (rank, degree) in [0, 7, 4, 5, 2, 9, 11].enumerated() { all.append((0.8 + 0.25 * Double(rank), "place:major\(degree)")) }
        for (rank, degree) in [0, 7, 3, 5, 2, 8, 10].enumerated() { all.append((2 + 0.25 * Double(rank), "place:minor\(degree)")) }
        for (rank, degree) in [10, 3, 8, 6, 1].enumerated() { all.append((5 + 0.3 * Double(rank), "place:major\(degree)")) }
        for (rank, degree) in [11, 9, 6, 1, 4].enumerated() { all.append((5.5 + 0.3 * Double(rank), "place:minor\(degree)")) }
        all += numerals.map { ($0.level, "numeral:\($0.minor ? "minor" : "major"):\($0.text)") }
        all += Material.all.filter { [.scales, .modes, .pentatonic, .symmetric].contains($0.group) }.map { (1 + 0.95 * $0.level, "scale:\($0.id)") }
        for own in cadences {
            all.append((own.level, "cadence:major:\(own.id)"))
            if !own.minor.isEmpty { all.append((own.level + 0.8, "cadence:minor:\(own.id)")) }
        }
        all += tones.map { ($0.level, "tones:\($0.type)") } + [(3.8, "tones:relative:minor"), (4.2, "tones:relative:major"), (6.8, "tones:tritone")]
        all += figures.map { ($0.level, "figures:\($0.id)") }
        // The nearest notes outside the staff first, and each clef from its middle C.
        for (clef, places) in [(Clef.treble, Array(10...19)), (.treble, Array(2...7).map { -$0 }), (.bass, Array(10...16)), (.bass, Array(2...11).map { -$0 })] {
            all += places.enumerated().map { (clef.bottom + $1 == 28 ? 0 : 1 + (clef == .bass ? 0.2 : 0) + 0.35 * Double($0), "far:\(clef):\($1)") }
        }
        for (clef, level) in [(Clef.alto, 4.0), (.tenor, 5), (.soprano, 7)] {
            let middle = 28 - clef.bottom
            all += (-2...10).sorted { abs($0 - middle) < abs($1 - middle) }.enumerated().map { (level + 0.15 * Double($0), "clef:\(clef):\($1)") }
        }
        if LeadBook.isThere { all += (1...Harmonising.levels).map { (3.4 + 1.1 * Double($0), "tune:\($0)") } }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }()

    /// The keys of a theory item; nothing for the others.
    static func theoryKeys(_ item: String) -> [MusicKey]? {
        let rest = rest(item), major = (0..<15).map(MusicKey.init), minor = (15..<30).map(MusicKey.init)
        switch kind(item) {
        case .signature: return Int(rest.drop { !$0.isNumber }).map { [MusicKey(rawValue: $0)] }
        case .name: return [MusicKey(rawValue: 7)]
        // Where the other note has no more than two signs.
        case .above: return major.filter { key in qualities.first { $0.id == rest.dropFirst() }.map { own in
            let first = Question.tonic(key, from: 57), way = rest.hasPrefix("u") ? 1 : -1, second = Question.above(first, way * own.letters, way * own.semitones)
            return second.step == first.step + way * own.letters
        } ?? true }
        case .far, .clef, .staff: return major
        case .place, .numeral, .cadence: return rest.hasPrefix("minor") ? minor : major
        case .scale: return Material.named[rest].map { $0.isMinor ? minor : major }
        case .tones: return rest == "relative:major" || rest.hasPrefix("m") && !rest.hasPrefix("maj") ? minor : major
        case .figures: return rest.contains("#") ? minor : rest == "6/4–5/3" ? major : major + minor
        case .tune: return major + minor
        default: return nil
        }
    }

    static func theoryName(_ item: String) -> String? {
        let rest = rest(item), parts = rest.split(separator: ":").map(String.init)
        switch kind(item) {
        case .signature: return Int(rest.drop { !$0.isNumber }).map { (rest.hasPrefix("tonic") ? "Signature of " : "Signs of ") + MusicKey(rawValue: $0).full }
        case .above: return qualities.first { $0.id == rest.dropFirst() }.map { $0.name.prefix(1).uppercased() + $0.name.dropFirst() + (rest.hasPrefix("u") ? " above" : " below") } ?? Int(rest.dropFirst()).map { sizes[$0].prefix(1).uppercased() + sizes[$0].dropFirst() + (rest.hasPrefix("u") ? " above" : " below") }
        case .place: return Int(rest.dropFirst(5)).map { "\(degree($0, minor: rest.hasPrefix("minor"))) in \(rest.prefix(5))" }
        case .numeral: return parts.count == 2 ? "\(parts[1]) in \(parts[0])" : nil
        case .scale: return Material.named[rest].map { "\($0.name) scale" }
        case .cadence: return parts.count == 2 ? cadences.first { $0.id == parts[1] }.map { "\($0.name) in \(parts[0])" } : nil
        case .tones: return rest == "tritone" ? "Tritone substitute" : parts.count == 2 ? "Relative \(parts[1])" : "Third and seventh of \(rest)"
        case .figures: return "Figured bass \(rest.replacingOccurrences(of: "#", with: "♯"))"
        case .name: return "The key \(rest)"
        case .staff: return place(rest).map { clef, step in "\("CDEFGAB".map(String.init)[step % 7])\(step / 7) on the \(clef) staff" }
        case .far, .clef: return place(rest).map { clef, step in "\("CDEFGAB".map(String.init)[step % 7])\(step / 7) \(parts[0] == "far" ? "\(step > clef.bottom ? "above" : "below") the \(clef) staff" : "in the \(clef) clef")" }
        case .tune: return "Harmonising tunes, level \(rest)"
        default: return nil
        }
    }

    /// "alto:3": the clef, and the note that stands so many places above its lowest line.
    static func place(_ rest: String) -> (Clef, Int)? {
        let parts = rest.split(separator: ":").map(String.init)
        guard parts.count == 2, let clef = Clef(rawValue: parts[0]), let place = Int(parts[1]) else { return nil }
        return (clef, clef.bottom + place)
    }

    /// The chord of a numeral: "V7/ii" by its distance from the tonic.
    static func chord(_ text: String) -> Numeral {
        let parts = text.split(separator: "/").map(String.init), own = Numeral(parts[0])
        guard parts.count > 1 else { return own }
        let home = Numeral(parts[1])
        return Numeral(letter: (own.letter + home.letter) % 7, semitones: (own.semitones + home.semitones) % 12, type: own.type)
    }
}

extension Question {
    /// A written question. After the answer it can be heard.
    static func theory(_ item: String, in key: MusicKey, tempo: Int) -> Question? {
        guard let kind = Quiz.kind(item), kind.isTheory else { return nil }
        var out = Question(item: item, kind: kind, key: key)
        let rest = Quiz.rest(item), parts = rest.split(separator: ":").map(String.init), home = tonic(key, from: 57)
        /// A chord in close position with its root from E3 to E♭4.
        func chord(_ numeral: Numeral) -> [Written] {
            let own = numeral.root(in: key)
            var root = Written(step: own.letter, alter: own.alter)
            while root.key < 52 { root.step += 7 }
            return numeral.type.intervals.map { above(root, $0.letters, $0.semitones) }
        }
        func symbol(_ numeral: Numeral) -> String { numeral.symbol(in: key) }
        /// The fifth of a chord with a seventh, if it is a perfect one.
        func fifth(_ numeral: Numeral) -> Set<Int> {
            let kinds = numeral.type.intervals
            return kinds.contains { $0.letters == 6 } && kinds.contains { $0.letters == 4 && $0.semitones == 7 } ? [(chord(numeral)[0].key + 7) % 12] : []
        }
        /// The notes of the signature, letter by letter.
        func note(_ step: Int) -> Written {
            let order = [3, 0, 4, 1, 5, 2, 6], changed = key.sharps > 0 ? order.prefix(key.sharps) : order.suffix(-key.sharps)
            return Written(step: step, alter: changed.contains(step % 7) ? key.sharps.signum() : 0)
        }
        switch kind {
        case .signature:
            if rest.hasPrefix("tonic") {
                (out.answer, out.signature, out.asks) = ([[home]], key.sharps, "Play the tonic of the \(key.isMinor ? "minor" : "major") key")
                out.says = key.full
            } else {
                // In the order in which they are written. The tonic ends them: neither the page nor the app says how many there are, nor of which kind.
                let letters = key.sharps > 0 ? [3, 0, 4, 1, 5, 2, 6].prefix(key.sharps) : [6, 2, 5, 1, 4, 0, 3].prefix(-key.sharps)
                let signs = letters.map { Written(step: 28 + $0, alter: key.sharps.signum()) }, last = tonic(key, from: 60)
                (out.answer, out.hidesCount) = ((signs + [last]).map { [$0] }, true)
                (out.asks, out.says) = ("Play the sharps or flats of \(key.full) in their order, then \(Chord.name(last))", signs.map(Chord.name).joined(separator: " "))
            }
        case .above:
            let named = Quiz.qualities.first { $0.id == rest.dropFirst() }
            guard let size = named?.semitones ?? Int(rest.dropFirst()), (1...12).contains(size) else { return nil }
            let letters = named?.letters ?? [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7][size], isUp = rest.hasPrefix("u"), first = tonic(key, from: isUp ? 57 : 64)
            let second = above(first, isUp ? letters : -letters, isUp ? size : -size)
            (out.answer, out.given, out.asks) = ([[second]], [[first]], "Play the \(named?.name ?? Quiz.sizes[size]) \(isUp ? "above" : "below") \(Chord.name(first))")
            out.says = Chord.name(second)
        case .place:
            guard let degree = Int(rest.dropFirst(5)), Quiz.degrees.indices.contains(degree) else { return nil }
            out.answer = [[above(home, [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6][degree], degree)]]
            (out.asks, out.says) = ("Play \(Quiz.degree(degree, minor: key.isMinor)) in \(key.full)", Chord.name(out.answer[0][0]))
        case .numeral:
            guard parts.count == 2 else { return nil }
            out.asks = "Play \(parts[1]) in \(key.full)"
            if parts[1].hasSuffix("+6") {
                // The flat sixth below, the raised fourth above, and what lies between.
                let more: [(Int, Int)] = parts[1].hasPrefix("Ger") ? [(9, 15)] : parts[1].hasPrefix("Fr") ? [(8, 14)] : []
                out.answer = [([(5, 8), (7, 12)] + more + [(10, 18)]).map { above(tonic(key, from: 45), $0.0, $0.1) }]
                out.says = out.answer[0].map(Chord.name).joined(separator: " ")
            } else if let own = Quiz.inverted(parts[1]), let bass = own.bass {
                // What lies below that note goes above it.
                let all = chord(own), low = own.type.intervals.firstIndex { $0.letters + 1 == bass } ?? 0
                out.answer = [all[low...] + all[..<low].map { Written(step: $0.step + 7, alter: $0.alter) }]
                (out.lacks, out.turned, out.says) = ([bass == 5 ? [] : fifth(own)], true, symbol(own))
                out.asks = "Play \(parts[1]) in \(key.full): \(own.text.prefix { $0 != "/" }) over its \([3: "third", 5: "fifth", 7: "seventh"][bass]!)"
            } else {
                let own = Quiz.chord(parts[1])
                (out.answer, out.lacks, out.says) = ([chord(own)], [fifth(own)], symbol(own))
            }
        case .scale:
            guard let line = scale(rest, in: key, from: 57) else { return nil }
            out.answer = line
            (out.isLine, out.hidesCount, out.asks) = (true, true, "Play \(Drill("\(rest):run")!.title(in: key)), up to the octave")
            out.says = out.answer.map { Chord.name($0[0]) }.joined(separator: " ")
        case .cadence:
            guard parts.count == 2, let own = Quiz.cadences.first(where: { $0.id == parts[1] }) else { return nil }
            let chords = (key.isMinor ? own.minor : own.major).split(separator: " ").map { Numeral(String($0)) }
            guard !chords.isEmpty else { return nil }
            out.answer = chords.map(chord)
            // A dominant may have its seventh.
            out.may = chords.map { numeral in numeral.letter == 4 && numeral.type == .major ? [(chord(numeral)[0].key + 10) % 12] : [] }
            out.lacks = chords.map(fifth)
            // Another chord before the dominant makes a half cadence, too.
            if own.id == "half" { out.others = [0: (key.isMinor ? ["iv", "ii°", "♭VI"] : ["IV", "ii", "vi"]).map { chord(Numeral($0)) }] }
            // Chords with a seventh are named: nothing else tells that they have one.
            let text = chords.map(\.text).joined(separator: "–")
            (out.names, out.asks) = (chords.map(\.text), own.id == "two" ? "Play \(text) in \(key.full)" : own.id == "backdoor" ? "Play the backdoor cadence, \(text), in \(key.full)" : own.name.hasPrefix("ii") || own.name.contains("–") ? "Play \(own.name.replacingOccurrences(of: "Cadence ", with: "the cadence ")) in \(key.full)" : "Play a \(own.name.prefix(1).lowercased())\(own.name.dropFirst()) in \(key.full)")
            out.says = chords.map(symbol).joined(separator: " – ")
        case .tones:
            if rest == "tritone" {
                let far = Numeral.spelled((home.step + 4) % 7, (home.key + 6) % 12, most: 1)
                var root = Written(step: far.letter, alter: far.alter)
                while root.key < 52 { root.step += 7 }
                out.answer = [ChordType(rawValue: "7")!.intervals.map { above(root, $0.letters, $0.semitones) }]
                out.lacks = [[(root.key + 7) % 12]]
                (out.asks, out.says) = ("Play the tritone substitute of \(Chord.name(home))7", Chord.name(root) + "7")
            } else if parts.count == 2 {
                let root = tonic(key.relative, from: 57)
                out.answer = [(key.isMinor ? ChordType.major : .minor).intervals.map { above(root, $0.letters, $0.semitones) }]
                (out.asks, out.says) = ("Play the tonic chord of the relative \(key.isMinor ? "major" : "minor") of \(key.full)", key.relative.full)
            } else {
                guard let type = ChordType(rawValue: rest), type.intervals.count > 3 else { return nil }
                out.answer = [[type.intervals[1], type.intervals[3]].map { above(home, $0.letters, $0.semitones) }]
                (out.asks, out.says) = ("Play the third and the seventh of \(Chord.name(home))\(rest)", out.answer[0].map(Chord.name).joined(separator: " "))
            }
        case .figures:
            // In minor the fifth degree takes its chord with the raised third, which has a row of its own.
            guard let own = Quiz.figures.first(where: { $0.id == rest }), let degree = own.degrees.filter({ !(key.isMinor && $0 == 4 && !rest.contains("#") && own.chords.last!.contains(2)) }).randomElement() else { return nil }
            var low = home.step + degree - 7
            if note(low).key < 41 { low += 7 }
            out.answer = own.chords.map { [note(low)] + $0.map { note(low + $0) } }
            var figures = rest
            if rest.contains("#"), let chord = out.answer.indices.last, let third = own.chords[chord].firstIndex(of: 2) {
                let plain = out.answer[chord][third + 1]
                out.answer[chord][third + 1] = Written(step: plain.step, alter: plain.alter + 1)
                figures = rest.replacingOccurrences(of: "#", with: ["♮", "♯", "×"][plain.alter + 1])
            }
            // The fifth of a chord with a seventh, or with a ninth, may be missing.
            out.lacks = zip(own.chords, out.answer).map { letters, notes in
                guard letters.contains(6) || letters.contains(8), let fifth = letters.firstIndex(of: 4), notes[fifth + 1].key - notes[0].key == 7 else { return [] }
                return [notes[fifth + 1].key % 12]
            }
            (out.given, out.turned, out.signature, out.figures) = ([[note(low)]], true, key.sharps, figures)
            (out.asks, out.says) = ("Play the figured bass in \(key.full)", out.answer.map { $0.map(Chord.name).joined(separator: " ") }.joined(separator: " – "))
        case .name:
            guard let letter = "CDEFGAB".firstIndex(of: rest.first ?? "-") else { return nil }
            let own = Written(step: 28 + "CDEFGAB".distance(from: "CDEFGAB".startIndex, to: letter), alter: rest.hasSuffix("♯") ? 1 : rest.hasSuffix("♭") ? -1 : 0)
            (out.answer, out.asks, out.says) = ([[own]], "Play \(rest)", rest)
        case .staff, .far, .clef:
            guard let (clef, step) = Quiz.place(rest) else { return nil }
            let own = note(step), name = "\(Chord.name(own))\(step / 7)"
            (out.answer, out.given, out.clef, out.signature) = ([[own]], [[own]], clef, key.sharps)
            (out.asks, out.names, out.says) = ("Play the note, \(clef) clef", [name], name)
        case .tune:
            guard let level = Int(rest), let tune = Harmonising(level, in: key) else { return nil }
            out.answer = tune.own.map(chord)
            (out.tune, out.names, out.asks) = (tune, tune.own.map(symbol), "Find chords for the tune in \(key.full)")
            out.says = "\(tune.title): \(out.names.joined(separator: " – "))"
            out.sounds = tune.sounds([], tempo: tempo)
            return out
        default: return nil
        }
        let beat = 60 / Double(tempo)
        for (index, moment) in out.answer.enumerated() {
            let short = out.answer.count > 4 ? 0.5 : 1.0
            out.sounds += moment.map { Sheet.Sounding(key: $0.key, on: Double(index) * short * beat, off: (Double(index) * short + (index == out.answer.count - 1 ? 1.5 : 0.95 * short)) * beat) }
        }
        return out.answer.joined().allSatisfy { (21...108).contains($0.key) && abs($0.alter) <= 2 } ? out : nil
    }
}
