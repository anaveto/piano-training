import Foundation

extension MusicKey {
    /// "E♭ major", "C minor".
    var full: String { (isMinor ? String(name.dropLast()) : name) + (isMinor ? " minor" : " major") }
}

/// The questions of Theory: written ones, answered on the keys in every key.
extension Quiz {
    /// "V6/5/ii" is V7 over its third in the key of ii: the chord, its figure, and the other key.
    static func parts(_ text: String) -> (chord: String, figure: String, goal: String?) {
        let halves = text.split(separator: "/").map(String.init), goal = halves.count > 1 && halves.last!.allSatisfy { "♭♯ivIV".contains($0) } ? halves.last : nil
        let own = goal == nil ? text : halves.dropLast().joined(separator: "/"), figure = text.contains("+") ? nil : ["6/5", "4/3", "4/2", "6/4", "6"].first { own.hasSuffix($0) }
        return (String(own.dropLast(figure?.count ?? 0)) + (["6/5", "4/3", "4/2"].contains(figure) ? "7" : ""), figure ?? "", goal)
    }

    /// The chord of a numeral: "V7/ii" by its distance from the tonic, "V6/5" V7 over its third.
    static func chord(_ text: String) -> Numeral {
        let (name, figure, goal) = parts(text), own = Numeral(name), home = goal.map { Numeral($0) }
        var out = Numeral(letter: (own.letter + (home?.letter ?? 0)) % 7, semitones: (own.semitones + (home?.semitones ?? 0)) % 12, type: own.type)
        out.bass = ["6/5": 3, "6": 3, "4/3": 5, "6/4": 5, "4/2": 7][figure]
        return out
    }
    /// Intervals by letters: with these names a fourth is a fourth, however wide.
    static let qualities: [(id: String, name: String, letters: Int, semitones: Int)] = [
        ("A4", "augmented fourth", 3, 6), ("d5", "diminished fifth", 4, 6), ("A2", "augmented second", 1, 3), ("d7", "diminished seventh", 6, 9), ("A5", "augmented fifth", 4, 8), ("A6", "augmented sixth", 5, 10), ("d4", "diminished fourth", 3, 4), ("d3", "diminished third", 2, 2)]
    static let cadences: [(id: String, name: String, major: String, minor: String)] = [
        ("perfect", "Perfect cadence", "V I", "V i"), ("plagal", "Plagal cadence", "IV I", "iv i"), ("half", "Half cadence", "I V", "i V"), ("deceptive", "Deceptive cadence", "V vi", "V ♭VI"),
        ("full", "Cadence IV–V–I", "IV V I", "iv V i"), ("two", "ii–V–I", "ii7 V7 Imaj7", "iiø7 V7 i7"), ("neapolitan", "Neapolitan cadence", "♭II V I", "♭II V i"), ("backdoor", "Backdoor cadence", "iv7 ♭VII7 Imaj7", ""),
    ]
    /// The letters above the bass, one row for each chord; the bass on these degrees of the scale; # for the third of the last chord raised to the leading
    /// note, in minor. Without it the fifth degree of a minor key would have a chord that music does not use there.
    static let figures: [(id: String, chords: [[Int]], degrees: [Int])] = [
        ("5/3", [[2, 4]], [0, 1, 3, 4, 5]), ("6", [[2, 5]], [2, 6, 3, 1, 5]), ("6/4", [[3, 5]], [4, 0, 3]), ("7", [[2, 4, 6]], [4, 1, 0, 3, 5]), ("6/5", [[2, 4, 5]], [6, 3, 2, 5]),
        ("4/3", [[2, 3, 5]], [1, 5, 4]), ("4/2", [[1, 3, 5]], [3, 0, 4]), ("4–3", [[3, 4], [2, 4]], [4, 0]), ("7–6", [[2, 6], [2, 5]], [2, 6, 1]), ("9–8", [[2, 4, 8], [2, 4, 7]], [0, 3, 4]),
        ("6/4–5/3", [[3, 5], [2, 4]], [4]), ("#", [[2, 4]], [4]), ("7/#", [[2, 4, 6]], [4]), ("4–#", [[3, 4], [2, 4]], [4]), ("6/4–5/#", [[3, 5], [2, 4]], [4]),
    ]
    /// All questions, the most frequent first (TheoryOrder.swift), with the circle of fifths among them.
    static let theory: [String] = Fifths.among(theoryUses.split { ";\n".contains($0) }.compactMap { $0.split(separator: " ").first.map(String.init) }.filter { item in
        switch kind(item) {
        case .tune: LeadBook.isThere
        case let kind? where kind.isSong: ExampleBook.hasSongs
        case let kind? where kind.isExample: ExampleBook.isThere
        default: true
        }
    })

