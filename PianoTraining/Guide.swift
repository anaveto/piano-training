import SwiftUI

/// What an exercise asks for: in one line above it, and at more length behind the info button.
struct Guide: Equatable {
    struct Row: Equatable { let head: String, text: String }

    let title: String
    private(set) var task: String
    var rows: [Row] = []
    /// In a check-up the meaning of the words is a part of the question.
    private(set) var isCheckUp = false

    private init(_ title: String, _ task: String, _ rows: KeyValuePairs<String, String?>) {
        (self.title, self.task) = (title, task)
        self.rows = rows.compactMap { head, text in text.map { Row(head: head, text: $0) } }
    }

    private static let symbols = "The letter is the root: Dm7 stands on D. Nothing behind it, or M: a major chord, 1 3 5. m: a minor chord. 7: with the seventh, a whole step below the octave. maj7: with the seventh a half step below the octave. dim, ø and m7♭5: with a low third and a low fifth. A letter behind a stroke, as in C/E, is the bass note."
    private static let further = " m may stand as −, mi or min, maj7 as Δ, M7 or ma7, 7 as dom7, dim as °, ø as m7♭5. In m(maj7) the m is for the third, the maj7 for the seventh. 5 or (no3): root and fifth alone. 6: with the sixth. sus4 or sus2: the fourth or the second in place of the third; sus alone is sus4. aug or +: with a high fifth. 9, 11 and 13: with the seventh, and with the notes counted on above the octave: 9 is the second, 11 the fourth, 13 the sixth. ♭ or ♯ before a number, or − or +: that note a half step lower or higher. add9, add2 or 2: the ninth without a seventh; add11 or add4: the eleventh. 6/9 or 69: sixth and ninth. alt: fifth and ninth each lowered or raised."
    private static let colours = "Green is right, yellow not quite, red wrong or missing. The sign beside a note says what it was: early, late, short, long, the key that was played in its place. Tap it and it says so in words. Notes held by the pedal count for as long as they sound."
    private static let swing = "Of two eighths, or of two sixteenths where it says 16ths, the first one is longer: about 2 : 1 when they come slowly, nearer to even the faster they come."
    private static let steady = "It stays at the tempo that is set."
    private static let climb = "It begins slowly. Perfect, and it comes a little faster, until the first mistake. Then it goes back to just before that tempo, comes perfect a couple of times there, and is put away until tomorrow. A little every day: the tempo grows over days and weeks by itself, until the exercise is perfect at speed without effort."

    /// How an exercise begins that was never played.
    private static func new(_ subject: Subject, _ settings: Settings) -> String {
        let practice = settings[practice: subject], tries = settings.push.tries
        return (practice == .off ? "It" : "It comes as a practice round, \(practice == .free ? "in free tempo" : "with the metronome"), which is not graded. Then it") + " begins at \(settings.push.firstTempo) beats a minute"
            + (tries > 1 ? ". Only when \(tries) tries there have a mistake, it comes slower." : ".") + " The gear on this page changes that."
    }

    /// What the exercise at hand asks for beyond its item.
    struct Facts: Equatable {
        /// The piece whose left hand goes on under these chords.
        var under: String?
        var shown = Harmony.Shown.symbols, pattern = Harmony.Pattern.held
        /// The music waits for each note. It gets faster after each perfect time. A piece that was opened to be played.
        var waits = false, pushes = false, isPiece = false
        /// It is only read, and not graded.
        var isPractice = false
        /// It is asked in a check-up, or the answer stands there: then its name and what is said of it give nothing away.
        var isCheckUp = false, isOpen = false, asked: MusicKey?
        /// Of a rhythm: its keys count, too. The loudness that is asked for. Another key than the written one.
        var hasKeys = false, loudness: String?, key: String?
        /// The page asks for swing.
        var isSwung = false
    }

    /// `item`: as the course names it. In a check-up it says what to do and what counts, and nothing that would answer the question.
    @MainActor static func of(_ subject: Subject, _ item: String, _ settings: Settings, _ facts: Facts = Facts()) -> Guide? {
        guard var own = whole(subject, item, settings, facts) else { return nil }
        if facts.isPractice {
            if facts.waits, !own.task.hasPrefix("No beat") { own.task += " No beat: the music waits for each note." }
            if !facts.waits, [.technique, .passages].contains(subject) { own.task = "Read it with the metronome." }
            own.rows.removeAll { ["What counts", "How it goes on"].contains($0.head) }
            own.rows.insert(Row(head: "Practice round", text: "This exercise is new: the first time it is only read. Nothing of it is graded or counted. The same comes next, graded."), at: 0)
        }
        guard facts.isCheckUp else { return own }
        own.isCheckUp = true
        let kept: Set = ["Practice round", "On the page", "What to play", "What the app plays", "What counts", "1. Listen", "2. Copy", "3. Your own", "Trading fours"]
        own.rows = own.rows.filter { kept.contains($0.head) || subject == .notes && Quiz.kind(item) == nil && $0.head == "What to do" }
        if subject == .chords { own.rows.append(Row(head: "What counts", text: "All notes of the chord, in one hand or in both, in any position.")) }
        own.rows.append(Row(head: "In a check-up", text: "No sign or word is explained yet: what is not known is explained when it is worked on."))
        return own
    }

