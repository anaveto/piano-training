import Foundation

/// What the words and signs in the name of a question of Playing by ear or Theory mean. The notes and distances in the examples are read from the question itself.
extension Quiz {
    /// The name of such an item, or what is said of it, is the answer: it waits until the answer stands there.
    static func isAnswer(_ item: String) -> Bool {
        guard let kind = kind(item) else { return true }
        return !kind.isTheory || kind == .clef || kind == .circle || kind.isExample || kind == .signature && item.contains("tonic")
    }

    /// One to three short sentences for the item, with an example in C, or in G where the question itself is in C. Nothing for a written note and for tunes.
    static func explained(_ item: String, besides key: MusicKey? = nil) -> String? {
        let rest = rest(item), parts = rest.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        switch kind(item) {
        case .interval: return Int(rest.dropFirst()).flatMap { interval($0, String(rest.prefix(1)), besides: key) }
        case .above:
            let way = String(rest.prefix(1))
            if let size = Int(rest.dropFirst()) { return interval(size, way, besides: key) }
            guard let own = qualities.first(where: { $0.id == rest.dropFirst() }) else { return nil }
            let isWide = own.id.hasPrefix("A"), usual = sizes[own.semitones + (isWide ? -1 : 1)]
            return "A half step \(isWide ? "wider" : "narrower") than a \(usual): \(own.semitones) half steps, \(own.letters + 1) letters counting both ends." + example(own.letters, own.semitones, way, besides: key)
        case .degree, .place: return Int(rest.dropFirst(5)).flatMap { place($0, isMinor: rest.hasPrefix("minor"), besides: key) }
        case .chord: return parts.count == 2 ? Int(parts[1]).flatMap { chord(parts[0], $0, besides: key) } : nil
        case .mode, .scale: return scale(rest, besides: key)
        case .bass, .progression: return progression(rest, isBass: kind(item) == .bass, besides: key)
        case .name: return rest.count > 1 ? black(rest) : nil
        case .signature: return Int(rest.drop { !$0.isNumber }).map { signature(MusicKey(rawValue: $0), isTonic: rest.hasPrefix("tonic")) }
        case .numeral: return parts.count == 2 ? numeral(item, parts[1], isMinor: parts[0] == "minor", besides: key) : nil
        case .cadence:
            let home = home(parts[0] == "minor", besides: key)
            guard parts.count == 2, let text = cadenceTexts[parts[1]], let own = Question.theory(item, in: home, tempo: 90) else { return nil }
            return text + " In \(home.full): \(own.says)."
        case .tones: return tones(item, rest, besides: key)
        case .figures: return figures(rest, besides: key)
        case .circle: return Fifths.explained(item)
        case .clef:
            guard let (clef, step) = place(rest) else { return nil }
            let line = ["first", "second", "third", "fourth", "fifth"][(28 - clef.bottom) / 2], far = step - 28
            return "The \(clef) clef marks middle C, on the \(line) line from below. Each line and each space from there is one letter further: this one is \(far == 0 ? "middle C itself" : "\(abs(far)) \(abs(far) == 1 ? "letter" : "letters") \(far > 0 ? "above" : "below") it")."
        case .made:
            guard parts.count == 2 else { return nil }
            return "Each note once, close together, the lowest at the bottom." + (numeral("numeral:" + rest, parts[1], isMinor: parts[0] == "minor", besides: key).map { " " + $0 } ?? "")
        case .leads:
            guard parts.count == 2 else { return nil }
            let own = Quiz.parts(parts[1]), goal = own.goal ?? (parts[0] == "minor" ? "i" : "I")
            return "\(parts[1]) wants to go to \(goal). " + (own.chord.hasPrefix("V") ? "Its third is a half step below the goal and goes up" + (own.chord.hasSuffix("7") ? "; its seventh goes a step down." : ".") : "Its root is a half step below the goal and goes up; the others go down by step.")
        case .home: return parts.count > 1 ? "The signs at the clef belong to the key of the whole piece. Here it has gone to another one: look which signs stand in the bars, and on which chord it comes to rest."
            : "The signs at the clef leave two keys. The one is home whose fifth leads to it: look at the last bass note, and in minor for a raised 7."
        case .ending: return ["perfect": "V, then I, both on their roots, with the tonic in the tune: the strongest ending, a full stop.", "imperfect": "V, then I, but the tune ends on 3 or 5, or a chord is turned: a rest, no full stop.",
                              "half": "The phrase stops on V, as a question does: an answer follows.", "deceptive": "V leads home, but another chord comes, mostly vi: the music has to go on.", "plagal": "IV, then I, as the Amen of a hymn."][rest]
        case .foreign: return ["passing": "It fills the way between two notes of the chord, step by step in one direction.", "neighbour": "It goes a step away from a note of the chord and comes back to it.",
                               "suspension": "It belonged to the chord before, stays while the chord changes, and falls a step.", "appoggiatura": "It comes by a leap, on a strong beat, and leans on the note a step beside it.",
                               "anticipation": "It belongs to the next chord and is there a moment too early."][rest]
        case .moved: return "New signs in the bars tell it. A sharp that stays is often the 7 of the new key, a flat its 4. The new key is sure where its V goes to its I."
        case .chart: return parts.count == 2 ? "Count from the tonic of the key to the root of the symbol." + (numeral("numeral:" + rest, parts[1], isMinor: parts[0] == "minor", besides: key).map { " " + $0 } ?? "") : nil
        case .aims: return parts.count == 2 ? "Each of the three has its root a fifth below the one before, as Dm7, G7 and C. In front of \(parts[1]) the ii has a small third and the V a seventh, whichever key the tune is in." : nil
        case .suits:
            guard parts.count == 2 else { return nil }
            return Quiz.parts(parts[1]).goal != nil ? "Keep the notes of the key; only those of the chord take the place of their neighbours. Where the tune leaves it open, ♭9 and 9 are both right, 4 and ♯4, and ♭13 and 13."
                : "The chord comes from outside the key: play its own notes, and between them those of the key as far as they are a step away. Where the tune leaves it open, both kinds of a note are right."
        case .returns: return ["first": "Most tunes say their first part again, often with another ending. Look for the same first notes over the same chords.",
                               "bridge": "The bridge is a part that was not there yet, mostly after the first part came twice. It often begins on another chord than I, and leads back to the first part.",
                               "chorus": "The verse tells the story, each time with other words; the chorus comes back with the same ones, and mostly has the title. It begins where the tune starts something new after the verse has come to rest."][rest]
        case .built: return rest == "blues" ? "Twelve bars: four on I, two on IV and two on I, then V or ii–V and home." : "Each letter is a part; the same letter is the same tune, though its last bars may differ. " + ["AABA": "B is the bridge.", "ABAC": "Two halves begin alike and end otherwise.", "ABAB": "Two halves are the same.", "AABC": "The first part comes twice, then two new ones.", "ABCD": "Nothing comes back."][rest, default: ""]
        case .section: return ["again": "The same tune as at the beginning.", "bridge": "A new tune, in the middle, that leads back to the first part.", "last": "The tune of the beginning, after the bridge."][rest]
        case .goes: return parts.count == 2 ? ["leading": "The leading note, the third of a V chord or the root of a vii chord, lies a half step below the tonic of the next chord, and pulls up to it.", "seventh": "The seventh of a chord wants to go down a step, mostly to the third of the next chord.",
                                                "ninth": "The seventh of vii°7 lies a half step above the fifth of the next chord, and goes down to it."][parts[1]].map { $0 + (parts[0] == "applied" ? " The key is for a moment that of the chord that follows." : "") } : nil
        case .ornament: return ["trill": "The note and the one above it in quick turns, as long as the note lasts. Bach and his time begin on the note above; later pieces mostly on the note itself. Both are right here.",
                                "short": "The wavy line without a stroke: the note, the one above it, and the note again. Bach begins on the note above. Both are right here. Many books call it an upper mordent.", "mordent": "The wavy line with a stroke: the note, the one below it, and the note again. Many books call it a lower mordent.",
                                "turn": "Around the note: the one above, the note, the one below, the note.", "inverted-turn": "Around the note from below: the one below, the note, the one above, the note.", "delayed-turn": "The sign stands to the right of the note: first the note, then the turn.",
                                "rolled": "The wavy line before a chord: its notes quickly one after the other, from the lowest up.", "crushed": "With a stroke through its stem: as short as possible, just before the beat or right on it.",
                                "leaning": "Without a stroke, in older music: on the beat, and as long as half of the note after it, or two thirds where that one has a dot. In later music often short, just before the beat.", "several": "Quickly one after the other, just before the note; in older music from the beat on."][rest]
        case .sign where rest.hasPrefix("8v"): return rest == "8va" ? "Everything under the line sounds an octave higher than it stands." : "Everything over the line sounds an octave lower than it stands."
        case .word where rest == "a_tempo": return "A tempo: back to the speed before the change. Tempo I or tempo primo: back to the speed of the beginning."
        case .sign, .word: return meanings.first { $0.ids.contains(rest) }.map { "\(theoryName(item)!): \($0.text.prefix(1).lowercased() + $0.text.dropFirst())." }
        case .onward: return "Each chord by its place in the key, one after the other in time. Between ii, V and I each root lies a fifth below the one before."
        case .between: return "Any major or minor chord can have its own dominant in front of it: the seventh chord whose root lies a fifth above. \(parts.last.map { "Before \($0) that is \($0.lowercased() == "i" ? "V7" : "V7/" + $0)." } ?? "")"
        case .chain, .pattern, .swap, .modal, .modern, .subject, .long: return sort(item).flatMap { sort, id in sort.all.first { $0.id == id }?.why }
        case .carry: return ["chain", "pattern"].compactMap { sort("\($0):\(rest)") }.first.flatMap { sort, id in sort.all.first { $0.id == id }?.why }
        case .repeats: return ["back": "At the bar line with two dots on its left the music goes back to the one with the dots on its right, or to the beginning, once.", "ending": "The bars under 1. come the first time only; the second time those under 2. come in their place.",
                               "capo": "Da capo: once more from the beginning, to the word Fine or to the coda, without the repeats.", "segno": "Dal segno: once more from the sign, an S with a stroke and two dots.", "coda": "After D.C. or D.S.: from “To Coda” to the sign of the coda, a circle with a cross."][rest]
        case .side, .voices, .melody, .whole, .roots, .backed, .hands, .familiar, .phrase, .memory, .bassed, .chorded, .row, .both, .song, .staff, .far, .tune, nil: return nil
        }
    }