    /// The keys of a theory item; nothing for the others.
    /// "u3", "daug4": how many letters and half steps.
    static func distance(_ text: String) -> (letters: Int, semitones: Int)? {
        if let own = qualities.first(where: { $0.id == text.dropFirst() }) { return (own.letters, own.semitones) }
        return Int(text.dropFirst()).flatMap { (1...12).contains($0) ? ([0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7][$0], $0) : nil }
    }
    /// Major, harmonic minor, and minor with the raised fourth, as the augmented sixths have it.
    static let scales = [(false, [0, 2, 4, 5, 7, 9, 11]), (true, [0, 2, 3, 5, 7, 8, 11]), (true, [0, 2, 3, 6, 7, 8, 11])]
    /// The degrees from which an interval goes up to another one of the scale, in the first scale that has it.
    static func places(_ letters: Int, _ semitones: Int) -> (isMinor: Bool, scale: [Int], low: [Int]) {
        for (isMinor, scale) in scales {
            let low = (0..<7).filter { scale[($0 + letters) % 7] + 12 * (($0 + letters) / 7) - scale[$0] == semitones }
            if !low.isEmpty { return (isMinor, scale, low) }
        }
        return (false, [], [])
    }

    static func theoryKeys(_ item: String) -> [MusicKey]? {
        let rest = rest(item), major = (0..<15).map(MusicKey.init), minor = (15..<30).map(MusicKey.init)
        switch kind(item) {
        case .signature: return Int(rest.drop { !$0.isNumber }).map { [MusicKey(rawValue: $0)] }
        case .name: return [MusicKey(rawValue: 7)]
        // Where the other note has no more than two signs.
        // Where both notes are in the key.
        case .above: return distance(rest).map { Quiz.places($0.letters, $0.semitones).isMinor ? minor : major }
        case .far, .clef, .staff: return major
        case .place, .numeral, .cadence, .made, .leads, .home, .moved, .chart, .aims, .suits, .onward, .between: return rest.hasPrefix("minor") ? minor : major
        case .scale: return Material.named[rest].map { $0.isMinor ? minor : major }
        case .tones: return rest == "relative:major" || rest.hasPrefix("m") && !rest.hasPrefix("maj") ? minor : major
        case .figures: return rest.contains("#") ? minor : rest == "6/4–5/3" ? major : major + minor
        case .tune, .ending, .foreign, .ornament, .sign, .word: return major + minor
        case .goes: return rest.hasPrefix("applied") ? major + minor : rest.hasPrefix("minor") ? minor : major
        case .returns, .built, .section, .repeats, .chain, .carry, .pattern, .swap, .modal, .modern, .subject, .long: return major
        case .circle: return Fifths.keys(item)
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
        case .cadence: return parts.count == 2 ? cadences.first { $0.id == parts[1] }.map { own in
            // The chords of minor have small numerals.
            let isNamed = own.id != "full" && own.id != "two", chords = own.minor.replacingOccurrences(of: " ", with: "–")
            return "\(isNamed || parts[0] == "major" ? own.name : own.id == "full" ? "Cadence " + chords : chords) in \(parts[0])"
        } : nil
        case .tones: return rest == "tritone" ? "Tritone substitute" : parts.count == 2 ? "Relative \(parts[1])" : "Third and seventh of \(rest)"
        case .figures: return "Figured bass \(rest.replacingOccurrences(of: "#", with: "♯"))"
        case .name: return "The key \(rest)"
        case .staff: return place(rest).map { clef, step in "\("CDEFGAB".map(String.init)[step % 7])\(step / 7) on the \(clef) staff" }
        case .far, .clef: return place(rest).map { clef, step in "\("CDEFGAB".map(String.init)[step % 7])\(step / 7) \(parts[0] == "far" ? "\(step > clef.bottom ? "above" : "below") the \(clef) staff" : "in the \(clef) clef")" }
        case .circle: return Fifths.name(item)
        case .tune: return "Harmonising tunes, \(Scale.tune.words(Double(rest) ?? 1))"
        case .made: return parts.count == 2 ? "\(parts[1]) in real pieces in \(parts[0])" : nil
        case .leads: return parts.count == 2 ? "Where \(parts[1]) leads in \(parts[0])" : nil
        case .home: return "Pieces in \(parts[0])" + (parts.count > 1 ? " with the signs of another key" : "")
        case .ending: return ["perfect": "Endings on V–I, tonic on top", "imperfect": "Endings on V–I, another note on top", "half": "Endings on V", "deceptive": "Endings that avoid I", "plagal": "Endings on IV–I"][rest]
        case .foreign: return ["passing": "Passing notes", "neighbour": "Neighbour notes", "suspension": "Suspensions", "appoggiatura": "Appoggiaturas", "anticipation": "Anticipations"][rest]
        case .moved: return parts.count == 2 ? "From \(parts[0]) to the key of \(parts[1])" : nil
        case .chart: return parts.count == 2 ? "\(parts[1]) in songs in \(parts[0])" : nil
        case .aims: return parts.count == 2 ? "ii–V to \(parts[1]) in \(parts[0])" : nil
        case .suits: return parts.count == 2 ? "The scale for \(parts[1]) in \(parts[0])" : nil
        case .returns: return ["first": "Where the first part comes back", "bridge": "Where the bridge begins", "chorus": "Where the chorus begins"][rest]
        case .built: return "Tunes built as \(form(rest))"
        case .section: return sections.first { $0.id == rest }?.name
        case .goes: return parts.count == 2 ? ["leading": "The leading note", "seventh": "The seventh", "ninth": "The seventh of vii°7"][parts[1]].map { $0 + (parts[0] == "applied" ? " of another key" : " in \(parts[0])") } : nil
        case .ornament: return ornaments[rest]
        case .sign: return ["strong-accent": "Marcato", "detached-legato": "Portato", "breath-mark": "Breath", "crescendo": "Opening hairpin", "diminuendo": "Closing hairpin"][rest] ?? (rest.count > 3 ? rest.prefix(1).uppercased() + rest.dropFirst() : rest)
        case .word: return "“\(rest.replacingOccurrences(of: "_", with: " "))”"
        case .onward: return parts.count == 2 ? "The next \(parts[1] == "2" ? "two" : "three") chords in \(parts[0])" : nil
        case .between: return parts.count == 2 ? "The dominant before \(parts[1]) in \(parts[0])" : nil
        case .chain, .pattern, .swap, .modal, .modern, .subject, .long: return sort(item).flatMap { sort, id in sort.all.first { $0.id == id }.map { "\(sort.title): \($0.name.prefix(1).lowercased() + $0.name.dropFirst())" } }
        case .carry: return ["chain", "pattern"].compactMap { sort("\($0):\(rest)") }.first.flatMap { sort, id in sort.all.first { $0.id == id }.map { "\(sort.title) to go on with: \($0.name.prefix(1).lowercased() + $0.name.dropFirst())" } }
        case .repeats: return ["back": "Repeat", "ending": "Second ending", "capo": "D.C.", "segno": "D.S.", "coda": "Coda"][rest]
        default: return nil
        }
    }