    @MainActor private static func whole(_ subject: Subject, _ item: String, _ settings: Settings, _ facts: Facts) -> Guide? {
        let parts = item.split(separator: ":").map(String.init), pattern = facts.under.map { "left hand as in \($0), on the notes of each chord." }
        let later = settings.scoresBars ? " What belonged in a bar is shown when the next one begins." : " Each note is shown when its time is over.", loudness = facts.loudness.map { ", " + $0 } ?? ""
        func octave(_ isExact: Bool) -> String { facts.shown == .notes ? ", in the octave that is written" : isExact ? ", in the right octave" : ", in any octave" }
        switch subject {
        case .harmony:
            guard let (progression, voicing) = Harmony.split(item) else { return nil }
            let plays = settings.harmony.bass && voicing.needsBass && !facts.waits, way = switch facts.pattern {
            case .held: ""
            case .quarters: " On every beat."
            case .charleston: " Each twice: on the first beat, and half a beat before the third."
            case .broken: " Its notes one after the other."
            }
            // Where the bass moves by itself, the left hand has another note than the root.
            let own = progression.chords.allSatisfy { $0.bass == nil } ? voicing.task : voicing == .root ? "Left hand: only the lowest note, B for G/B." : "Left hand the lowest note, B for G/B, right hand the whole chord, near to the one before."
            let task = (pattern.map { "Right hand the chord, \($0)" } ?? own) + way
            let page = facts.shown == .notes ? "The notes, with the chord symbols over them." : (facts.shown == .symbols ? "Chord symbols" : "The places of the chords in the key, as numerals,") + " over empty bars. \(voicing == .root ? "The first note is" : "Of the chords only the first one is") written out, for the place to begin." + later
            return Guide("Progressions", task + (plays ? " The app plays the root." : ""), [
                "On the page": page,
                "What to play": "One chord for each symbol" + (facts.pattern == .held && facts.under == nil ? ", on the beat, held until the next one. " : ". ") + task,
                "What the app plays": plays ? "The root of each chord, low and at the beginning of the bar, because this chord leaves it out or may have another note at the bottom. Nobody has to play it." : facts.waits ? nil : "Only the metronome.",
                "Chord symbols": symbols,
                "\(progression.title)": (facts.shown == .numerals ? "The numerals are" : "The small signs under the symbols are") + " the places of the chords in the key: \(progression.isMinor ? "i is the chord on the first note of the key, V the one on the fifth" : "I is the chord on the first note of the key, V the one on the fifth"). Small letters are minor chords, with ° or ø diminished ones.\(progression.chords.contains { $0.bass != nil } ? " /3, /5 and /7 say which note of the chord is the lowest: V/3 is the V chord over its third." : "") The same progression comes in every key.",
                "What counts": "The right keys\(octave(settings.harmony.exact)), on the beat, and held as long as they are meant. " + colours,
                "From easy to hard": "One chord, two chords, then the progressions of songs, of the blues and of jazz. First only the root, then the chord from its root up, the chord nearest to the one before, chords without their root, and at last a triad of another root over third and seventh."])
        case .leads:
            guard let way = LeadWay(rawValue: parts[0]) else { return nil }
            let voicing = way.voicing, task = pattern.map { "Right hand the tune, \($0)" } ?? way.task
            return Guide("Lead sheets", task, [
                "What a lead sheet is": "A tune with chord symbols over it, and no more. In sight reading every note is written; here the player makes the chords from the symbols.",
                "On the page": (way.group == .accompany ? "The chord symbols\(facts.shown == .notes ? " and the notes" : " over empty bars"): the app plays the tune." : "The tune, with the chord symbols over it.") + (facts.shown == .notes ? " The chords are written out." : " Of the chords only the first one is written out, for the place to begin." + later) + (way == .walking ? " The bass line is written." : way == .fills ? " What fills the gaps is written." : ""),
                "What to play": task,
                "What the app plays": way.group == .accompany ? "The tune" + (settings.leads.bass && voicing?.needsBass == true && way != .left ? ", and the bass note of each chord." : ".") : settings.leads.bass && voicing?.needsBass == true && way != .left ? "The bass note of each chord." : "Only the metronome.",
                "Chord symbols": symbols + further + ([.position, .left, .shell].contains(way) ? " Here that bass note is left out: a bass player would have it." : ""),
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "What counts": "The right keys, those of the chords\(octave(settings.leads.exact).dropFirst()), on the beat, and held until the next chord. " + colours,
                "From easy to hard": "Bass notes under a tune that the app plays; whole chords under it; the tune with bass notes, with chords, with shells; more notes under the tune; chords without their root; at last bass and chord in turns, a walking bass, and notes that fill the gaps of the tune. The tunes get harder, too."])
        case .rhythm:
            guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
            let keys = facts.hasKeys ? "with the written notes." : "on any key.", split = "\(keyNames[settings.rhythm.split % 12])\(settings.rhythm.split / 12 - 1)"
            let isReal = way == Rhythm.piece
            let task = isReal ? "\(ratio.map { "\($0.right) notes in the right hand against \($0.left) in the left" } ?? skill!.name) in a real piece: play what is written, in time." : ratio.map { "Both hands at once: \($0.right) even notes in the right hand against \($0.left) in the left\(facts.hasKeys ? ", with the written notes" : "")." }
                ?? (!settings.autoRhythm && settings.rhythm.kind == .echo ? "Listen, then play the same rhythm, " : way == 1 ? "Play the written rhythm with one hand, " : way == 2 ? "One hand plays the rhythm, the other one the beat, " : "Each hand plays its own rhythm, ") + keys
            return Guide("Rhythm: \(skill?.name ?? ratio?.name ?? "")", task, [
                "On the page": "The upper staff is for the right hand, the lower one for the left. " + (isReal ? "Bars from a real piece that have this rhythm, each time others. They get harder, with more beside the rhythm, as they go well." : facts.hasKeys ? "The keys count, too." : "Which key is played does not matter: keys from \(split) up are the right hand's."),
                "The tempo": skill?.group != .tempo ? nil : "It changes evenly from the word above the staves on. rit., ritardando: slower and slower. accel., accelerando: faster and faster. The number is the tempo that it leads to; a tempo: at once as fast as in the beginning. "
                    + (skill!.id == "alone" ? "While it changes, the metronome gives only the first beat of each bar: the others are yours." : "The metronome goes along."),
                "The metronome": settings.divides && !facts.waits ? "Below \(settings.divideBelow) beats a minute it also ticks between the beats, with a smaller and higher sound, in the parts that the rhythm has." : nil,
                "What counts": "When each key goes down, against the beat, and how long it is held. " + (settings.rhythm.judgesEvenness ? "Each stroke is compared with those around it, too. " : "") + colours,
                "How it goes on": facts.pushes ? climb : steady,
                "In which order": "What music has most often comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then in real pieces, easy ones first; 3 against 2 on broken chords in between."])
        case .technique:
            guard let drill = Drill.split(item).flatMap({ Drill($0.group) }) else { return nil }
            let page: String? = settings.autoTechnique || settings.technique.page == .notes ? nil
                : "The exercise that the line above the staves names. Its notes are hidden and are shown bar by bar, once they were played" + (settings.technique.page == .nothing ? "; the next key comes by itself, in the chosen order." : ".")
            return Guide("\(Subject.technique.title): \(drill.family.rawValue)", facts.waits ? "No beat: the music waits until each note is right\(loudness)." : "Play it perfectly: every note right, even, on the beat\(loudness).", [
                "What to play": page ?? (drill.form == .reach ? drill.leap.kind.isFind ? "Each note or chord that is written, with the hands off the keys before it." : "The written notes. They are others each time." : drill.form.hasFingers ? "The written notes, with the fingers that stand at them." : "The written notes."),
                "Where to look": drill.form == .reach ? "At the notes, not at the hands. The groups of two and three black keys tell the fingers where they are; the corner of the eye sees the rest. Go to the next place at once and be there before the beat." : nil,
                "How loud": facts.loudness == nil ? nil : "As the signs between the staves say: pp very soft, p soft, mp and mf in between, f loud, ff very loud. crescendo: louder and louder. diminuendo: softer and softer.",
                "\(drill.form.rawValue)": drill.help,
                "What counts": facts.waits ? "Right notes. " + colours : "Right notes, and even ones: each is compared with its neighbours, in time and in loudness, as an ear hears it. " + (drill.form == .reach ? "How long a note is held does not count: the hand needs the time. " : "") + colours,
                "How it goes on": facts.waits ? nil : facts.pushes ? climb + " When some keys fail, only they come until they are past that tempo." : steady,
                "How fast": "The aim is even sixteenth notes, four to a beat, at \(settings.technique.most / 4) beats a minute; less for chords, octaves and leaps. Beyond that it goes only when you set the tempo yourself."])
        case .passages:
            if facts.isPiece {
                return Guide(Subject.passages.title, facts.waits ? "No beat: the music waits until each note is right." : "Play the bars perfectly: every note right, even, on the beat.", [
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "What counts": facts.waits ? "Right notes. A bar is named again when one of its notes was wrong, or when the music stood still in it." : "Right notes, on the beat and even. " + colours,
                    "How it goes on": facts.waits ? nil : facts.pushes ? climb : steady])
            }
            return Guide(Subject.passages.title, facts.waits ? "No beat: the music waits until each note is right." : item.hasSuffix(":heart") ? "Play it by heart: the notes disappear, more of them each time." : item.hasSuffix(":in") ? "Play the passage with the bars around it." : "Play the passage perfectly.", [
                "What it is": "Bars from a piece that went wrong, or that were chosen: from Sight reading, from the scores, from a photo.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "How it goes on": climb + " First each hand by itself, then both, then through all keys, at last by heart."])
        case .keys:
            let own = settings.options
            return Guide("Sight reading", facts.waits ? "No beat: the music waits until each note is right. Look ahead." : (facts.key.map { "Play it in \($0), not as it is written, in time." } ?? "Play what is written, in time.") + " Keep going if you make mistakes.", [
                "On the page": facts.waits ? "Music that is harder than in time. It waits at each note. Bars that went wrong come once more." : "Music that was not seen before, about as hard as what comes out 80 to 90% right. The easiest pieces are for one hand that stays in its place: a finger for each of five notes. The upright bar shows where the music is.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "In another key": facts.key.map { "All notes move by the same distance, so that the piece sounds higher or lower but the same. Think of \($0) and of the steps between the notes." },
                "What the app plays": facts.waits ? nil : own.sings ? "In songs, the singer's part." : own.accompanied ? "The other hand." : "Only the metronome.",
                "What counts": facts.waits ? "The right keys. " + colours : "The right keys, on the beat, held as long as they are written. " + colours,
                "What helps": "Look at signature, metre and the hardest bar while it counts. Keep the eyes ahead of the hands."])
        case .notes where Quiz.kind(item) == nil:
            return Guide(Subject.notes.title, "Notes sound: play the same ones.", [
                "What to do": "Listen, find the note on the piano, and play it, in the same octave. The first answer to a question counts, in the number at the top and for how soon the note comes again. The button with the loudspeaker plays the question again.",
                "What helps": "Sing the note before you play it. New notes come one by one among those that are known already.",
                "From easy to hard": "One note after the other, more octaves, then two and more notes in a row."])
        case .chords:
            return Guide("Chord notation", "Play the chord that the symbol names, in any octave.", [
                "What to do": "All notes of the chord, in one hand or in both, in any position. Only a letter behind a stroke, as in C/E, asks for that bass note.",
                "Chord symbols": symbols + further,
                "From easy to hard": "Major and minor chords first, then sevenths, then all others, by how often they stand in music."])
        case .notes, .byEar, .shift, .theory:
            guard let kind = Quiz.kind(item) else { return nil }
            var own = Guide(kind.title, kind.task, [
                "What to do": kind.help,
                "What counts": kind == .side ? "Only the side: any key that is higher or lower than the first note, or the same key." : kind.isWhole || kind.base == .hands ? Self.recalled(kind) : "The right notes" + ([.staff, .far, .clef].contains(kind) ? ", in the octave in which they are written." : (subject == .theory ? settings.theory : subject == .notes ? settings.heard : subject == .shift ? settings.shifted : settings.byEar).exact ? ", in the right octave." : ", in any octave.") + (subject == .byEar ? " The first try counts. The button with the loudspeaker plays the question again." : subject == .shift ? " The first try counts." : ""),
                "How often it sounds": kind.isShift && !kind.isWhole ? "Twice until it was right once, then once. An answer need not wait for the second time." : nil,
                "After a mistake": kind.isShift && !kind.isWhole && kind.base != .hands ? "Play it where it was heard, then in the new key. That is help and does not count." : nil])
            // What the very item means, unless that would be the answer.
            if facts.isOpen || !Quiz.isAnswer(item), let text = Quiz.explained(item, besides: facts.isOpen ? nil : facts.asked) { own.rows.insert(Row(head: Quiz.name(item) ?? kind.title, text: text), at: 0) }
            return own
        case .solo:
            guard let (_, way) = Solo.split(item) else { return nil }
            let own = settings.solo, fours = way == .fours
            return Guide("Improvisation: \(way.name.lowercased())", way.task, [
                "What it is": "Making up a line while chords go by. It is learned as a language is: first copy, then speak.",
                "1. Listen": fours || !own.listens ? nil : "The app plays a short line over the chords, once round. The next bar is counted down.",
                "2. Copy": fours || own.matches == 0 ? nil : "Play the same line" + (own.along ? " together with the app" : "") + ". It stands on the staff, and its keys light up on the keyboard as they sound. Any octave will do.",
                "3. Your own": fours || own.frees == 0 ? nil : "The chords go on, and the line is yours. Keep going: a simple line without a gap is better than a clever one with holes. Repeat a bit of the line you copied, change its rhythm, turn it round.",
                "Trading fours": fours ? "The app plays four bars, then you play four, as an answer to what was heard, and so on." : nil,
                "Chord symbols": symbols + further,
                "Which notes": way.details.prefix(1).uppercased() + way.details.dropFirst() + "." + (facts.shown == .notes ? " They are marked in blue on the keyboard on the page; the dark ones belong to the chord that sounds." : "") + " Orange is what the app plays, green a key of yours that fits, red one that does not.",
                "What counts": fours ? "How many notes fit." : "How much of the line was right; whether your own went on without a gap; and how many of its notes fit. There are no marks for taste.",
                "From easy to hard": "One chord, two chords, whole progressions; first two notes and a rhythm, then the notes of the chord, its scale, thirds and sevenths that lead from chord to chord, trading fours, a motif, altered scales."])
        }
    }
}

extension Guide {
    /// The words of music, each with what the texts call it and what it means, for someone who never learned them.
    private static let glossary: [(word: String, found: [String], meaning: String)] = [
        ("Beat", ["beat"], "the even pulse of the music, what a foot taps to."),
        ("Bar", ["bar", "bars"], "the stretch between two upright lines on the page, mostly four beats long."),
        ("Metre", ["metre", "metres"], "how many beats a bar has: the two numbers at the beginning, as 3 over 4."),
        ("Quarter, eighth, sixteenth", ["quarter", "quarters", "eighth", "eighths", "sixteenth", "sixteenths", "halves"], "how long a note is. In most music a quarter lasts one beat, an eighth half of it, a sixteenth a quarter of it, a half note two beats."),
        ("Dotted note", ["dotted"], "a note with a dot behind it lasts half as long again."),
        ("Half step", ["half step", "half steps", "whole step"], "from one piano key to the very next, black or white. A whole step is two of them."),
        ("Sharp ♯ and flat ♭", ["sharp", "sharps", "flat", "flats", "♭", "signs", "sign"], "♯ makes a note a half step higher, ♭ a half step lower."),
        ("Octave", ["octave", "octaves"], "from a note to the next one with the same name, 12 half steps away."),
        ("Scale", ["scale"], "seven notes in a row by which a piece is made, from its first note up to the octave. C major: C D E F G A B C."),
        ("Key, as in C major", ["of the key", "in the key", "every key", "all keys", "the key", "major key", "relative key"], "the scale that a piece uses, named after its first note, on which it comes to rest."),
        ("Tonic", ["tonic"], "the first note of the key, its home: C in C major."),
        ("Signature", ["signature"], "the sharps or flats at the beginning of each line. They hold for the whole line and tell the key."),
        ("Chord", ["chord", "chords"], "three or more notes that belong together. A major chord has 4 half steps, then 3: C E G. A minor chord has 3, then 4: C E♭ G."),
        ("Root", ["root"], "the note on which a chord is built and after which it is named: C in C, Cm and C7."),
        ("Third, fifth, seventh, ninth", ["third", "thirds", "fifth", "seventh", "sevenths", "ninth", "thirteenth", "sixth", "fourth"], "notes counted along the scale, the first one included. From C: E is the third, G the fifth, B or B♭ the seventh, D above the octave the ninth."),
        ("Bass note", ["bass note", "bass notes", "lowest note", "lowest notes"], "the lowest note that sounds. It need not be the root."),
        ("Position, inversion", ["position", "inversion"], "which note of the chord lies lowest. C E G stands on its root; E G C is the first inversion, G C E the second."),
        ("Progression", ["progression", "progressions"], "chords that follow each other, as in the verse of a song."),
        ("Shell", ["shell", "shells"], "the smallest form of a chord: its root with its third or its seventh."),
        ("Guide tones", ["guide tones"], "third and seventh of a chord. They tell what kind it is, and move least from chord to chord."),
        ("Triad", ["triad", "triads"], "a chord of three notes: root, third and fifth."),
        ("Walking bass", ["walking bass", "bass line"], "a line of even notes, one on each beat, that walks from the root of one chord to the root of the next."),
        ("Altered scale", ["altered scale", "altered scales"], "a scale for a chord that leads home, as G7 before C: root, third and seventh of the chord, and between them all that rubs, ♭9, ♯9, ♯11 and ♭13. On G: G A♭ B♭ B C♯ E♭ F."),
        ("Motif", ["motif"], "a few notes with a rhythm that is easy to remember, and comes again in other places."),
        ("Trading fours", ["trading fours"], "taking turns, four bars each."),
        ("Mode", ["mode", "dorian", "mixolydian", "lydian", "phrygian", "locrian"], "the same seven notes as a major scale, begun from another of them. Dorian: D E F G A B C D."),
        ("Pentatonic and blues scale", ["pentatonic", "blues scale"], "five notes that fit almost everywhere, C D E G A; and the scale of the blues, C E♭ F G♭ G B♭."),
        ("Tritone", ["tritone"], "six half steps, half an octave."),
        ("Ledger line", ["ledger line"], "a short line for a note above or below the staff."),
        ("Clef", ["clef", "clefs"], "the sign at the beginning of a line. It says which note stands where."),
        ("Legato, staccato", ["legato", "staccato"], "legato: each note is held until the next one sounds. Staccato: short, with a gap after it."),
    ]

    /// The words among them that stand in this text.
    var words: [Row] {
        if isCheckUp { return [] }
        let text = " " + ([task] + rows.flatMap { [$0.head, $0.text] }).joined(separator: " ").lowercased().map { $0.isLetter || $0.isNumber || $0 == "♭" ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ") + " "
        return Self.glossary.filter { entry in entry.found.contains { text.contains(" \($0) ") } }.map { Row(head: $0.word, text: $0.meaning) }
    }
}

extension Voicing {
    /// What the hands do.
    var task: String {
        switch self {
        case .root: "Left hand: only the note that the symbol names, D for Dm7."
        case .position: "Left hand: the whole chord from its root up, D F A C for Dm7."
        case .close: "Left hand the root, right hand the whole chord, near to the one before. A 9, 11 or 13 that the symbol names is in it."
        case .left: "Left hand: the whole chord, near to the one before."
        case .open: "Left hand root and fifth, right hand third and root."
        case .shell: "Left hand: root and seventh, or root and third. The small line under the symbol says which."
        case .guide: "Left hand the root, right hand third and seventh."
        case .rootless: "Left hand: third, fifth, seventh and ninth, F A C E for Dm7."
        case .fourths: "Left hand: three notes about a fourth apart. The small line under the symbol says which."
        case .spread: "Left hand third and seventh, right hand ninth and fifth or thirteenth."
        case .upper: "Left hand third and seventh, right hand a triad of another root, as D over C7. The small line under the symbol names it."
        case .drop2: "The chord in both hands, its second note from the top an octave lower."
        }
    }
}

extension LeadWay {
    var task: String {
        switch self {
        case .bass: "Left hand: only the note that each symbol names. The app plays the tune."
        case .position: "Left hand: each chord from its root up. The app plays the tune."
        case .roots: "Right hand the tune, left hand only the note that each symbol names."
        case .left: "Right hand the tune, left hand each chord, near to the one before."
        case .shell: "Right hand the tune, left hand root and seventh, or root and third, as the small line under the symbol says."
        case .rootless: "Right hand the tune, left hand each chord without its root. The app plays the bass."
        case .under: "Right hand the tune with two notes of the chord under it, left hand the bass note."
        case .block: "Left hand the root, right hand the chord. The app plays the tune."
        case .guide: "Left hand the root, right hand third and seventh. The app plays the tune."
        case .spread: "Left hand third and seventh, right hand ninth and fifth. The app plays tune and bass."
        case .stride: "Right hand the tune, left hand the bass note on the strong beats and the chord on the others."
        case .walking: "Right hand the tune, left hand a bass line in even steps, as it is written."
        case .fills: "Where the tune stands still, the right hand goes on with notes of the chord, as they are written. Left hand each chord."
        }
    }
}

extension SoloWay {
    var task: String {
        switch self {
        case .tones: "Play a line of the notes of the chord that sounds."
        case .scale: "Play a line of the notes of the scale that goes with each chord."
        case .guide: "Begin each new chord with its third or seventh."
        case .fours: "The app plays four bars; answer with four of your own."
        case .motif: "Take a short motif through the chords."
        case .few: "Only two notes: make the line interesting by its rhythm."
        case .altered: "Over each chord that leads home, play the altered scale: ♭9, ♯9, ♯11 and ♭13."
        }
    }
}

extension Guide {
    /// What is played in one's own way.
    fileprivate static func recalled(_ kind: Quiz.Kind) -> String {
        "One phrase by itself: the right notes, in any octave. More than that: the tune can be recognised and no part of it is missing. " + (kind.base == .hands ? "The bass, too. " : kind.base == .whole ? "" : "Three of four chords have what is asked for. ")
            + "A changed note, another rhythm, another tempo are no mistakes. It counts when the hands rest."
    }
}

extension Quiz.Kind {
    var task: String {
        switch self {
        case .side: "Two notes sound. Is the second one higher, lower or the same?"
        case .voices: "Two lines sound together: play both, moment by moment."
        case .name: "Play the key with this name, in any octave."
        case .staff: "Play the written note, in its octave."
        case .interval: "Two notes sound: play them."
        case .degree: "Chords give the key, then one note sounds: play it."
        case .mode: "A scale sounds from its lowest note up to the octave: play it."
        case .chord: "A chord sounds: play it, with the same note at the bottom."
        case .melody: "A phrase sounds: play it."
        case .whole: "Learn a whole tune by ear: a phrase sounds, play it; then more and more of them in a row."
        case .roots: "Put its bass under a tune that you play by ear already."
        case .backed: "Put chords under a tune that you play by ear already."
        case .hands: "Some bars of a real piece sound: play them back with both hands, in your own way."
        case .familiar: "The beginning of a tune sounds in one key: play it in the other one, with the same five fingers."
        case .phrase: "A phrase sounds in one key: play it in the other one."
        case .memory: "A whole tune in another key than the one in which it is heard, phrase by phrase, then from memory."
        case .bassed: "Eight bars sound in one key: play the tune in the other one, with its bass."
        case .chorded: "Eight bars sound in one key: play the tune in the other one, with chords under it."
        case .row: "Chords sound in one key: play them in the other one, in any position."
        case .both: "Some bars of a real piece sound in one key: play them in the other one with both hands, in your own way."
        case .song: "A song sounds: play it with its chords as much higher or lower as the page says."
        case .bass: "A progression sounds: play its lowest notes, one after the other."
        case .progression: "A progression sounds: play its chords, in any position."
        case .signature: "Play the tonic of the signature, or the sharps or flats of a key in their order, then its tonic."
        case .above: "Play the note that lies so far above or below the written one."
        case .place: "Play the note at this place of the key."
        case .numeral: "Play the chord at this place of the key, in any position."
        case .scale: "Play the scale from its tonic up to the octave."
        case .cadence: "Play the chords one after the other, in any position."
        case .tones: "Play what is asked of the chord or the key."
        case .figures: "Play the chord that the figures ask for over the bass note."
        case .tune: "Play a chord that fits the notes of the tune, bar by bar."
        case .far: "Play the written note, in its octave."
        case .clef: "Play the written note; the clef is not treble or bass."
        case .made: "A chord that is new: play its coloured notes together, with the same note at the bottom. Then say which chord it is, and later find it where nothing is coloured. Tap the answer, or play its key."
        case .leads: "The music stops after the coloured notes. Play the chord that comes next, in any position."
        case .home: "Play the tonic of the key that the passage is in."
        case .ending: "How does the phrase come to rest? Tap the answer, or play its key."
        case .foreign: "What does the coloured note do? Tap the answer, or play its key."
        case .moved: "Play the tonic of the key in which the passage ends."
        }
    }

    var help: String {
        switch self {
        case .side: "The first note stands on the staff. Higher notes lie to the right on the piano, lower ones to the left. Hum both notes: does the voice go up or down?"
        case .voices: "The first two notes stand on the staff. Follow the lower line first, then the upper one. Some notes stay while the other line goes on: they need not be struck again."
        case .name: "The white keys are C D E F G A B, again and again. C lies just left of each group of two black keys, F just left of each group of three. A sharp ♯ is the next key to the right, a flat ♭ the next one to the left."
        case .staff: "The treble clef curls round the line of G4, the G above middle C. The two dots of the bass clef stand around the line of F3, the F below it. From there each line and each space is one white key further."
        case .interval: "The first note stands on the staff. Listen how far the second one is from it, sing it, and play both."
        case .mode: "The first note is given. Listen where the half steps lie: in a major scale between 3 and 4 and between 7 and 8. A low third makes it minor, a high fourth or a low second gives a mode its colour."
        case .degree: "The chords say which note is home. Listen where the last note lies against it: 1 is home, 5 the fifth note of the scale."
        case .chord: "The lowest note stands on the staff. Find the chord over it: is it major, minor, or with a seventh?"
        case .melody: "The first note stands on the staff. Keep the phrase in the ear as a whole, then play it; the rhythm does not count."
        case .whole: "The whole tune sounds first; play a key when that is enough. Then it comes phrase by phrase, two in a row, four, and at the end all of it. Another day it is asked by its name alone, in the same key: play it before you hear it. The loudspeaker plays it, but then it does not count as known by heart."
        case .roots: "The bass notes of a phrase come by themselves, one after the other. Then play both hands: the tune as you know it, and under each new chord its bass note. When you strike it, and how often, is up to you."
        case .backed: "The chords of a phrase come by themselves, in any position. Then play both hands: under each new chord its bass note, and its third or its seventh in either hand. Broken, struck, in a style: the left hand is your own."
        case .hands: "The first notes stand on the staff. Follow the upper line, then the bass; what lies between them does not count."
        case .familiar: "The first note in the new key stands on the staff. Put the hand there as it lay before: each finger does the same again. Only the black keys change."
        case .phrase: "The first note in the new key stands on the staff. Think of the notes as numbers of the scale: 1 is home in both keys, and 5 leads to it in both."
        case .memory: "The whole tune sounds first; play a key when that is enough. Then it comes phrase by phrase, two in a row, four, and at the end all of it. Another day it is asked by its name alone, in another key each time: play it before you hear it. The loudspeaker plays it, but then it does not count as known by heart."
        case .bassed: "The eight bars sound first; play a key when that is enough. Of each half come the tune, its bass notes, then both together. The numbers name the chords by their place in the key: under I lies 1, under V lies 5, under IV lies 4, in every key."
        case .chorded: "The chords of a half come by themselves, in any position. Then play both hands: the tune, and under each new chord its bass note and its third or its seventh. The numbers are the same in every key; find I, V and IV in the new one before you begin."
        case .row: "The first chord in the new key stands on the staff. Name the chords by their numbers as they sound, such as I V I, then play these numbers in the new key."
        case .both: "The first notes in the new key stand on the staff. Follow the upper line, then the bass; what lies between them does not count."
        case .song: "It is asked as a singer asks for it: a whole step lower. Find the new tonic first; no note is given. The song comes phrase by phrase, the tune, its chords, then both hands. Once it is known, the key goes up in the middle of it, too."
        case .bass, .progression: "The first chord stands on the staff. Listen to the lowest notes first: they carry the progression."
        case .signature: "The last sharp is the note below the tonic of a major key; the last flat but one is the tonic itself, and one flat alone is F major. No sign at all: C major. The minor key with the same signs lies three half steps lower: A minor for C major. Sharps come as F C G D A E B, flats the other way round."
        case .above: "Count the letters first, the written one included: from D a sixth is B. Then set the sign so that the number of half steps is right."
        case .place: "Count from the tonic in the major scale; ♭ and ♯ move the note by a half step. In minor the third, sixth and seventh notes are ♭3, ♭6 and ♭7; ♮ is the one of the major scale."
        case .numeral: "The numeral says on which note of the key the chord stands; small letters are minor chords, with ° or ø diminished ones. V7/ii is the V7 of the key of ii."
        case .scale: "A mode is known by its place in the major scale: Dorian from the second note, Mixolydian from the fifth, and so on."
        case .cadence: "Perfect: V–I. Plagal: IV–I. Half: it stops on V. Deceptive: V goes to vi instead of I. Neapolitan: ♭II before V. Where numerals stand, they say which chords. Any octave and any position will do."
        case .tones: "Guide tones are the third and the seventh. The relative key has the same signature. The substitute of V7 stands a tritone away."
        case .figures: "The figures count from the bass note up: 6 is a chord in first inversion, 6 4 one in second, 7 one with a seventh. A sign without a number belongs to the third over the bass: in minor it makes the leading note."
        case .tune: "Look for a chord that has the long notes and those on the beat. I, IV and V go with most tunes."
        case .far: "Count from the nearest octave that is known: each ledger line is a third."
        case .clef: "The alto and tenor clefs point at middle C, on the third and the fourth line; the soprano clef on the first."
        case .made: "Find the lowest note first, then the others, each once. What does not fit into thirds over one root passes by and is left out."
        case .leads: "Look for the leading note, a half step under its goal: it goes up, and the seventh of the chord goes down. What they reach belongs to the next chord."
        case .home: "Look at the signature, at the signs in the bars, and at the last chord. A major key and a minor one share each signature."
        case .ending: "Look at the last two chords and at the lowest notes: V to I closes, V alone leaves it open."
        case .foreign: "Look at the note before and the note after: steps or a leap, the same direction or back?"
        case .moved: "The passage begins in the key that is named. Look for signs that are new, and for the last V that goes to its I."
        }
    }
}

extension Guide {
    /// What a training is for and how it goes on, for the page on which it is set up; of none, the automatic practice.
    static func about(_ subject: Subject?, _ settings: Settings) -> Guide {
        func share(_ target: Int) -> String { "As hard as what comes out about \(target)% right: easier after mistakes, harder when it goes well." }
        let own = "Switch “Automatic” off to choose everything on this page."
        switch subject {
        case nil:
            return Guide("Automatic practice", "It finds the weakest areas and works on each of them for a while every day.", [
                "The first days": "Each training begins with a short check-up, from the easiest things up, until the first mistakes show where to begin. What is known already is left out.",
                "Every day": "The weakest area comes first, for a short block, then the next one. When all of them had their turn, the areas follow that are not weak. After that comes what can be practised without end: sight reading, lead sheets, melodies by ear, improvisation.",
                "How long": "As long as you like. End at any time: tomorrow it goes on where it matters most.",
                "What is off": "The gear on this page switches trainings off, so that they do not come."])
        case .keys:
            return Guide("Sight reading", "Music that was not seen before, played at once and in time.", [
                "What it is good for": "Reading a page as it is played: seeing groups of notes, looking ahead, and going on after a mistake.",
                "How hard": share(settings.target),
                "What comes": "Short extracts from real pieces of many styles, in every key, and exercises with Bach’s harmony. “What to read” chooses styles, composers and what has to be in them.",
                "Free tempo": "The music waits for each note. It is for music that is harder than what goes in time.",
                "By hand": own])
        case .rhythm:
            return Guide("Rhythm", "Written rhythms, first for one hand, then for both.", [
                "What it is good for": "Keeping the beat, dividing it evenly, and playing two rhythms at once.",
                "How hard": share(settings.rhythmTarget) + " A rhythm that is weak is worked on until it comes perfect.",
                "In which order": "What music has most often comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then in real pieces, easy ones first; 3 against 2 on broken chords in between.",
                "The first time": new(.rhythm, settings),
                "By hand": own])
        case .technique:
            return Guide(Subject.technique.title, "Exercises for the hands, through all keys, perfect before they get faster.", [
                "What it is good for": "Even and controlled playing: scales, arpeggios, chords, octaves, leaps without looking, trills, loudness, voices and pedal.",
                "How it goes": climb + " When some keys fail, only they come on the next days, until they are past that tempo.",
                "How fast": "The aim is even sixteenth notes at \(settings.technique.most / 4) beats a minute; less for chords, octaves and leaps.",
                "The first time": new(.technique, settings),
                "By hand": own])
        case .harmony:
            return Guide("Progressions", "Chords one after the other, from symbols, in every key.", [
                "What it is good for": "Knowing the chords that follow each other in songs, in the blues and in jazz, and finding the nearest way from one to the next.",
                "How hard": share(settings.harmonyTarget),
                "From easy to hard": "One chord, two chords, then whole progressions. First only the root, then the chord from its root up, then chords near each other, and chords without their root.",
                "The first time": new(.harmony, settings),
                "By hand": own])
        case .leads:
            return Guide("Lead sheets", "A tune with chord symbols, and no more: the player makes the rest.", [
                "What it is good for": "Playing songs and jazz standards from a songbook, alone or with a singer.",
                "How hard": share(settings.leadsTarget),
                "From easy to hard": "Bass notes under a tune that the app plays, whole chords under it, then tune and chords together, and at last bass and chord in turns and a walking bass.",
                "By hand": own])
        case .solo:
            return Guide("Improvisation", "Making up a line over chords that go by.", [
                "What it is good for": "Playing without notes. It is learned as a language is: first copy, then speak.",
                "How hard": share(settings.soloTarget),
                "From easy to hard": "Two notes, the notes of each chord, its scale, the notes that lead from chord to chord, four bars in turns, a short idea that is changed, and the scales of the altered chords.",
                "By hand": own])
        case .passages:
            return Guide(Subject.passages.title, "Your own music, and the bars in it that went wrong.", [
                "What it is good for": "Turning a hard place of a piece into an exercise: each hand, both, in every key, by heart.",
                "Where pieces come from": "A photo or a scan of the page, a file, notes that are written or played by hand, chords that are played, and the shelves of the app. Everything can be corrected before it is kept.",
                "How it goes": climb,
                "The first time": new(.passages, settings),
                "From sight reading": "A bar that goes wrong twice in free tempo comes here by itself."])
        case .notes, .chords, .byEar, .shift, .theory:
            return Guide(subject!.title, "", [:])
        }
    }
}

/// The info button of a page on which a training is set up.
struct AboutButton: View {
    let guide: Guide

    init(_ subject: Subject?, _ settings: Settings) { guide = .about(subject, settings) }

    var body: some View { GuideButton(guide: guide, name: "What it is") { _ in } }
}

/// The info button: what is asked for in the exercise at hand. While it is open, the exercise waits.
struct GuideButton: View {
    let guide: Guide?
    var name = "What to do"
    /// Opened, and closed again.
    let opened: (Bool) -> Void
    @State private var shown: Guide?

    var body: some View {
        Button(name, systemImage: "info.circle") {
            shown = guide
            opened(true)
        }
        .disabled(guide == nil)
        .popover(isPresented: Binding { shown != nil } set: {
            guard !$0, shown != nil else { return }
            shown = nil
            opened(false)
        }) {
            if let shown {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(shown.title).font(.title2.bold())
                        Text(shown.task)
                        ForEach(shown.rows, id: \.head) { row in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.head).bold()
                                Text(row.text).foregroundStyle(.reading).fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if !shown.words.isEmpty {
                            Divider()
                            Text("Words").bold()
                            ForEach(shown.words, id: \.head) { row in
                                (Text(row.head).foregroundStyle(.primary).bold() + Text(": " + row.text).foregroundStyle(.reading)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .font(.title3).padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 520, height: 640)
                .background(Color.paper)
                .presentationBackground(Color.paper)
            }
        }
    }
}

/// The line above an exercise.
struct TaskLine: View {
    let guide: Guide?

    var body: some View {
        if let guide {
            ViewThatFits(in: .horizontal) {
                Text(guide.task).font(.title3.weight(.medium)).lineLimit(1)
                Text(guide.task).font(.body.weight(.medium)).lineLimit(1)
                Text(guide.task).font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
