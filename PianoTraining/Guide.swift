import SwiftUI

/// What an exercise asks for: in one line above it, and at more length behind the info button.
struct Guide: Equatable {
    struct Row: Equatable { let head: String, text: String }

    let title: String
    let task: String
    var rows: [Row] = []

    private init(_ title: String, _ task: String, _ rows: KeyValuePairs<String, String?>) {
        (self.title, self.task) = (title, task)
        self.rows = rows.compactMap { head, text in text.map { Row(head: head, text: $0) } }
    }

    private static let symbols = "The letter is the root: Dm7 stands on D. Nothing behind it: a major chord, 1 3 5. m: a minor chord. 7: with the seventh, a whole step below the octave. maj7: with the seventh a half step below the octave. dim, ø and m7♭5: with a low third and a low fifth. A letter behind a stroke, as in C/E, is the bass note."
    private static let colours = "Green is right, yellow a little early, late, short or long, red wrong or missing."
    private static let climb = "It begins slowly. Perfect, and it comes faster, until the first mistake. Then it goes back to just before that tempo, comes perfect once or twice there, and is put away until tomorrow. The tempo grows over the days, not in one."

    /// `item`: as the course names it. `under`: the piece whose left hand goes on under these chords.
    @MainActor static func of(_ subject: Subject, _ item: String, _ settings: Settings, under: String? = nil) -> Guide? {
        let parts = item.split(separator: ":").map(String.init), pattern = under.map { "left hand as in \($0), on the notes of each chord." }
        switch subject {
        case .harmony:
            guard let (progression, voicing) = Harmony.split(item) else { return nil }
            let plays = settings.harmony.bass && voicing.needsBass, task = pattern.map { "Right hand the chord, \($0)" } ?? voicing.task
            return Guide("Progressions", task + (plays ? " The app plays the root." : ""), [
                "On the page": "Chord symbols over empty bars. \(voicing == .root ? "The first note is" : "Of the chords only the first one is") written out, for the place to begin. What belonged in a bar is shown when the next one begins.",
                "What to play": "One chord for each symbol, on the beat, held until the next one. " + task,
                "What the app plays": plays ? "The root of each chord, low and at the beginning of the bar, because this chord leaves it out or may have another note at the bottom. Nobody has to play it." : "Only the metronome.",
                "Chord symbols": symbols,
                "\(progression.title)": "The small signs under the symbols are the places of the chords in the key: \(progression.isMinor ? "i is the chord on the first note of the key, V the one on the fifth" : "I is the chord on the first note of the key, V the one on the fifth"). Small letters are minor chords. The same progression comes in every key.",
                "What counts": "The right keys, in any octave, on the beat, and held. " + colours,
                "From easy to hard": "One chord, two chords, then the progressions of songs, of the blues and of jazz. First only the root, then the chord from its root up, the chord nearest to the one before, chords without their root, and at last a triad of another root over third and seventh."])
        case .leads:
            guard let way = LeadWay(rawValue: parts[0]) else { return nil }
            let voicing = way.voicing, task = pattern.map { "Right hand the tune, \($0)" } ?? way.task
            return Guide("Lead sheets", task, [
                "What a lead sheet is": "A tune with chord symbols over it, and no more. In sight reading every note is written; here the player makes the chords from the symbols.",
                "On the page": (way.group == .accompany ? "The chord symbols over empty bars: the app plays the tune." : "The tune, with the chord symbols over it.") + " Of the chords only the first one is written out, for the place to begin. The others are shown when the next bar begins." + (way == .walking ? " The bass line is written." : way == .fills ? " What fills the gaps is written." : ""),
                "What to play": task,
                "What the app plays": way.group == .accompany ? "The tune" + (settings.leads.bass && voicing?.needsBass == true && way != .left ? ", and the bass note of each chord." : ".") : settings.leads.bass && voicing?.needsBass == true && way != .left ? "The bass note of each chord." : "Only the metronome.",
                "Chord symbols": symbols,
                "What counts": "The right keys, those of the chords in any octave, on the beat, and held until the next chord. " + colours,
                "From easy to hard": "Bass notes under a tune that the app plays; whole chords under it; the tune with bass notes, with chords, with shells; more notes under the tune; chords without their root; at last bass and chord in turns, a walking bass, and notes that fill the gaps of the tune. The tunes get harder, too."])
        case .rhythm:
            guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
            let task = ratio.map { "Both hands at once: \($0.right) even notes in the right hand against \($0.left) in the left." }
                ?? (!settings.autoRhythm && settings.rhythm.kind == .echo ? "Listen, then play the same rhythm, on any key." : way == 1 ? "Play the written rhythm with one hand, on any key." : way == 2 ? "One hand plays the rhythm, the other one the beat, on any key." : "Each hand plays its own rhythm, on any key.")
            return Guide("Rhythm: \(skill?.name ?? ratio?.name ?? "")", task, [
                "On the page": "The upper staff is for the right hand, the lower one for the left. Which key is played does not matter: keys from middle C up are the right hand's.",
                "What counts": "When each key goes down, against the beat, and how long it is held. " + colours,
                "How it goes on": climb,
                "From easy to hard": "Quarters and halves; eighths; dotted notes and notes off the beat; three to a beat; sixteenths; fives and sevens; other metres; two rhythms against each other."])
        case .technique:
            guard let drill = Drill.split(item).flatMap({ Drill($0.group) }) else { return nil }
            let page: String? = settings.autoTechnique || settings.technique.page == .notes ? nil
                : "The exercise that the line above the staves names. Its notes are hidden and are shown bar by bar, once they were played" + (settings.technique.page == .nothing ? "; the next key comes by itself, in the chosen order." : ".")
            return Guide("Technique: \(drill.family.rawValue)", "Play it perfectly: every note right, even, on the beat.", [
                "What to play": page ?? (drill.form == .reach ? drill.leap.kind.isFind ? "Each note or chord that is written, with the hands off the keys before it." : "The written notes. They are others each time." : "The written notes, with the fingers that stand at them."),
                "Where to look": drill.form == .reach ? "At the notes, not at the hands. The groups of two and three black keys tell the fingers where they are; the corner of the eye sees the rest. Go to the next place at once and be there before the beat." : nil,
                "\(drill.form.rawValue)": drill.form.help,
                "What counts": "Right notes, and even ones: each is compared with its neighbours, in time and in loudness, as an ear hears it. " + (drill.form == .reach ? "How long a note is held does not count: the hand needs the time. " : "") + colours,
                "How it goes on": climb + " When some keys fail, only they come until they are past that tempo.",
                "How fast": "The aim is even sixteenth notes, four to a beat, at \(settings.technique.most / 4) beats a minute; less for chords, octaves and leaps. Beyond that it goes only when you set the tempo yourself."])
        case .passages:
            return Guide("Pieces", item.hasSuffix(":heart") ? "Play it by heart: the notes disappear, more of them each time." : item.hasSuffix(":in") ? "Play the passage with the bars around it." : "Play the passage perfectly.", [
                "What it is": "Bars from a piece that went wrong, or that were chosen: from Sight reading, from the scores, from a photo.",
                "How it goes on": climb + " First each hand by itself, then both, then through all keys, at last by heart."])
        case .keys:
            let own = settings.options
            return Guide("Sight reading", settings.readsFree ? "No beat: the music waits until each note is right. Look ahead." : "Play what is written, in time. After a mistake go on; do not go back.", [
                "On the page": settings.readsFree ? "Music that is harder than in time. It waits at each note. Bars that went wrong come once more." : "Music that was not seen before, about as hard as what comes out 80 to 90 % right. The easiest pieces, below level 1, are for one hand that stays in its place: a finger for each of five notes. The bar that moves shows the note that is due.",
                "What the app plays": own.sings ? "In songs, the singer's part." : own.accompanied ? "The other hand." : "Only the metronome.",
                "What counts": "The right keys, on the beat, held as long as they are written. " + colours,
                "What helps": "Look at signature, metre and the hardest bar while it counts. Keep the eyes ahead of the hands."])
        case .notes:
            return Guide("Ear", "Notes sound: play the same ones.", [
                "What to do": "Listen, find the note on the piano, and play it. The first answer counts. The button with the loudspeaker plays the question again.",
                "What helps": "Sing the note before you play it. New notes come one by one among those that are known already.",
                "From easy to hard": "One note after the other, more octaves, then two and more notes in a row."])
        case .chords:
            return Guide("Chord notation", "Play the chord that the symbol names, in any octave.", [
                "What to do": "All notes of the chord, in one hand or in both, in any position. Only a letter behind a stroke, as in C/E, asks for that bass note.",
                "Chord symbols": symbols,
                "From easy to hard": "Major and minor chords first, then sevenths, then all others, by how often they stand in music."])
        case .byEar, .theory:
            guard let kind = Quiz.kind(item) else { return nil }
            return Guide(kind.title, kind.task, [
                "What to do": kind.help,
                "What counts": kind == .side ? "Only the side: any key that is higher or lower than the first note, or the same key." : "The right notes" + ([.staff, .far, .clef].contains(kind) ? ", in the octave in which they are written." : ", in any octave.") + (subject == .byEar ? " The first try counts. The button with the loudspeaker plays the question again." : "")])
        case .solo:
            guard let (_, way) = Solo.split(item) else { return nil }
            let own = settings.solo, fours = way == .fours
            return Guide("Improvisation: \(way.name.lowercased())", way.task, [
                "What it is": "Making up a line while chords go by. It is learned as a language is: first copy, then speak.",
                "1. Listen": fours || !own.listens ? nil : "The app plays a short line over the chords, once round. The next bar is counted down.",
                "2. Copy": fours || own.matches == 0 ? nil : "Play the same line" + (own.along ? " together with the app" : "") + ". It stands on the staff, and its keys light up on the keyboard as they sound. Any octave will do.",
                "3. Your own": fours || own.frees == 0 ? nil : "The chords go on, and the line is yours. Keep going: a simple line without a gap is better than a clever one with holes. Repeat a bit of the line you copied, change its rhythm, turn it round.",
                "Trading fours": fours ? "The app plays four bars, then you play four, as an answer to what was heard, and so on." : nil,
                "Which notes": way.details.prefix(1).uppercased() + way.details.dropFirst() + ". They are marked on the keyboard on the page; the dark ones belong to the chord that sounds.",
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
        case .close: "Left hand the root, right hand the whole chord, near to the one before."
        case .left: "Left hand: the whole chord, near to the one before."
        case .open: "Left hand root and fifth, right hand third and root."
        case .shell: "Left hand: root and seventh, or root and third."
        case .guide: "Left hand the root, right hand third and seventh."
        case .rootless: "Left hand: third, fifth, seventh and ninth, F A C E for Dm7."
        case .fourths: "Left hand: three notes a fourth apart, without the root."
        case .spread: "Left hand third and seventh, right hand ninth and fifth or thirteenth."
        case .upper: "Left hand third and seventh, right hand a triad of another root: over C7 a D major chord, for example."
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
        case .shell: "Right hand the tune, left hand root and seventh, or root and third."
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

extension Quiz.Kind {
    var task: String {
        switch self {
        case .side: "Two notes sound. Is the second one higher, lower or the same?"
        case .voices: "Two lines sound together: play both, moment by moment."
        case .name: "Play the key with this name, in any octave."
        case .staff: "Play the written note, in its octave."
        case .interval: "Two notes sound: play them."
        case .degree: "Chords give the key, then one note sounds: play it."
        case .chord: "A chord sounds: play it, with the same note at the bottom."
        case .melody: "A phrase sounds: play it."
        case .bass: "A progression sounds: play its lowest notes, one after the other."
        case .progression: "A progression sounds: play its chords, in any position."
        case .signature: "Play the tonic of the signature, or the signs of the key in their order."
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
        }
    }

    var help: String {
        switch self {
        case .side: "The first note stands on the staff. Higher notes lie to the right on the piano, lower ones to the left. Hum both notes: does the voice go up or down?"
        case .voices: "The first two notes stand on the staff. Follow the lower line first, then the upper one. Some notes stay while the other line goes on: they need not be struck again."
        case .name: "The white keys are C D E F G A B, again and again. C lies just left of each group of two black keys, F just left of each group of three. A sharp ♯ is the next key to the right, a flat ♭ the next one to the left."
        case .staff: "The treble clef curls round the line of G4, the G above middle C. The two dots of the bass clef stand around the line of F3, the F below it. From there each line and each space is one white key further."
        case .interval: "The first note stands on the staff. Listen how far the second one is from it, sing it, and play both."
        case .degree: "The chords say which note is home. Listen where the last note lies against it: 1 is home, 5 the fifth note of the scale."
        case .chord: "The lowest note stands on the staff. Find the chord over it: is it major, minor, or with a seventh?"
        case .melody: "The first note stands on the staff. Keep the phrase in the ear as a whole, then play it; the rhythm does not count."
        case .bass, .progression: "The first chord stands on the staff. Listen to the lowest notes first: they carry the progression."
        case .signature: "The last sharp is the note below the tonic of a major key; the last flat but one is the tonic itself. Sharps come as F C G D A E B, flats the other way round."
        case .above: "Count the letters first, the written one included: from D a sixth is B. Then set the sign so that the number of half steps is right."
        case .place: "Count from the tonic in the major scale; ♭ and ♯ move the note by a half step."
        case .numeral: "The numeral says on which note of the key the chord stands; small letters are minor chords. V7/ii is the V7 of the key of ii."
        case .scale: "A mode is known by its place in the major scale: Dorian from the second note, Mixolydian from the fifth, and so on."
        case .cadence: "The numerals say which chords. Any octave and any position will do."
        case .tones: "Guide tones are the third and the seventh. The relative key has the same signature. The substitute of V7 stands a tritone away."
        case .figures: "The figures count from the bass note up: 6 is a chord in first inversion, 6 4 one in second, 7 one with a seventh."
        case .tune: "Look for a chord that has the long notes and those on the beat. I, IV and V go with most tunes."
        case .far: "Count from the nearest octave that is known: each ledger line is a third."
        case .clef: "The alto and tenor clefs point at middle C, on the third and the fourth line; the soprano clef on the first."
        }
    }
}

/// The info button: what is asked for in the exercise at hand. While it is open, the exercise waits.
struct GuideButton: View {
    let guide: Guide?
    /// Opened, and closed again.
    let opened: (Bool) -> Void
    @State private var shown: Guide?

    var body: some View {
        Button("What to do", systemImage: "info.circle") {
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
                        Text(shown.task).font(.title3)
                        ForEach(shown.rows, id: \.head) { row in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.head).font(.headline)
                                Text(row.text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if !shown.words.isEmpty {
                            Divider()
                            Text("Words").font(.title3.bold())
                            ForEach(shown.words, id: \.head) { row in
                                (Text(row.head).foregroundStyle(.primary).bold() + Text(": " + row.text).foregroundStyle(.secondary)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(24).frame(maxWidth: .infinity, alignment: .leading)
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
            Text(guide.task).font(.title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(guide.task)
        }
    }
}