    /// How tunes are built, the most frequent first (tools/make-song-passages.py counts them in 1,193 standards).
    static let forms: [(id: String, name: String)] = [("AABA", "A A B A"), ("ABAC", "A B A C"), ("AABC", "A A B C"), ("ABCD", "A B C D"), ("blues", "Twelve-bar blues"), ("ABAB", "A B A B")]
    static func form(_ id: String) -> String { forms.first { $0.id == id }?.name ?? id }
    static let sections = [(id: "first", name: "The first part, for the first time"), (id: "again", name: "The first part again, right after it"), (id: "bridge", name: "The bridge"), (id: "last", name: "The first part again, after the bridge")]

    /// Things of one kind that are easily taken for each other: one right after the other the difference shows.
    static func isAlike(_ item: String, _ other: String) -> Bool {
        guard item != other, let kind = kind(item), kind == Quiz.kind(other) else { return false }
        let a = rest(item).split(separator: ":").map(String.init), b = rest(other).split(separator: ":").map(String.init)
        switch kind {
        case .ending, .foreign, .built, .section, .chain, .pattern, .swap, .modal, .modern, .subject: return true
        case .long: return a[0] == b[0]
        case .goes: return a[0] == b[0]
        case .made, .numeral, .chart:
            guard a.count == 2, b.count == 2, a[0] == b[0], !(a[1] + b[1]).contains("+") else { return false }
            // The same root with another kind of chord, or the same chord over another note.
            return chord(a[1]).semitones == chord(b[1]).semitones
        case .ornament: return [["trill", "short", "mordent"], ["turn", "inverted-turn", "delayed-turn"], ["crushed", "leaning", "several"]].contains { $0.contains(a[0]) && $0.contains(b[0]) }
        case .sign, .word: return meanings.contains { own in own.ids.contains(a[0]) && meanings.contains { $0.group == own.group && $0.ids.contains(b[0]) } }
        default: return false
        }
    }