    /// C major or C minor; G where the question is in that.
    private static func home(_ isMinor: Bool, besides key: MusicKey?) -> MusicKey {
        let own = MusicKey(rawValue: isMinor ? 19 : 7)
        return own == key ? MusicKey(rawValue: isMinor ? 20 : 8) : own
    }
    private static func names(_ notes: [Written]) -> String { notes.map(Chord.name).joined(separator: " ") }
    private static func ordinal(_ number: Int) -> String { "\(number)\(["st", "nd", "rd"].indices.contains(number - 1) ? ["st", "nd", "rd"][number - 1] : "th")" }
    private static func steps(_ count: Int) -> String { count == 1 ? "a half step" : "\(count) half steps" }

    // MARK: Intervals

    private static func interval(_ size: Int, _ way: String, besides key: MusicKey?) -> String? {
        let letters = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7, 8, 8, 9, 9]
        guard letters.indices.contains(size), size > 0 else { return nil }
        let what = switch size {
        case 1: "From one key to the next, black or white. It is also called a minor second."
        case 2: "Two half steps: one key in between, black or white. It is also called a major second."
        case 6: "Six half steps, half an octave."
        case 12: "The next key with the same name, 12 half steps away."
        case 13...: "An octave and a \(sizes[size - 12]): \(size) half steps."
        default: "\(size) half steps, \(letters[size] + 1) letters counting both ends."
        }
        return what + example(letters[size], size, way, besides: key)
    }

    /// " From C up to G." The first white key from C on that needs no double sign at the other end.
    private static func example(_ letters: Int, _ semitones: Int, _ way: String, besides key: MusicKey?) -> String {
        let up = way == "d" ? -1 : 1, not = key.map { Question.tonic($0, from: 60).step % 7 }
        let all = [28, 32, 29, 33, 30, 31, 34].filter { $0 % 7 != not }.map { Written(step: $0, alter: 0) }.map { ($0, Question.above($0, up * letters, up * semitones)) }
        guard let (first, second) = all.first(where: { $0.1.step == $0.0.step + up * letters && abs($0.1.alter) < 2 }) else { return "" }
        return way == "t" ? " \(Chord.name(first)) and \(Chord.name(second)) together." : " From \(Chord.name(first)) \(up > 0 ? "up" : "down") to \(Chord.name(second))."
    }

    /// F♯, B♭, and the four that are white keys.
    private static func black(_ name: String) -> String {
        let isSharp = name.hasSuffix("♯"), letter = String(name.prefix(1)), white = ["E♯": "F", "B♯": "C", "C♭": "B", "F♭": "E"][name]
        return "\(isSharp ? "♯ makes a note a half step higher" : "♭ makes a note a half step lower"): " + (white.map { "there is no black key, so \(name) is the white key \($0)." } ?? "the black key just \(isSharp ? "right" : "left") of \(letter).")
    }

    // MARK: Places of the key

    private static func place(_ degree: Int, isMinor: Bool, besides key: MusicKey?) -> String? {
        guard degrees.indices.contains(degree) else { return nil }
        let major = [0, 2, 4, 5, 7, 9, 11], minor = [0, 2, 3, 5, 7, 8, 10], number = Int(degrees[degree].filter(\.isNumber))!, usual = (isMinor ? minor : major)[number - 1]
        let home = home(isMinor, besides: key), tonic = Question.tonic(home, from: 60)
        func note(_ semitones: Int) -> String { Chord.name(Question.above(tonic, number - 1, semitones)) }
        let own = note(degree), scale = "the \(ordinal(number)) note of the \(isMinor ? "minor" : "major") scale"
        if degree == 0 { return "The first note of the key, its home. In \(home.full): \(own)." }
        if degree == usual {
            return "T\(scale.dropFirst()), \(steps(degree)) above the first\(isMinor && minor[number - 1] != major[number - 1] ? "; ♭ because it is a half step lower than in major" : ""). In \(home.full): \(own)."
        }
        let sign = degree > usual ? "higher" : "lower"
        return (isMinor && major[number - 1] == degree ? "♮ means the major scale: its \(ordinal(number)) note, a half step higher than in minor." : "\(degree > usual ? "♯" : "♭"): \(scale), a half step \(sign).")
            + " In \(home.full): \(own) instead of \(note(usual))."
    }

    // MARK: Chords

    /// What a chord is made of, in half steps from its root.
    private static func shape(_ type: ChordType) -> String {
        let named = ["": "a major chord", "m": "a minor chord", "dim": "a diminished chord (°), minor with a low fifth", "7": "a major chord with a low seventh, a whole step below the octave", "maj7": "a major chord with a high seventh, a half step below the octave",
                     "m7": "a minor chord with a low seventh, a whole step below the octave", "m7♭5": "a minor chord with a low fifth and a low seventh (ø)", "dim7": "a chord of thirds of 3 half steps each (°7)"]
        return named[type.rawValue] ?? "a chord"
    }

    private static func chord(_ name: String, _ turn: Int, besides key: MusicKey?) -> String? {
        guard let type = ChordType(rawValue: name), turn < type.intervals.count else { return nil }
        let isMinor = type.intervals.contains { $0.letters == 2 && $0.semitones == 3 }, root = Question.tonic(home(isMinor, besides: key), from: 60), scale = [0, 2, 4, 5, 7, 9, 11]
        let numbers = type.intervals.map { own in
            let far = own.semitones - scale[own.letters % 7] - 12 * (own.letters / 7)
            return (far < 0 ? String(repeating: "♭", count: -far) : String(repeating: "♯", count: far)) + "\(own.letters + 1)"
        }
        let notes = type.intervals.map { Question.above(root, $0.letters, $0.semitones) }
        let low = turn == 0 ? "" : " Its \([2: "third", 4: "fifth", 6: "seventh"][type.intervals[turn].letters] ?? "\(type.intervals[turn].letters + 1)th") is lowest here: \(names(Array(notes[turn...] + notes[..<turn])))."
        return "\(numbers.joined(separator: " ")), counted along the major scale from the root. \(Chord.name(root))\(name): \(names(notes))." + low
    }

    private static func numeral(_ item: String, _ text: String, isMinor: Bool, besides key: MusicKey?) -> String? {
        let home = home(isMinor, besides: key)
        guard let own = Question.theory(item, in: home, tempo: 90) else { return nil }
        let notes = names(own.answer[0]), end = " In \(home.full): \(own.says == notes ? "" : own.says + ", ")\(notes)."
        if text.hasSuffix("+6") {
            let more = text.hasPrefix("Ger") ? "German sixth: ♭6, 1, ♭3 and ♯4." : text.hasPrefix("Fr") ? "French sixth: ♭6, 1, 2 and ♯4." : "Italian sixth: ♭6, 1 and ♯4."
            return more + " It leads to V: the lowest and the highest note each move out a half step, to 5." + end
        }
        let (name, figure, goal) = parts(text)
        if let bass = chord(text).bass { return "\(name)\(goal.map { " of the key of \($0)" } ?? "") with its \([3: "third", 5: "fifth", 7: "seventh"][bass]!) as the lowest note: that is what \(figure) says." + (["I6/4", "i6/4"].contains(text) ? " Before V many books count it as a part of V and write cad. 6/4." : "") + end }
        if let goal {
            return "The \(name) of another key, as if \(goal) were home. In \(home.full) \(goal) is \(chord(goal).symbol(in: home)); its \(name) is \(own.says), \(notes)."
        }
        let numeral = chord(text), usual = (isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11])[numeral.letter], far = numeral.semitones - usual
        return "On the \(ordinal(numeral.letter + 1)) note of the \(isMinor ? "minor" : "major") key\(far != 0 ? ", a half step \(far > 0 ? "higher" : "lower")" : name.hasPrefix("♭") ? ", ♭ because it is lower than in major" : ""): \(shape(numeral.type))." + end
    }

    // MARK: Scales

    private static let scaleTexts = [
        "minor": "The notes of the major scale that begins three half steps higher.",
        "harmonic": "Natural minor with a high 7, so that a half step leads home.",
        "melodic": "Upwards 6 and 7 are high, as in major; downwards it is natural minor.",
        "jazz": "Melodic minor as it goes up, the same way down.",
        "chromatic": "Every key, black and white: twelve half steps.",
        "minorBlues": "The minor pentatonic scale and ♯4, also written ♭5: a blue note. Many books call ♭3 and ♭7 blue notes, too.",
        "majorBlues": "The major pentatonic scale and the low third before the high one.",
        "bebop": "Both sevenths, so that in eighths the chord notes fall on the beat.",
        "sixthDiminished": "Major with one more note, between 5 and 6.",
        "minorSixthDiminished": "Melodic minor upwards with one more note, between 5 and 6.",
        "wholeTone": "Whole steps only: six notes.",
        "wholeHalf": "A whole step and a half step in turn: eight notes.",
        "halfWhole": "A half step and a whole step in turn: eight notes.",
        "augmentedScale": "Three half steps and one half step in turn: six notes.",
        "hirajoshi": "Five notes of a Japanese tuning: 1 2 ♭3 5 ♭6. Some books begin the same notes elsewhere under this name.",
    ]

    private static func scale(_ id: String, besides key: MusicKey?) -> String? {
        guard let own = Material.named[id] else { return nil }
        let sharps = key?.sharps == -own.fifths ? 1 - own.fifths : -own.fifths
        guard let line = Question.scale(id, in: MusicKey(rawValue: sharps + (own.isMinor ? 22 : 7)), from: 60) else { return nil }
        let keys = own.steps.map { [0, 2, 4, 5, 7, 9, 11][$0.step % 7] + $0.alter }
        func sign(_ step: (step: Int, alter: Int)) -> String { (step.alter < 0 ? "♭" : step.alter > 0 ? "♯" : "") + "\(step.step + 1)" }
        var text = scaleTexts[id] ?? ""
        if text.isEmpty, own.group == .modes {
            // Against major or natural minor, and where it lies in a scale that is known.
            let isLow = own.isMinor, usual = isLow ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11], off = own.steps.indices.filter { keys[$0] != usual[$0] }
            func turned(_ scale: [Int]) -> Int? { scale.indices.first { start in scale.indices.map { (scale[(start + $0) % 7] - scale[start] + 12) % 12 } == keys } }
            let source = turned([0, 2, 4, 5, 7, 9, 11]).map { ("major", $0) } ?? turned([0, 2, 3, 5, 7, 9, 11]).map { ("rising melodic minor", $0) }
            let signs = off.map { isLow && keys[$0] > usual[$0] ? "a high \($0 + 1)" : isLow ? "a low \($0 + 1)" : sign(own.steps[$0]) }
            text = "\(isLow ? "Natural minor" : "Major") with \(signs.count > 1 ? signs.dropLast().joined(separator: ", ") + " and " : "")\(signs.last ?? "")." + (source.map { " The same notes as a \($0.0) scale from its \(ordinal($0.1 + 1)) note." } ?? "")
        } else if text.isEmpty, id != "major" { text = "\(own.steps.count == 5 ? "Five" : "\(own.steps.count)") notes: \(own.steps.map(sign).joined(separator: " ")), counted along the major scale." } else if text.isEmpty {
            text = "Whole steps, but half steps from 3 to 4 and from 7 to 8."
        }
        return text + " From \(Chord.name(line[0][0])): \(names(line.map { $0[0] }))."
    }

    // MARK: Chords in a row

    private static let cadenceTexts = [
        "perfect": "V, then home: the strongest ending.", "plagal": "IV, then home: the Amen at the end of a hymn.", "half": "It stops on V, like a question.", "deceptive": "After V comes not home but a chord close to it: a surprise.",
        "full": "Away from home, to V, and back.", "two": "The usual ending in jazz: each root is a fifth below the one before.", "neapolitan": "Before V, a major chord on the 2nd note, lowered a half step; in pieces mostly with its third as the lowest note, ♭II6.",
        "backdoor": "Home from below: ♭VII7, a whole step below I, instead of V7.",
    ]

    private static let progressionTexts = [
        "Four chords": "The four chords of countless pop songs.", "Fifties": "The chords of many songs of the 1950s.", "Pachelbel's canon": "The chords that go round in Pachelbel's canon.", "Andalusian cadence": "Down step by step from i to V, as in flamenco.",
        "Circle of fifths": "Each root is a fifth below the one before.", "Twelve bars": "The blues: I7, IV7 and V7.", "Quick change": "A blues that goes to IV7 in its second bar.", "Jazz blues": "A blues with more chords on the way home.", "Minor blues": "The blues in minor.",
        "Turnaround": "The last bars of a tune, leading back to its beginning.", "Rhythm changes, middle": "The middle of I Got Rhythm: each root is a fifth below the one before.", "Rhythm changes, beginning": "The first bars of I Got Rhythm.",
        "Backdoor": "Home from below: ♭VII7 instead of V7.", "Tritone substitution": "♭II7 instead of V7: the two share their third and seventh.", "Coltrane changes": "Three keys, each four half steps from the next, as in Giant Steps.",
        "Falling inner line": "One chord stays while a note in it falls by half steps.", "Dorian": "IV is major although the key is minor: that is the high 6 of the Dorian scale.", "Falling bass": "The lowest notes go down the scale.",
        "Rising bass": "The lowest notes climb from I to V.", "Falling bass in minor": "The lowest notes go down from i to V.",
        "To the fifth": "It ends in another key: that of V.", "To the fourth": "It ends in another key: that of IV.", "To the relative minor": "It ends in the minor key with the same signs.", "To the relative major": "It ends in the major key with the same signs.",
        "A half step up": "It ends in the key a half step higher.", "A whole step up": "It ends in the key a whole step higher.", "A whole step down": "It ends in the key a whole step lower.", "A minor third up": "It ends in the key three half steps higher.",
        "A major third up": "It ends in the key four half steps higher.",
    ]

    private static func progression(_ id: String, isBass: Bool, besides key: MusicKey?) -> String? {
        guard let own = Progression.named[id] else { return nil }
        let home = home(own.isMinor, besides: key), letters = own.chords.map(\.text).joined()
        let text = own.name.flatMap { progressionTexts[$0] } ?? "The numerals count the notes of the key." + (letters.contains { "iv".contains($0) } ? " Small ones are minor chords" + (letters.contains { "°ø".contains($0) } ? ", ° and ø diminished ones." : ".") : "")
        let turned = own.chords.first { $0.bass != nil }?.bass.map { " /\($0): the \([3: "third", 5: "fifth", 7: "seventh"][$0]!) of the chord is lowest." } ?? ""
        return text + turned + " In \(home.full): " + own.chords.map { $0.symbol(in: home) }.joined(separator: " – ") + (isBass ? "; its lowest notes \(own.chords.map { Numeral.name($0.low(in: home)) }.joined(separator: " "))." : ".")
    }

    // MARK: Signatures, tones, figures

    private static func signature(_ key: MusicKey, isTonic: Bool) -> String {
        let major = key.isMinor ? key.relative : key, count = abs(key.sharps), home = String(major.full.dropLast(6))
        if isTonic {
            let own = count == 0 ? "No signs: C major." : major.sharps == -1 ? "A single flat: F major." : key.sharps > 0 ? "The last sharp, \(["F", "C", "G", "D", "A", "E", "B"][count - 1])♯, is a half step below the first note of the major key: \(home)." : "The last flat but one names the major key: \(home)."
            return own + (key.isMinor ? " The minor key with the same signs is three half steps lower: \(key.full)." : "")
        }
        let start = key.isMinor ? "\(key.full.prefix(1).uppercased() + key.full.dropFirst()) has the signs of \(major.full), three half steps higher. " : ""
        return start + (major.sharps == -1 ? "F major is the one key with a single flat, B♭." : key.sharps > 0 ? "Sharps come in the order F C G D A E B. The last one is a half step below the first note of the major key, \(home)."
            : "Flats come in the order B E A D G C F. The last but one names the major key, \(home).")
    }

    private static func tones(_ item: String, _ rest: String, besides key: MusicKey?) -> String? {
        let isMinor = rest == "relative:major" || rest.hasPrefix("m") && !rest.hasPrefix("maj"), home = home(isMinor, besides: key)
        guard let own = Question.theory(item, in: home, tempo: 90) else { return nil }
        let root = Chord.name(Question.tonic(home, from: 57)), notes = names(own.answer[0])
        if rest == "tritone" { return "Another chord of the same kind whose root is six half steps away: both have the same third and seventh, swapped. For \(root)7: \(own.says)." }
        if rest.hasPrefix("relative") { return "The \(isMinor ? "major" : "minor") key with the same signs; it is three half steps \(isMinor ? "higher" : "lower"). Of \(home.full): \(own.says), \(notes)." }
        return (["m7♭5", "dim7"].contains(rest) ? "The third and the seventh. Here the low fifth belongs to the kind of chord, too. Of" : "The two notes that tell you what kind of chord it is; root and fifth do not. Of") + " \(root)\(rest): \(notes)."
    }

    private static func figures(_ id: String, besides key: MusicKey?) -> String? {
        guard let own = figures.first(where: { $0.id == id }) else { return nil }
        let isSign = id.contains("#"), home = home(isSign, besides: key), root = Question.tonic(home, from: 57)
        // On the first bass note that the figure stands over.
        func note(_ step: Int) -> Written {
            let order = [3, 0, 4, 1, 5, 2, 6], changed = home.sharps > 0 ? order.prefix(home.sharps) : order.suffix(-home.sharps)
            return Written(step: step, alter: changed.contains(step % 7) ? home.sharps.signum() : 0)
        }
        let low = root.step + own.degrees[0]
        var chords = own.chords.map { [note(low)] + $0.map { note(low + $0) } }
        if isSign, let last = chords.indices.last, let third = own.chords[last].firstIndex(of: 2) { chords[last][third + 1].alter += 1 }
        let counts = own.chords.map { $0.map { "\($0 + 1)" }.joined(separator: " and ") }
        let what = own.chords.count > 1 ? "Two chords over one bass note: first \(counts[0]), then \(counts[1])" : "The chord has \(own.chords[0].dropLast().map { "\($0 + 1)" }.joined(separator: ", ")) and \(own.chords[0].last! + 1)"
        return what + ", counted from the bass note up." + (isSign ? " A sign alone (♯, ♮ or ×) is for the 3; here it raises it by a half step." : "") + " Over \(Chord.name(chords[0][0])): \(chords.map(names).joined(separator: ", then "))."
    }
}