    static let ornaments = ["trill": "Trill", "short": "Short trill", "mordent": "Mordent", "turn": "Turn", "inverted-turn": "Inverted turn", "delayed-turn": "Turn after the note", "rolled": "Rolled chord",
                            "crushed": "Small note with a stroke", "leaning": "Small note without a stroke", "several": "Several small notes"]
    /// What signs and words ask for. Those of one group are the other answers to choose from; `not`: too near to stand beside it.
    static let meanings: [(group: String, ids: [String], text: String, not: [String])] = [
        ("touch", ["staccato"], "Short, half of its time", []), ("touch", ["staccatissimo"], "As short as possible", []), ("touch", ["accent"], "Louder than the notes around it", ["sf"]),
        ("touch", ["strong-accent"], "Much louder than the notes around it", ["sf"]), ("touch", ["tenuto", "ten."], "Held for its whole time, with weight", ["sostenuto"]), ("touch", ["detached-legato"], "A little apart, with weight", []),
        ("touch", ["fermata"], "Held longer than written", []), ("touch", ["breath-mark"], "A short gap after the note", []), ("touch", ["caesura"], "The music stops for a moment", []),
        ("level", ["ppp"], "Softer than very soft", []), ("level", ["pp"], "Very soft", []), ("level", ["p"], "Soft", ["sotto_voce"]), ("level", ["mp"], "Rather soft", []), ("level", ["mf"], "Rather loud", []), ("level", ["f"], "Loud", []),
        ("level", ["ff"], "Very loud", []), ("level", ["fff"], "Louder than very loud", []), ("level", ["sf", "sfz", "fz"], "This note or chord with force", ["accent", "strong-accent", "rf"]), ("level", ["rf"], "These notes stronger", ["sf"]),
        ("level", ["fp"], "Loud, and soft right after it", ["sfp"]), ("level", ["sfp"], "With force, and soft right after it", ["fp"]),
        ("change", ["crescendo", "cresc."], "Gradually louder", []), ("change", ["diminuendo", "dim."], "Gradually softer", ["morendo"]), ("change", ["rit."], "Gradually slower", ["allargando", "morendo", "meno_mosso"]),
        ("change", ["accel."], "Gradually faster", ["più_mosso"]), ("change", ["a_tempo"], "Back to the speed before", []), ("change", ["più_mosso"], "Faster from here on", ["accel."]), ("change", ["meno_mosso"], "Slower from here on", ["rit.", "allargando"]),
        ("change", ["allargando"], "Broader and slower", ["rit.", "meno_mosso", "morendo"]), ("change", ["morendo"], "Dying away", ["dim.", "rit.", "allargando"]), ("change", ["rubato"], "Freely in time", []), ("change", ["subito"], "At once", []), ("change", ["poco_a_poco"], "Little by little", []),
        ("character", ["dolce"], "Sweetly, gently", ["grazioso"]), ("character", ["espress."], "With expression", ["cantabile"]), ("character", ["cantabile"], "Singing", ["espress."]), ("character", ["leggiero"], "Lightly", []), ("character", ["agitato"], "Restless", []),
        ("character", ["tranquillo"], "Calm", []), ("character", ["con_fuoco"], "With fire", []), ("character", ["grazioso"], "Gracefully", ["dolce"]), ("character", ["sotto_voce"], "In a low voice, softly", ["p", "pp"]),
        ("character", ["legato"], "Without gaps between the notes", []), ("character", ["marcato"], "Each note stressed", []), ("character", ["sostenuto"], "Sustained, a little held back", ["tenuto"]), ("character", ["simile"], "Go on in the same way", []),
        ("hands", ["una_corda"], "With the left pedal", []), ("hands", ["tre_corde"], "Without the left pedal", []), ("hands", ["pedal", "con_pedale"], "With the right pedal", []), ("hands", ["senza_pedale"], "Without the right pedal", []),
        ("hands", ["m.d."], "With the right hand", []), ("hands", ["m.s."], "With the left hand", []),
    ]
    /// Its own meaning among four others, first of those that are much like it, and where it stands.
    static func meanings(for id: String) -> (all: [String], right: Int)? {
        guard let own = meanings.first(where: { $0.ids.contains(id) }) else { return nil }
        var some = [own]
        for next in meanings.shuffled().sorted(by: { ($0.group == own.group ? 0 : 1) < ($1.group == own.group ? 0 : 1) }) where some.count < 5 && next.text != own.text {
            if !some.contains(where: { !Set($0.not).isDisjoint(with: next.ids) || !Set(next.not).isDisjoint(with: $0.ids) }) { some.append(next) }
        }
        let all = some.map(\.text).shuffled()
        return all.firstIndex(of: own.text).map { (all, $0) }
    }

    /// "alto:3": the clef, and the note that stands so many places above its lowest line.
    static func place(_ rest: String) -> (Clef, Int)? {
        let parts = rest.split(separator: ":").map(String.init)
        guard parts.count == 2, let clef = Clef(rawValue: parts[0]), let place = Int(parts[1]) else { return nil }
        return (clef, clef.bottom + place)
    }
}

extension Quiz {
    /// Questions with the same few answers for all their items: what is asked, and each answer by its name in the item, the most frequent first.
    struct Sort { let title: String, asks: String, all: [(id: String, name: String, why: String)] }

    static let sorts: [String: Sort] = [
        "chain": Sort(title: "Chain of chords", asks: "How do the roots of the coloured chords move?", all: [
            ("fifths", "Down by fifths", "Each chord leads to the next as V leads to I. It is the most frequent chain of all."),
            ("between", "To and fro between two chords", "Two chords take turns, as a pattern over which a tune can go on."),
            ("down", "Down by step", "Each root is the next note below, as in i – ♭VII – ♭VI – V."),
            ("up", "Up by step", "Each root is the next note above, as in IV – V – vi."),
            ("thirds", "Down by thirds", "Each root is a third below, as in I – vi – IV – ii: two notes stay each time.")]),
        "pattern": Sort(title: "Pattern", asks: "The coloured bars come again right after. Where?", all: [
            ("down1", "A step lower", "The same steps and leaps, each note one letter lower: a sequence."), ("up1", "A step higher", "The same steps and leaps, each note one letter higher: a sequence."),
            ("down2", "A third lower", "The same steps and leaps, two letters lower: a sequence, too."), ("up2", "A third higher", "The same steps and leaps, two letters higher: a sequence, too."),
            ("up3", "A fourth higher", "The same steps and leaps, three letters higher: a sequence, too, as over I and then IV."), ("down3", "A fourth lower", "The same steps and leaps, three letters lower: a sequence, too."),
            ("up4", "A fifth higher", "The same steps and leaps, four letters higher: a sequence, too."), ("down4", "A fifth lower", "The same steps and leaps, four letters lower: a sequence, too.")]),
        "swap": Sort(title: "Chord with a task", asks: "What does the coloured chord do here?", all: [
            ("dominant", "Dominant of the chord after it", "A seventh chord a fifth above the next root, as V7 is above I. Mostly it has a note from outside the key."),
            ("borrowed", "Borrowed from the minor key", "The key is major, and the chord has the ♭6 of the minor key on the same tonic."),
            ("tritone", "In place of the dominant, a tritone away", "It has the same third and seventh as the dominant, turned round, and its root falls a half step."),
            ("joins", "Diminished, to join its two neighbours", "Its root lies between those of the chords around it, a half step from each."),
            ("backdoor", "Dominant on ♭7, by the back door", "♭VII7 goes up a step to I, mostly with iv before it.")]),
        "modal": Sort(title: "Scale of a passage", asks: "Which scale does the passage keep to?", all: [
            ("major", "Major", "A major third above the tonic, a leading note below it, and the fourth a half step above the third."), ("minor", "Natural minor", "A minor third, ♭6 and ♭7: no leading note."),
            ("harmonic", "Harmonic minor", "Minor with a raised 7, which leads to the tonic."), ("mixolydian", "Mixolydian", "Major with ♭7."), ("dorian", "Dorian", "Minor with a major sixth and ♭7."),
            ("lydian", "Lydian", "Major with ♯4."), ("phrygian", "Phrygian", "Minor with ♭2.")]),
        "modern": Sort(title: "New harmony", asks: "What are the coloured notes made of?", all: [
            ("cluster", "Notes side by side, a cluster", "Three or more neighbours at once, for their colour, or as notes added to a chord."), ("parallel", "One chord moved in parallel", "The hand keeps its shape and moves: the chord is a thicker line, and does not lead anywhere."),
            ("pentatonic", "The pentatonic scale", "Five notes without half steps, as the black keys."), ("fourths", "Fourths on top of each other", "Stacked fourths, where older music stacks thirds: the chord has no clear root."),
            ("wholetone", "The whole-tone scale", "Only whole steps: no leading note, no perfect fifth, and so no home.")]),
        "subject": Sort(title: "Second voice", asks: "With the coloured note a second voice brings the tune of the first one. Where does it begin?", all: [
            ("octave-down", "An octave lower", "The same notes in the other hand: so most inventions begin."), ("fifth-up", "A fifth higher", "The answer of a fugue: the subject in the key of V."), ("fourth-down", "A fourth lower", "The answer of a fugue: the subject in the key of V, below the first voice."),
            ("octave-up", "An octave higher", "The same notes, in a higher voice."), ("fifth-down", "A fifth lower", "The tune in the key of IV, or a tune that began on V."), ("fourth-up", "A fourth higher", "The tune in the key of IV, or a tune that began on V."),
            ("same", "On the same notes", "A canon at the unison: both voices sing the same.")]),
        "long:sonata": Sort(title: "Sonata", asks: "The first line is how the movement begins. What begins below it, from later on?", all: [
            ("recapitulation", "The first theme again, in its own key", "The recapitulation: from here on the first part comes once more, now without leaving the key."),
            ("development", "The development", "After the double bar: the themes in parts and in other keys, on the way back to the first one."),
            ("second", "The second theme", "A new theme, in the key of V, or in minor in that of ♭III. In the recapitulation it stands in the home key."),
            ("coda", "The coda", "What still comes when all of the first part has come again.")]),
        "long:dance": Sort(title: "Dance", asks: "The first line is how the dance begins. What begins below it, from later on?", all: [
            ("second", "Its second part", "After the first double bar: the tune goes on, mostly in the key of V, in minor often in that of ♭III."), ("return", "Its first tune again", "The first tune comes back within the second part, in the home key."),
            ("trio", "The trio", "A second dance that contrasts with the first. After it the first one is played again.")]),
        "long:rondo": Sort(title: "Rondo", asks: "The first line is the refrain. What begins below it, from later on?", all: [
            ("refrain", "The refrain", "It comes back again and again, in the same key."), ("signs", "An episode with another signature", "Something new between two refrains: it often goes to minor, or from minor to major.")]),
        "long:varied": Sort(title: "Variation", asks: "The first line is the theme, and below it a variation begins. What has changed most?", all: [
            ("right", "Faster notes in the right hand", "The tune is hidden in the fast notes: it often lies on the beats."), ("left", "Faster notes in the left hand", "The tune stays, and what is below it moves."),
            ("minor", "It is in minor", "The same harmonies in minor: most sets have one such variation."), ("metre", "Another metre", "The same harmonies with other beats: so is often the last variation.")]),
    ]

    /// The answers to which an item belongs, and its own among them: "long:sonata:coda" is "coda" of "long:sonata".
    static func sort(_ item: String) -> (sort: Sort, id: String)? {
        guard let end = item.lastIndex(of: ":"), let sort = sorts[String(item[..<end])], case let id = String(item[item.index(after: end)...]), sort.all.contains(where: { $0.id == id }) else { return nil }
        return (sort, id)
    }
}

extension Question {
    /// A written question. After the answer it can be heard.
    /// `most`: how hard a passage of a real piece may be to read, 1 to 10.
    static func theory(_ item: String, in key: MusicKey, tempo: Int, met: Bool = false, most level: Double = 10) -> Question? {
        guard let kind = Quiz.kind(item), kind.isTheory else { return nil }
        if kind.isExample { return example(item, in: key, met: met, most: level) }
        var out = Question(item: item, kind: kind, key: key)
        let rest = Quiz.rest(item), parts = rest.split(separator: ":").map(String.init), home = tonic(key, from: 57)
        /// A chord in close position with its root from E3 to E♭4.
        func chord(_ numeral: Numeral) -> [Written] {
            let own = numeral.root(in: key, most: 2)
            var root = Written(step: own.letter, alter: own.alter)
            while root.key < 52 { root.step += 7 }
            return numeral.type.intervals.map { above(root, $0.letters, $0.semitones) }
        }
        func symbol(_ numeral: Numeral) -> String { numeral.symbol(in: key, most: 2) }
        /// An augmented sixth: the flat sixth below, the raised fourth above, and what lies between.
        func sixth(_ name: String) -> [Written] {
            let more: [(Int, Int)] = name.hasPrefix("Ger") ? [(9, 15)] : name.hasPrefix("Fr") ? [(8, 14)] : []
            return ([(5, 8), (7, 12)] + more + [(10, 18)]).map { above(tonic(key, from: 45), $0.0, $0.1) }
        }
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
            guard let (letters, size) = Quiz.distance(rest), case let place = Quiz.places(letters, size), let degree = place.low.randomElement() else { return nil }
            // From one note of the key to another one.
            var low = above(tonic(key, from: 48), degree, place.scale[degree])
            if low.key > 64 { low.step -= 7 }
            let isUp = rest.hasPrefix("u"), high = above(low, letters, size), (first, second) = isUp ? (low, high) : (high, low)
            (out.answer, out.given, out.asks) = ([[second]], [[first]], "In \(key.full): play the \(named?.name ?? Quiz.sizes[size]) \(isUp ? "above" : "below") \(Chord.name(first))")
            out.says = Chord.name(second)
        case .place:
            guard let degree = Int(rest.dropFirst(5)), Quiz.degrees.indices.contains(degree) else { return nil }
            out.answer = [[above(home, [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6][degree], degree)]]
            (out.asks, out.says) = ("Play \(Quiz.degree(degree, minor: key.isMinor)) in \(key.full)", Chord.name(out.answer[0][0]))
        case .numeral:
            guard parts.count == 2 else { return nil }
            out.asks = "Play \(parts[1]) in \(key.full)"
            if parts[1].hasSuffix("+6") {
                // With another note at the bottom it is no sixth: from the raised fourth up to the flat sixth is a third.
                (out.answer, out.turned) = ([sixth(parts[1])], true)
                out.says = out.answer[0].map(Chord.name).joined(separator: " ")
            } else if case let own = Quiz.chord(parts[1]), let bass = own.bass {
                // What lies below that note goes above it.
                let all = chord(own), low = own.type.intervals.firstIndex { $0.letters + 1 == bass } ?? 0
                out.answer = [all[low...] + all[..<low].map { Written(step: $0.step + 7, alter: $0.alter) }]
                (out.lacks, out.turned, out.says) = ([bass == 5 ? [] : fifth(own)], true, symbol(own))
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
            // Any chord that leads to the dominant makes a half cadence, not only the tonic.
            if own.id == "half" {
                let all = key.isMinor ? ["iv", "ii°", "♭VI", "♭II", "V/V", "vii°/V", "iv7", "iiø7", "♭VImaj7", "V7/V", "vii°7/V"] : ["IV", "ii", "vi", "iii", "V/V", "vii°/V", "ii7", "IVmaj7", "vi7", "Imaj7", "iii7", "V7/V", "vii°7/V", "viiø7/V"]
                out.others = [0: all.map { name in
                    let numeral = Quiz.chord(name)
                    return Other(notes: chord(numeral), lacks: fifth(numeral), name: name, says: "\(symbol(numeral)) – \(symbol(chords[1]))")
                } + (key.isMinor ? ["It+6", "Fr+6", "Ger+6"] : []).map { Other(notes: sixth($0), lacks: [], name: $0, says: "\($0) – \(symbol(chords[1]))") }]
            }
            // Chords with a seventh are named: nothing else tells that they have one.
            let text = chords.map(\.text).joined(separator: "–")
            (out.names, out.asks) = (chords.map(\.text), own.id == "two" ? "Play \(text) in \(key.full)" : own.id == "backdoor" ? "Play the backdoor cadence, \(text), in \(key.full)" : own.id == "full" ? "Play the cadence \(text) in \(key.full)" : "Play a \(own.id == "neapolitan" ? own.name : own.name.prefix(1).lowercased() + own.name.dropFirst()) in \(key.full)")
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
        case .circle: guard out.encircle() else { return nil }
        default: return nil
        }
        // Of what is tapped the tonic of the key.
        let beat = 60 / Double(tempo), heard = out.isTapped ? [[home]] : out.answer
        for (index, moment) in heard.enumerated() {
            let short = heard.count > 4 ? 0.5 : 1.0
            out.sounds += moment.map { Sheet.Sounding(key: $0.key, on: Double(index) * short * beat, off: (Double(index) * short + (index == heard.count - 1 ? 1.5 : 0.95 * short)) * beat) }
        }
        return out.answer.joined().allSatisfy { (21...108).contains($0.key) && abs($0.alter) <= 2 } ? out : nil
    }
}
