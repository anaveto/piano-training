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

    private static let order = " It names the notes, not their order: examples stand under “In C major”."
    /// Where the first chord stands, and how it is told when it stands otherwise.
    private static func begins(_ hand: String) -> String { " The first chord of an exercise stands on its root, E G B for Em, whatever was played before. Where it is to begin on another of its notes, that stands under its symbol: “\(hand) hand from B up” is B E G." }
    /// The rule of `Positions.right`, in words. `numbers`: as in `inC`.
    static func next(_ voicing: Voicing, numbers: Bool?) -> String {
        let isLeft = voicing == .left, signs = numbers == nil ? "" : numbers! ? ", 5 to 6-," : ", V to vi or ♭VII to i,"
        return "Notes that two chords share stay where they are, the others go to the nearest ones: C E G, then B D G. Where no note is shared, the hand goes against the bass: from F A C\(isLeft ? "" : " over F") to D G B\(isLeft ? "" : " over G"), down while the bass goes up. Up with it, as G B D, the notes would run in octaves and fifths beside it. So it does where two positions are equally near, too; where the bass leaps then, the hand goes down after a seventh, and otherwise both are right.\(isLeft ? " The bass is the lowest note of each symbol, whoever plays it." : "") From G to Am in C major or A minor\(signs) both are right: after B D G both C E A and A C E. The B leads up to C. Between two major chords a half step apart, as E and F, and after a diminished chord a half step below, only the nearest one is right."
    }
    /// The same four chords as in the first progressions, with their notes. `numbers`: how their places in the key are written; nil where the page has none.
    static func inC(_ voicing: Voicing, numbers: Bool?) -> String {
        let isLeft = voicing == .left, sign = { (number: String, numeral: String) in numbers == nil ? "" : numbers! ? number : numeral }
        let chord = numbers == nil ? "C is C E G." : "\(sign("1", "I")) is the chord C: C E G."
        let places = isLeft ? " The hand may have it as C E G, as E G C or as G C E." : " Over the low C of the left hand the right hand may have it as C E G, as E G C or as G C E; it is C each time, and not inverted, because C is the lowest note of all."
        let way = " C G Am F\(numbers == nil ? "" : ", \(sign("1 5 6- 4", "I V vi IV"))"), each in the position nearest to the one before: C E G, B D G, C E A, C F A\(isLeft ? "" : ", over C, G, A and F")."
        let lowest = numbers == nil ? "" : " With E as the lowest note of all it is C/E, in figures I⁶, here \(sign("1/3", "I/3")); with G it is C/G, I⁶₄, here \(sign("1/5", "I/5")).\(isLeft ? " The symbol stays C in the left hand, because the root under it is left to a bass." : "")"
        return chord + places + way + lowest
    }
    private static let symbols = "The letter is the root: Dm7 is built on D. Nothing after it, or M: a major chord, 1 3 5. m: a minor chord. 7: add the seventh, a whole step below the octave. maj7: add the seventh a half step below the octave. dim: a low third and a low fifth. ø or m7♭5: dim with the seventh of 7, C E♭ G♭ B♭. dim7: dim with a seventh yet a half step lower, C E♭ G♭ and the key A. A letter after a slash, as in C/E, is the bass note."
    private static let further = " m is also written −, mi or min, maj7 Δ, M7 or ma7, 7 dom7, dim °, dim7 °7, ø m7♭5. In some jazz books C° and Cdim alone mean Cdim7; here they are three notes. In m(maj7) the m is for the third, the maj7 for the seventh. 5 or (no3): root and fifth alone. 6: add the sixth. sus4 or sus2: the fourth or the second instead of the third; sus alone is sus4. aug or +: a high fifth. 9, 11 and 13: with the seventh, and with the notes above the octave: 9 is the second, 11 the fourth, 13 the sixth. ♭ or ♯ before a number: that note a half step lower or higher. − and + say the same only behind another number: C7−9 has a ♭9, C7+9 a ♯9. Right after the letter − is m and + is aug: C−9 is Cm9, C+9 is C9 with a high fifth. add9, add2 or 2: the ninth without a seventh; add11 or add4: the eleventh. 6/9 or 69: sixth and ninth. alt: fifth and ninth each lowered or raised."
    private static let colours = "Green is right, yellow not quite, red wrong or missing. The sign beside a note says why: early, late, short, long, or the key you played instead. Tap it to read it in words."
    private static let pedalled = " Notes held by the pedal count for as long as they sound."
    private static let hand = " Which hand plays a key cannot be checked."
    /// What is asked of time and touch in an exercise of Scales and exercises.
    private static func limits(_ drill: Drill, _ settings: Settings) -> String {
        let strict = settings.strict, touches = [drill.touch, drill.leftTouch ?? drill.touch]
        var out = settings.judgeTiming ? ["A note is green up to \(settings.timing) ms before or after its beat, less between fast notes."] : []
        if strict.judgesTime { out.append("It is uneven when it lies more than \(strict.share)% of the distance between two notes off the line of its neighbours. Notes more than 0.8 seconds apart are held only against the beat.") }
        if settings.judgeLength, drill.form != .reach {
            out.append(drill.form.isPedalled ? "The pedal is right when it comes up within 0.3 seconds after the new chord, and goes down again within 0.6." : "Your fingers hold the notes: the pedal counts only where the left hand has to leave them.")
            if touches.contains(.staccato) { out.append("A staccato note is green up to \(settings.staccatoMost)% of its length.") }
            if touches.contains(.legato) || touches.contains(.pairs) { out.append("Joined notes may leave a gap of about a fifth of their length, fast ones up to a third.") }
            if touches.contains(.plain) { out.append("Without a slur a note may be let go early.") }
        }
        if touches.contains(.rolled) { out.append("Chords are rolled from the lowest note up: a key that comes before a lower one is yellow.") }
        return " " + (out + ["At most \(strict.offs)% of the notes may be yellow in a perfect exercise."]).joined(separator: " ")
    }
    private static let freely = "What you played right turns green, and nothing is wrong. Notes that you leave out stay black."
    private static let swing = "Of two eighths, or of two sixteenths where it says 16ths, play the first one longer: about 2 : 1 at slow tempos, closer to even at fast ones. Players differ much in it. Above 140 beats a minute even ones are right, too."
    private static let either = "This tune is played both ways, so both are right."
    private static let doubled = " In a chord a note may be doubled in another octave."
    private static let steady = "The tempo stays as you set it."
    private static let unknown = " “I don’t know” shows the answer and brings the next question. It counts as a miss."
    private static let skip = " “Skip” goes on without the answer, and nothing counts." + levels
    private static let levels = " “Too easy” takes it as known, and the next harder thing comes. “Too hard” brings back the easier one before it."
    /// Of new music. `isHeard`: it is found by ear.
    private static func stays(_ settings: Settings, isHeard: Bool = false, isFree: Bool = false) -> String {
        let bars = settings.bars
        if isFree { return "There is no count-off, no beat and no hurry. The last note found, the next one sounds. If you played on to the end with a wrong key on the way, you hear the same once more. You can also ask for that yourself, as often as you like, with the pedal or with “Hear it again”. Skip leaves it." }
        return settings.once || bars.most == 1 ? "Each passage comes once, and then the next one, however it went." : "From \(bars.first)% right the first time, the next one comes. Otherwise it stays: in free tempo, then in time, and so on, until it is \(bars.enough) in time. After \(bars.most) rounds in time the next one comes in any case. Only the first time counts for your level." + (isHeard ? " It sounds before each round." : "") + " Skip leaves it."
    }
    private static func climb(_ settings: Settings) -> String { "You work on it until it is done for the day. Perfect, with nothing red and at most \(settings.strict.offs)% yellow, it gets faster, in large steps until the first mistake. After a mistake you play it without a beat some times, so that your hands learn it right. Then it goes on from a slower tempo in smaller steps. At the fastest tempo below the mistake, at \(Climb.fastest) beats a minute, or when it had its time, it rests until tomorrow. Only a real piece goes on to a faster tempo of its own. A little every day: over days and weeks the tempo grows by itself." }

    /// Ways to transpose.
    private static let byFingers = "Put your hand on its new place with the same fingers. Then go as the line goes: a step up on the page is a step up in the other key, a leap of a fifth a leap of a fifth."
    private static let byPlaces = "Read each chord and note by its place in the key: 1 is home, 5 the fifth note, V the chord on it. Then play the same place in the other key."
    private static let byLetters = "The letters stay and only the signature changes: a page in D is played in D♭ as if it had five flats in place of its two sharps. A sign before a note moves it by a half step from there."
    private static let byClef = "A third by another clef: the treble staff read as if it were the bass staff, only two octaves up, gives a third up. The bass staff read as if it were the treble staff, two octaves down, gives a third down. The signs are those of the key that is played."
    private static let stepsUp = "First a tune that you know, under five fingers, then new ones; one line; a tune over the notes I and V, then over the chords I, ii, IV and V; a line in each hand; tunes over chords; lead sheets; hymns; accompaniments; parts for wind instruments. Under five fingers it moves by a whole step, a fourth or a fifth; in all the others first by a whole step, then by a third, then by a half step, and first to the keys that most music is in."

    /// How an exercise begins.
    private static func start(_ subject: Subject, _ settings: Settings) -> String {
        let practice = settings[practice: subject]
        return (practice == .off ? "" : "Each exercise starts with a practice round, \(practice == .free ? "in free tempo" : "with the metronome"), which is not graded. Then it comes in time. ") + "A new one begins at \(settings.push.firstTempo) beats a minute"
            + ". The gear on this page changes that."
    }

    /// What the exercise at hand asks for beyond its item.
    struct Facts: Equatable {
        /// The piece whose left hand goes on under these chords.
        var under: String?
        var shown = Harmony.Shown.symbols, pattern = Harmony.Pattern.held
        /// There is no beat, and the player says when it is over. It gets faster after each perfect time. A piece that was opened to be played.
        var waits = false, pushes = false, isPiece = false
        /// It is only read, and not graded.
        var isPractice = false
        /// It is asked in a check-up, or the answer stands there: then its name and what is said of it give nothing away.
        var isCheckUp = false, isOpen = false, asked: MusicKey?
        /// Of a rhythm: its keys count, too. The loudness that is asked for. Another key than the written one.
        var hasKeys = false, loudness: String?, key: String?
        /// Of Scales and exercises what is on the page, with all that is different about it this time, and whether only its name stands there.
        var drill: Drill?, isNamed = false
        /// One of the pieces for those who begin to read.
        var isFirst = false
        /// The page asks for swing.
        var isSwung = false
        /// Even and swung eighths are both right.
        var isEither = false
    }

    /// `item`: as the course names it. In a check-up it says what to do and what counts, and nothing that would answer the question.
    @MainActor static func of(_ subject: Subject, _ item: String, _ settings: Settings, _ facts: Facts = Facts()) -> Guide? {
        guard var own = whole(subject, item, settings, facts) else { return nil }
        if facts.isPractice {
            if facts.waits, !own.task.hasPrefix("No beat") { own.task += " No beat: play it as often as you like, then press Done." }
            if !facts.waits, [.technique, .passages].contains(subject) { own.task = "Read it with the metronome." }
            own.rows.removeAll { ["What counts", "How it goes on"].contains($0.head) }
            own.rows.insert(Row(head: "Practice round", text: "Nothing of this round is graded or counted. After it the same music comes graded."), at: 0)
        }
        guard facts.isCheckUp else { return own }
        own.isCheckUp = true
        let kept: Set = ["Practice round", "On the page", "Before the first note", "What to play", "What the app plays", "What counts", "1. Listen", "2. Copy", "3. Your own", "Trading fours"]
        own.rows = own.rows.filter { kept.contains($0.head) || subject == .notes && Quiz.kind(item) == nil && $0.head == "What to do" }
        if subject == .chords { own.rows.removeAll { $0.head == "What counts" }; own.rows.append(Row(head: "What counts", text: "All notes of the chord, in one hand or both, in any position. A wrong key counts at once.")) }
        if !subject.isPlayed { own.rows.append(Row(head: "What passes", text: "Two right answers of a kind, and more right than wrong; three where there are only two or three answers to choose from, one where the kind has only one question. Do not guess: “I don’t know” brings an easier question.")) }
        own.rows.append(Row(head: "In a check-up", text: "Nothing is explained yet: what you do not know is explained when you work on it."))
        return own
    }

    @MainActor private static func whole(_ subject: Subject, _ item: String, _ settings: Settings, _ facts: Facts) -> Guide? {
        let parts = item.split(separator: ":").map(String.init), pattern = facts.under.map { "left hand as in \($0), on the notes of each chord." }
        let later = settings.scoresBars ? " The right notes of a bar appear when the next one begins." : " Each note appears when its time is over.", loudness = facts.loudness.map { ", " + $0 } ?? ""
        func octave(_ isExact: Bool) -> String { facts.shown == .notes ? ", in the written octave" : isExact ? ", in the right octave" : ", in any octave" }
        /// Of chords that come close to one another the octave is told by the one before.
        func place(_ isExact: Bool, _ isNear: Bool) -> String { isNear && !isExact && facts.shown != .notes && facts.under == nil ? ", each chord in the position nearest to the one before, of two equally near the one against the bass, the first one in any position unless a note is named under its symbol" : octave(isExact) }
        func doubled(_ isExact: Bool) -> String { facts.shown == .notes || isExact ? "" : Self.doubled }
        switch subject {
        case .harmony:
            guard let (progression, voicing) = Harmony.split(item) else { return nil }
            let plays = settings.playsBass && voicing.needsBass && !facts.waits, way = switch facts.pattern {
            case .held: ""
            case .quarters: " On every beat."
            case .charleston: " Each twice: on the first beat, and half a beat before the third."
            case .broken: " One note after the other."
            }
            // Where the bass moves by itself, the left hand has another note than the root.
            let own = progression.chords.allSatisfy { $0.bass == nil } ? voicing.task : voicing == .root ? "Left hand: only the lowest note, B for G/B." : "Left hand the lowest note, B for G/B, right hand the whole chord, close to the one before."
            let task = (pattern.map { "Right hand the chord, \($0)" } ?? own) + way, seeks = facts.waits && !facts.isPractice
            // What else the title and the symbols of this one need.
            let written = (progression.title.contains("–") ? " Chords joined by a dash share a bar." : "") + (progression.title.contains { "♭♯".contains($0) } ? " ♭ or ♯ before a numeral: a half step below or above that note of the major scale, in minor too: ♭VI in C minor is A♭." : "")
            let larger = progression.chords.contains { $0.type.rawValue.contains { "9♭♯".contains($0) } || $0.type.rawValue.contains("1") } ? " Of a chord with a 9, 11 or 13 you may add the notes that are not written." : ""
            // One chord alone, in free tempo, is not written out. A chord with a 9, 11 or 13 over its root does not begin on that.
            let isAlone = seeks && progression.chords.count == 1, isOnRoot = [.close, .left].contains(voicing) && progression.chords[0].bass == nil && voicing.forms(progression.chords[0].type).first.map { ($0.split(separator: "|").last ?? "").trimmingCharacters(in: .whitespaces).hasPrefix("1-") } == true
            let page = facts.shown == .notes ? "The notes, with the chord symbols above them." : (facts.shown == .symbols ? "Chord symbols" : settings.harmony.numbers ? "The chords as numbers" : "The chords as Roman numerals") + " over empty bars." + (isAlone ? "" : " \(voicing == .root ? "The first note" : "Only the first chord") is written out, to show where to begin.") + (isOnRoot ? Self.begins(voicing == .left ? "left" : "right") : "") + later
            return Guide("Progressions", task + (plays ? " The app plays the root." : "") + (seeks ? " No beat: take the time you need." : ""), [
                "On the page": page,
                "What to play": "One chord for each symbol" + (facts.pattern == .held && facts.under == nil ? seeks ? ", as slowly as you like. " : ", on the beat, held until the next one. " : ". ") + task + (progression.bars <= 4 && settings.harmony.rounds > 1 ? " After the last round the home chord closes it." : ""),
                "What the app plays": plays ? "The root of each chord, low and at the beginning of the bar, because your hands leave it out or may have another note at the bottom. You do not play it." : facts.waits ? nil : "Only the metronome.",
                "Chord symbols": symbols + ([.close, .left].contains(voicing) ? Self.order : ""),
                "In C major": [.close, .left].contains(voicing) ? Self.inC(voicing, numbers: settings.harmony.numbers) : nil,
                "From chord to chord": [.close, .left].contains(voicing) ? Self.next(voicing, numbers: settings.harmony.numbers) : nil,
                "\(progression.title)": settings.harmony.numbers ? (facts.shown == .numerals ? "The numbers are" : "The small signs under the symbols are") + " the places of the chords in the key: \(progression.isMinor ? "in minor 6- is the home chord and 3 the one a fifth above it, in A minor A C E and E G♯ B; some charts call the home chord 1-" : "1 is the chord on the first note of the key, 5 the one on the fifth, in C major C E G and G B D"). A dash is a minor chord, ° a diminished one.\(progression.chords.contains { $0.bass != nil } ? " After the slash stands the lowest note, by its place in the key: 1/3 is the chord on 1 over the third note." : "") You play the same progression in every key." + written
                    : (facts.shown == .numerals ? "The numerals are" : "The small signs under the symbols are") + " the places of the chords in the key: \(progression.isMinor ? "i is the chord on the first note of the key, V the one on the fifth, in C minor C E♭ G and G B D" : "I is the chord on the first note of the key, V the one on the fifth, in C major C E G and G B D"). Small letters are minor chords\(progression.isMinor ? "" : ", as vi, A C E"), ° and ø diminished ones.\(progression.chords.contains { $0.bass != nil } ? " /3, /5 and /7 name the lowest note of the chord: V/3 is the V chord over its third. Books write V6 for it; in Theory a numeral after the slash, as in V7/ii, names the chord to which the V7 leads." : "") You play the same progression in every key." + written,
                "What counts": seeks ? "The right keys\(place(settings.exact, !voicing.near.isEmpty)); not when they come, nor how long you hold them.\(voicing == .root ? "" : doubled(settings.exact) + larger) A wrong key turns red and shows the notes of its chord, and you go on looking. The result is the share of the chords that you found without a wrong key."
                    : "The right keys\(place(settings.exact, !voicing.near.isEmpty)), on the beat, and held for their full length.\(voicing == .root ? "" : doubled(settings.exact) + larger) " + colours + pedalled,
                "How it goes on": seeks ? "There is no count-off and no metronome. The last chord found, the next progression comes. With less than \(settings.practiceLow)% right the same one comes once more, \(settings.tries) times in all on one day." : nil,
                "From easy to hard": "One chord, two chords, then progressions from songs, blues and jazz. First only the root, then the chord from its root up, the chord closest to the one before, chords without their root, and finally a triad of another root over third and seventh."])
        case .leads:
            guard let way = LeadWay(rawValue: parts[0]) else { return nil }
            let voicing = way.voicing, tune = way.group == .accompany && settings.leads.tune, bass = settings.playsBass && voicing?.needsBass == true && way != .left
            let plays = tune || bass ? "The app plays the " + (tune ? bass ? "tune and the bass." : "tune." : "bass.") : nil
            let task = pattern.map { "Right hand the tune, \($0)" } ?? [way.task, plays].compactMap { $0 }.joined(separator: " ")
            return Guide("Lead sheets", task, [
                "What a lead sheet is": "Just a tune with chord symbols above it. In sight reading every note is written; here you make the chords from the symbols.",
                "On the page": (way.group == .accompany ? "The chord symbols\(facts.shown == .notes ? " and the notes" : " over empty bars")" + (tune ? ": the app plays the tune." : ".") : "The tune, with the chord symbols above it.") + (facts.shown == .notes ? " The chords are written out." : " Only the first chord is written out, to show where to begin." + later) + (way == .walking ? " The bass line is written." : way == .fills ? " The fills are written out." : ""),
                "What to play": task,
                "What the app plays": tune ? "The tune" + (bass ? ", and the bass note of each chord." : ".") : bass ? "The bass note of each chord." : "Only the metronome.",
                "In C major": voicing == .close || voicing == .left ? Self.inC(voicing!, numbers: nil) : nil,
                "From chord to chord": voicing == .close || voicing == .left ? Self.next(voicing!, numbers: nil) : nil,
                "Chord symbols": symbols + (voicing == .close || voicing == .left ? Self.order : "") + further + (way == .position ? " Leave that bass note out here: a bass player would play it." : [.rootless, .spread].contains(way) ? " Leave that bass note out here: the app plays it." : way == .left ? " Over a bass note that is not in the chord its root may be left out: Dm7/G is G F A C." : ""),
                "“Swing” over the music": facts.isSwung ? swing + " To play a tune without it: Tunes, on the page of Lead sheets." : nil,
                "Even or swung": facts.isEither ? either + " To be asked for swing: Tunes, on the page of Lead sheets." : nil,
                "What counts": "The right keys, those of the chords\(place(settings.exact, way == .fills || voicing?.near.isEmpty == false).dropFirst()), on the beat, and held until the next chord.\([.bass, .roots].contains(way) ? "" : doubled(settings.exact)) " + colours + pedalled,
                "How it goes on": stays(settings),
                "From easy to hard": "Bass notes under a tune that the app plays; whole chords under it; the tune with bass notes, with chords, with shells; more notes under the tune; chords without their root; finally bass and chord in turn, a walking bass, and fills in the gaps of the tune. The tunes get harder, too."])
        case .transposing:
            guard let step = settings.transposing.step(item) else { return nil }
            let key = facts.key, isLead = step.kind == .leads, way = step.keepsLetters ? Self.byLetters : step.kind == .five ? Self.byFingers : [.line, .lines, .parts].contains(step.kind) ? Self.byFingers + " " + Self.byClef : Self.byPlaces
            return Guide("Transposing at sight", key.map { "Play it in \($0), not in the key that is written." } ?? "First the tune as it is written. After it the same one comes in another key.", [
                "On the page": (step.isKnown ? "A tune for one hand that you have played before, or one that comes as it is written first." : step.way == .roots ? "A tune over the notes I and V, all written out." : step.kind.name + ". " + step.kind.details) + (isLead ? " Of the chords only the first one is written out, for the place to begin. The symbols are written in the key of the page, too." + later : ""),
                "What to play": "Every note as far up or down as the line above the music says. The page stays in its own key.",
                "What the app plays": isLead && settings.playsBass && settings.transposing.chords.voicing?.needsBass == true && settings.transposing.chords != .left ? "The bass note of each chord, in the key that is played." : nil,
                "A way to do it": way,
                "What counts": "The right keys\(key.map { " of \($0)" } ?? ""), in the octave that the distance gives\(isLead && !settings.exact ? ", those of the chords in any octave" : ""), on the beat, and held as long as they are written. " + colours + pedalled + " A wrong key is drawn where it would stand on this page; the name beside it is that of the key that was played.",
                "How it goes on": stays(settings) + (settings.autoTransposing ? " What goes well gets faster and harder; what was right \(settings.transposingRule.known) times\(settings.transposingRule.nextDay ? ", the last time on another day," : "") is known, and the next step comes in." : ""),
                "From easy to hard": Self.stepsUp])
        case .rhythm:
            guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
            let keys = facts.hasKeys ? "with the written notes." : "on any key.", split = "\(keyNames[settings.rhythm.split % 12])\(settings.rhythm.split / 12 - 1)"
            let isReal = way == Rhythm.piece
            let task = isReal ? "\(ratio.map { "\($0.right) notes in the right hand against \($0.left) in the left" } ?? skill!.name) in a real piece: play what is written, in time." : ratio.map { "Both hands at once: \($0.right) even notes in the right hand against \($0.left) in the left\(facts.hasKeys ? ", with the written notes" : "")." }
                ?? (!settings.autoRhythm && settings.rhythm.kind == .echo ? "Listen, then play the same rhythm, " : way == 1 ? "Play the written rhythm with one hand, " : [2, Rhythm.notes].contains(way) ? "One hand plays the rhythm, the other the beat, " : "Each hand plays its own rhythm, ") + keys
            return Guide("Rhythm: \(skill?.name ?? ratio?.name ?? "")", task, [
                "On the page": "The upper staff is for the right hand, the lower one for the left. " + (isReal ? "Bars from a real piece that have this rhythm, different ones each time. " + (settings.autoRhythm ? "As they go well, the bars around the rhythm get harder." : "“How hard” sets how hard they are; at first as hard as Automatic has come.") + " If only one hand plays, the app plays the other one." : facts.hasKeys ? "The keys count, too." : "You can play any key: from \(split) up it counts as the right hand."),
                "What it is": (skill?.about ?? ratio?.about).map { $0.prefix(1).uppercased() + $0.dropFirst() + "." },
                "Swing": skill?.swings == true && !isReal ? "The two eighths of a beat are written alike, but the first lasts \(settings.rhythm.swing)% of the beat and the second \(100 - settings.rhythm.swing)%. At 67% that is as the first and the last of three triplet notes. Played even, the second one is early." : nil,
                "The letters under the title": ratio?.grid == nil || isReal ? nil : "B both hands, R right, L left, in equal parts of the time.",
                "The tempo": skill?.group != .tempo ? nil : "It changes evenly from the word above the staves. rit., ritardando: gradually slower. accel., accelerando: gradually faster. The number is the tempo it leads to\(isReal ? "; the app sets it. Here rit. stands for each word of the score that means slower, such as rallentando, ritenuto or allargando, accel. for each that means faster" : ""). a tempo: straight back to the first tempo. "
                    + (skill!.id == "alone" ? "While it changes, the metronome ticks only on the first beat of each bar: you keep the rest." : "The metronome follows."),
                "The metronome": settings.divides && !facts.waits ? "Below \(settings.divideBelow) beats a minute it also ticks softly between the beats, dividing them as the rhythm does." : nil,
                "What counts": "When you press each key, against the beat, and how long you hold it. Up to \(settings.rhythm.timing) ms early or late is green, less between fast notes; what is more than twice as far off does not count. " + (settings.rhythm.judgesEvenness && !isReal ? "Each note is also compared with those around it. " : "") + colours + pedalled,
                "How it goes on": facts.pushes ? climb(settings) : isReal && !facts.isCheckUp ? stays(settings) : !settings.autoRhythm && settings.rhythm.kind == .echo ? stays(settings, isHeard: true) : steady,
                "In which order": "What comes most often in the piano pieces that the app has comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then on simple notes (one note, five fingers, broken chords, a scale), then in real pieces, easy ones first."])
        case .technique:
            guard let drill = facts.drill ?? Drill.split(item).flatMap({ Drill($0.group) }) else { return nil }
            let page: String? = !facts.isNamed && (settings.autoTechnique || settings.technique.page == .notes) ? nil
                : "The exercise named above the staves. Its notes are hidden and appear bar by bar once you have played them" + (!settings.autoTechnique && settings.technique.page == .nothing ? "; the next key comes by itself, in the chosen order." : ".")
            return Guide("\(Subject.technique.title): \(drill.family.rawValue)", (facts.waits ? "No beat\(loudness): play it as often as you like, then press Done." : "Play it perfectly: every note right, even, on the beat\(loudness).") + (drill.form == .heldOctaves ? " Stop when your hand tires." : ""), [
                "What to play": (page ?? (drill.form == .reach ? drill.leap.kind.isFind ? "Each written note or chord, with your hands off the keys before it." : "The written notes: from one position to another and back, the same two for four bars." : "The written notes." + (drill.hasNumbers(settings.technique.fingers) ? " The small numbers are a fingering. It is an offer: the app hears which keys you play, not with which finger or hand." : ""))) + drill.ways,
                "Where to look": drill.form == .reach ? "At the notes as long as you can. Feel for the groups of two and three black keys; before a wide leap a short look at the key helps. Move to the next place at once and be there before the beat." : nil,
                "How loud": facts.loudness == nil ? nil : "As the signs between the staves say: pp very soft, p soft, mp and mf in between, f loud, ff very loud. crescendo: gradually louder. diminuendo: gradually softer.",
                "\(drill.form.rawValue)": drill.help,
                "What counts": facts.waits ? freely : "Right notes, played evenly: each is compared with its neighbours, in time and in loudness, the way you hear it. " + (drill.form == .reach ? "How long you hold a note does not count: your hand needs the time. " : "") + colours + limits(drill, settings),
                "How it goes on": facts.waits ? nil : facts.pushes ? climb(settings) + (settings.push.keys > 0 ? " Each day has one key, the one that waited longest." : " One key is worked at a time, then the next one.") : steady,
                "How fast": "The goal is even sixteenth notes, four to a beat, at \(settings.technique.most / 4) beats a minute; less for chords, octaves and leaps. It gets faster than that only if you set the tempo yourself."])
        case .passages:
            if facts.isPiece {
                return Guide(Subject.passages.title, facts.waits ? "No beat: play it as often as you like, then press Done." : "Play the bars perfectly: every note right, even, on the beat.", [
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "Even or swung": facts.isEither ? either : nil,
                    "What counts": facts.waits ? freely + " The result names the bars in which you left out notes." : "Right notes, on the beat and even; at most \(settings.strict.offs)% of them may be yellow. " + colours + pedalled + hand,
                    "How it goes on": facts.waits ? nil : facts.pushes ? climb(settings) : steady])
            }
            return Guide(Subject.passages.title, facts.waits ? "No beat: play it as often as you like, then press Done." : item.hasSuffix(":heart") ? "Play it by heart: the notes disappear, more of them each time." : item.hasSuffix(":in") ? "Play the passage with the bars around it." : "Play the passage perfectly.", [
                "What it is": "Bars that went wrong, or that you chose: from Sight reading, from a score, from a photo.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "Even or swung": facts.isEither ? either : nil,
                "How it goes on": climb(settings) + (settings.playing.apart ? " On two staves first each hand alone, then both, then" : " Then") + " one key after the other until it goes in all of them" + (settings.playing.heart ? ", finally by heart." : ".")])
        case .keys:
            let own = settings.options
            return Guide("Sight reading", facts.waits ? "No beat: play it as often as you like, then press Done. Look ahead." : (facts.key.map { "Play it in \($0), not in the written key, in time." } ?? "Play what is written, in time.") + " Keep going if you make mistakes.", [
                "On the page": facts.waits ? "Harder music than in time. Bars in which you left out notes come back once." : "Music you have not seen before, so hard that you get \(settings.practiceLow) to \(settings.practiceHigh)% right. The easiest pieces are for one hand that stays in place: a finger for each of three to five notes. The upright bar shows where the music is.",
                "Before the first note": !facts.isFirst ? nil : "Sit tall in front of the middle of the keyboard, your elbows about level with the keys, shoulders and wrists loose, the fingers gently curved. In both hands the fingers have numbers: 1 the thumb, 2 the index finger, 3 the middle finger, 4 the ring finger, 5 the little finger. The upper staff is for the right hand, the lower one for the left. The number at the first note of a hand says which finger plays it; each of the others lies on the next key of the scale. To find a key: C lies just left of two black keys, F just left of three.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "Even or swung": facts.isEither ? either : nil,
                "In another key": facts.key.map { "All notes move by the same distance: the piece sounds the same, only higher or lower. Think in \($0), and of the steps between the notes." },
                "What the app plays": facts.waits ? nil : own.sings ? "In songs, the singer's part." : own.accompanied ? "The other hand." : "Only the metronome.",
                "What counts": facts.waits ? freely : "The right keys, on the beat, held as long as written. " + colours + pedalled + hand,
                "How it goes on": facts.waits ? nil : stays(settings),
                "What helps": "While it counts, look at signature, metre and the hardest bar. Keep your eyes ahead of your hands."])
        case .notes where Quiz.kind(item) == nil:
            return Guide(Subject.notes.title, "Listen, then play the same notes.", [
                "What to do": "Listen. When the sign at the top says “Play”, find the note on the piano and play it\(settings.room.isWhole ? " in the same octave" : settings.room.hasOctaves([]) ? " in the same octave; one that lies beyond your keys in any octave" : ". On this keyboard any octave is right, because its buttons move the keys"). Only your first answer counts, for the score at the top and for how soon the note comes again. The speaker button plays the question again." + unknown + (facts.isCheckUp ? "" : skip),
                "What helps": "Sing the note before you play it. New notes come one by one, among the ones you know.",
                "From easy to hard": "One note at a time, then more octaves, then two or more notes in a row."])
        case .chords:
            return Guide("Chord notation", "Play the chord that the symbol names, in any octave.", [
                "What to do": "All notes of the chord, in one hand or both, \(settings.rootLowest ? "with the root as the lowest note" : "in any position"). A note may be doubled in another octave: C E G C is C, as C E G is, and the symbol stays the same. Only a letter after a slash, as in C/E, asks for that bass note." + unknown + skip,
                "What counts": "All notes down together. A wrong key counts at once, and so does a chord of three or more notes that you let go before it is whole. One or two notes are a search.",
                "What may be missing": (settings.omissions ? "The fifth in chords of four and more notes, unless the symbol changes it; the ninth in m11 and in chords with a 13; the third in 11 and maj11." : "Nothing of the chord itself.")
                    + (settings.rootless ? " The root, where a bass player would have it." : "") + (settings.omissions ? " Over a bass note that is no note of the chord its root: Dm7/G is G with F A C." : ""),
                "What may be added": "The 9 to chords with ♯11 or ♭13, the 11 to 13, maj13 and m13, the 13 to 9♯11.",
                "Chord symbols": symbols + further,
                "From easy to hard": "Major and minor chords first, then sevenths, then all others, the most frequent first, as counted in songs and jazz tunes.",
                "Level": "That of the hardest tunes whose symbols you can read: in four of five such tunes you know at least nine symbols of ten."])
        case .notes, .byEar, .theory:
            guard let kind = Quiz.kind(item) else { return nil }
            let quiz = settings[quiz: subject], isExact = quiz.exact, isFree = quiz.isFree && kind.hasBeat && subject != .theory
            var own = Guide(kind.title, kind.task, [
                "What to do": kind.help + (kind == .melody && !isFree ? " After the count-off play it in the same beat, with its lengths and rests." : "") + (subject == .theory ? "" : " The sign at the top says when to listen and when to play.") + (kind.hasBeat ? "" : unknown) + skip,
                "What counts": isFree ? "Only the notes, \(isExact ? "in the right octave" : [.bass, .progression].contains(kind) ? "each in any octave" : "in any octave that you stay in")." + (kind == .progression && !isExact ? Self.doubled : "") + " A wrong key turns red, and you go on looking. What you found with the first key counts for your level."
                    : kind.hasBeat && subject != .byEar ? "Notes, lengths, tempo and rests, as strictly as in Sight reading, \(isExact ? "in the right octave" : [.bass, .progression].contains(kind) ? "each in any octave" : "in any octave that you stay in")." + (kind == .progression && !isExact ? Self.doubled : "") + " The first try counts."
                    : kind == .melody ? "Notes, lengths, tempo and rests, as strictly as in Sight reading, \(isExact ? "in the right octave" : "in any octave that you stay in"). Of the easiest phrases only the notes count, until one was right. The first try counts."
                    : kind == .side ? "Only the direction: any key above or below the first note, or the same key."
                    : kind.isExample && ![.leads, .made, .home, .moved].contains(kind) ? "The right answer. The first try counts."
                    : kind == .circle ? "The right keys, each in any octave."
                    : "The right notes" + ([.staff, .far, .clef].contains(kind) ? ", in the written octave." : isExact ? ", in the right octave." : kind == .above ? ", in any octave, also on the other side of the written one." : [.interval, .scale, .mode, .voices].contains(kind) ? ", in any octave that you stay in." : ", in any octave." + (kind.hasChords ? Self.doubled : ""))
                        + (kind.hasChords ? (subject == .theory ? " The fifth of a chord with a seventh may be left out." : kind == .progression ? " The ninth of V7 may be added." : "") + " Three or more keys that you let go before the chord is complete are an answer." : "")
                        + " The first try counts." + (subject != .theory ? " The speaker button plays the question again." : ""),
                "The level": [.melody, .voices, .tune].contains(kind) ? "5 is about as hard as grade 5 of ABRSM, the British exam board. By ear that is the app's own estimate." : nil,
                "How it goes on": kind.hasBeat ? stays(settings, isHeard: true, isFree: isFree) : nil])
            // What the very item means, unless that would be the answer.
            if facts.isOpen || !Quiz.isAnswer(item), let text = Quiz.explained(item, besides: facts.isOpen ? nil : facts.asked) { own.rows.insert(Row(head: Quiz.name(item) ?? kind.title, text: text), at: 0) }
            return own
        case .solo:
            guard let (_, way) = Solo.split(item) else { return nil }
            let own = settings.solo, fours = way == .fours, bars = settings.bars
            return Guide("Improvisation: \(way.name.lowercased())", way.task, [
                "What it is": "Making up a line while the chords go by. You learn it like a language: first copy, then speak.",
                "1. Listen": fours || !own.listens ? nil : "The app plays a short line over the chords, once round. Then it counts you in: “Your turn in 4, 3, 2, 1” at the top of the page.",
                "2. Copy": fours || own.matches == 0 ? nil : "Play the same line" + (own.along ? " together with the app" : "") + (own.writes ? ". It is on the staff, and its keys light up on the keyboard as they sound." : ". You find it by ear.") + " Any octave will do.",
                "3. Your own": fours || own.frees == 0 ? nil : "The chords go on, and the line is yours. Keep going, and keep it simple. Rests belong to it: only a silence of more than \(own.rest) beats is called a gap. Repeat a bit of the line you copied, change its rhythm, turn it round.",
                "Trading fours": fours ? "The app plays four bars, and the sign at the top counts you in. Then you answer with four, and so on." : nil,
                "How it goes on": settings.once || bars.most == 1 || !fours && own.matches == 0 ? nil : "If \(fours ? "it" : "the line you copied") was \(bars.first)% right or more the first time, the next one comes. Otherwise the same stays, in free tempo and in time in turn, until it is \(bars.enough) in time, for \(bars.most) rounds in time at most. Skip leaves it.",
                "On the page": "The chords bar by bar. A / means that the chord before goes on.",
                "Chord symbols": symbols + further,
                "Which notes": way.details.prefix(1).uppercased() + way.details.dropFirst() + "." + (facts.shown == .notes ? " They are marked in blue on the keyboard on the page; the dark ones belong to the current chord." : "") + ([.few, .tones].contains(way) ? "" : " Over a dominant chord before a minor one ♭9, ♯9 and ♭13 fit, too, unmarked. In a blues the blues scale of the key fits over all its chords: C E♭ F G♭ G B♭ in C. Over Cm6 both B and B♭ fit: books differ.")
                    + (way == .tones ? "" : " A half step on the way to a note that fits is red at first and counts when that one comes.") + " A note up to half a beat before a new chord may belong to it already. Orange is what the app plays, green a key you play that fits, yellow a note of the line that is early or late, red one that does not fit.",
                "What counts": fours ? "How many notes fit." : "How much of the line was right; whether your own went on, without a silence of more than \(own.rest) beats; and " + (way == .guide ? "whether each new chord begins with its third or seventh, at the latest one and a half beats after it. Every note that does not fit takes something away."
                    : way == .motif ? "in how many bars the motif comes: as many notes, in its rhythm, going up and down as it does. A bar that goes another way, or has a note that does not fit, counts half."
                    : way == .altered ? "whether each chord that leads home gets at least one of ♭9, ♯9, ♯11 and ♭13. Every note that does not fit takes something away." : "how many of its notes fit.") + " There are no marks for taste.",
                "From easy to hard": "One chord, two chords, whole progressions; first two notes and a rhythm, then the notes of the chord, its scale, thirds and sevenths that lead from chord to chord, trading fours, a motif, altered scales."])
        }
    }
}

extension Guide {
    /// The words of music, each with what the texts call it and what it means, for someone who never learned them.
    static let glossary: [(word: String, found: [String], meaning: String)] = [
        ("Beat", ["beat"], "the even pulse that you tap your foot to."),
        ("Bar", ["bar", "bars"], "the space between two upright lines on the page, often four beats long."),
        ("Metre", ["metre", "metres"], "how the beats of a bar are counted. The two numbers at the beginning, the time signature, say it. 3 over 4: three quarters, each of them a beat. 2 over 2: two halves, each of them a beat. 6 over 8: six eighths, in two beats of three."),
        ("Quarter, eighth, sixteenth", ["quarter", "quarters", "eighth", "eighths", "sixteenth", "sixteenths", "halves"], "how long a note is. In most music a quarter lasts one beat, an eighth half of it, a sixteenth a quarter of it, a half note two beats. British books say crotchet, quaver and semiquaver, and minim for a half note."),
        ("Dotted note", ["dotted"], "a note with a dot after it lasts half as long again."),
        ("Rest", ["rests", "silences", "silence"], "a sign for silence. It lasts as long as the note of its name."),
        ("Tie", ["ties", "tie", "tied"], "a curved line between two notes on the same key: the second is held, not struck."),
        ("Triplet", ["triplet", "triplets"], "three equal notes in the time of two."),
        ("Syncopation", ["syncopated", "syncopation"], "notes that begin between the beats and sound over the next one."),
        ("Half step", ["half step", "half steps", "whole step"], "from one piano key to the next, black or white. A whole step is two of them. Also called semitone and tone."),
        ("Sharp ♯, flat ♭ and natural ♮", ["sharp", "sharps", "flat", "flats", "♭", "♮", "natural", "signs", "sign"], "♯ makes a note a half step higher, ♭ a half step lower, ♮ takes them back. Before a note such a sign holds to the end of the bar, in that octave."),
        ("Octave", ["octave", "octaves"], "from a note to the next one with the same name, 12 half steps away."),
        ("Scale", ["scale"], "the notes that a piece is built from, in a row up to the octave. Major and minor have seven: C major is C D E F G A B C."),
        ("Key, as in C major", ["of the key", "in the key", "every key", "all keys", "the key", "major key", "relative key"], "the scale a piece uses, named after its first note, where the music comes to rest. Not to be mixed up with the keys of the piano."),
        ("Tonic", ["tonic"], "the first note of the key, its home: C in C major."),
        ("Signature", ["signature"], "the sharps or flats at the beginning of each line. They hold in the whole line, in every octave. Each signature belongs to one major and one minor key: no signs at all to C major and A minor."),
        ("Chord", ["chord", "chords"], "three or more notes that belong together. A major chord has 4 half steps, then 3: C E G. A minor chord has 3, then 4: C E♭ G."),
        ("Root", ["root"], "the note that a chord is built on and named after: C in C, Cm and C7."),
        ("Third, fifth, seventh, ninth", ["third", "thirds", "fifth", "seventh", "sevenths", "ninth", "thirteenth", "sixth", "fourth"], "notes counted along the scale, the first one included. From C: E or E♭ is the third, G the fifth, B or B♭ the seventh, D above the octave the ninth."),
        ("Bass note", ["bass note", "bass notes", "lowest note", "lowest notes"], "the lowest note that sounds. It need not be the root."),
        ("Position, inversion", ["position", "inversion"], "which note of the chord is lowest. C E G has its root there; E G C is the first inversion, G C E the second. Of the hand, position is the place of its five fingers."),
        ("Voicing", ["voicing", "voicings"], "how the notes of a chord are laid out over the keys."),
        ("Progression", ["progression", "progressions"], "chords that follow each other, as in the verse of a song."),
        ("Shell", ["shell", "shells"], "the smallest form of a chord: its root with its third or its seventh. Some books play all three."),
        ("Guide tones", ["guide tones"], "third and seventh of a chord. They tell you its kind, and move least from chord to chord."),
        ("Triad", ["triad", "triads"], "a chord of three notes: root, third and fifth."),
        ("Walking bass", ["walking bass", "bass line"], "a line of even notes, one on each beat, that walks from the root of one chord to the root of the next."),
        ("Altered scale", ["altered scale", "altered scales"], "a scale for a chord that leads home, as G7 before C: root, third and seventh of the chord, and the tense notes between them, ♭9, ♯9, ♯11 and ♭13. On G: G A♭ B♭ B C♯ E♭ F."),
        ("Motif", ["motif"], "a few notes with a rhythm, easy to remember, that come back in other places."),
        ("Trading fours", ["trading fours"], "taking turns, four bars each."),
        ("Mode", ["mode", "dorian", "mixolydian", "lydian", "phrygian", "locrian"], "the seven notes of a major scale, starting from another of them. Dorian: D E F G A B C D."),
        ("Pentatonic and blues scale", ["pentatonic", "blues scale"], "five notes of the major scale that fit over most chords of their key, C D E G A in C; and the scale of the blues, C E♭ F F♯ G B♭, where F♯ is also written G♭."),
        ("Tritone", ["tritone"], "six half steps, half an octave."),
        ("Interval", ["interval", "intervals"], "the distance between two notes. Its number counts the letters, the first one included: from C to E is a third."),
        ("Dominant", ["dominant"], "the fifth note of the key and the chord on it, G7 in C; it leads home. A dominant chord is one of that kind: a major chord with a low seventh."),
        ("Leading note", ["leading note"], "the seventh note of the key, a half step below home, to which it leads: B in C. American books say leading tone."),
        ("Cadence", ["cadence", "cadences"], "the two or three chords with which a phrase ends."),
        ("Polyrhythm", ["polyrhythm", "polyrhythms", "3 against 2"], "two even rhythms at once, as 3 against 2. Also called cross rhythm."),
        ("Ledger line", ["ledger line"], "a short line for a note above or below the staff."),
        ("Clef", ["clef", "clefs"], "the sign at the beginning of a line. It says which note is where."),
        ("Fingering", ["fingering", "finger numbers"], "the small numbers at the notes say which finger plays them. In both hands 1 is the thumb, 2 the index finger, 3 the middle finger, 4 the ring finger, 5 the little finger."),
        ("Legato, staccato", ["legato", "staccato"], "legato: each note is held until the next one sounds. Staccato: short, with a gap after it."),
        ("Tenuto, portato", ["tenuto", "portato"], "tenuto, a line at the note: held for its length. Portato, dots under a slur or a dot with a line: between legato and staccato."),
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
        case .close: "Left hand the root, right hand the whole chord, close to the one before. A 9, 11 or 13 in the symbol belongs to it."
        case .left: "Left hand: the whole chord, close to the one before."
        case .open: "Left hand root and fifth, right hand third and root, close to the chord before."
        case .shell: "Left hand: root and seventh, or root and third, close to the chord before. The small line under the symbol says which. C6 has its sixth in place of the seventh, Csus4 its fourth in place of the third."
        case .guide: "Left hand the root, right hand third and seventh, close to the ones before. C6 has its sixth in place of the seventh, Csus4 its fourth in place of the third."
        case .rootless: "Left hand: third, fifth, seventh and ninth, F A C E for Dm7, close to the chord before. On a dominant chord the 13 takes the place of the fifth, B E F A for G7; before a minor chord whose root lies a fifth below they are ♭9 and ♭13, B E♭ F A♭. With a ♭9 in the symbol the fifth stays, B D F A♭; other books play a 13 or ♭13 for it. The ninth lies a whole step above the root, also where the key has another note: Em7 in C major has F♯. ø and dim7 chords have their root in place of the ninth, C6 its sixth in place of the seventh."
        case .fourths: "Left hand: three notes about a fourth apart, close to the chord before. The small line under the symbol says which."
        case .spread: "Left hand third and seventh, right hand ninth and fifth, close to the chord before. On a dominant chord the 13 takes the place of the fifth, unless the symbol has a ♭9; before a minor chord whose root lies a fifth below they are ♭9 and ♭13. ø and dim7 chords have their root in place of the ninth."
        case .upper: "Left hand third and seventh, right hand a triad of another root, as D over C7, close to the chord before; on ø and dim7 it may be their own diminished triad. The small line under the symbol names it."
        case .drop2: "The chord in both hands, its second note from the top an octave lower, close to the chord before."
        }
    }
}

extension LeadWay {
    var task: String {
        switch self {
        case .bass: "Left hand: only the note that each symbol names."
        case .position: "Left hand: each chord from its root up. A 9, 11 or 13 in the symbol may be left out."
        case .roots: "Right hand the tune, left hand only the note that each symbol names."
        case .left: "Right hand the tune, left hand each chord, close to the one before. A 9, 11 or 13 in the symbol may be left out."
        case .shell: "Right hand the tune, left hand root and seventh, or root and third, as the small line under the symbol says, close to the chord before."
        case .rootless: "Right hand the tune, left hand each chord without its root, close to the one before: third, fifth, seventh and ninth. On a dominant chord such as G7 the 13 takes the place of the fifth, B E F A; before a minor chord whose root lies a fifth below they are ♭9 and ♭13, B E♭ F A♭. With sus, or a sign before its 5 or 9, a chord keeps its fifth; an 11 or 13 that the symbol names stands for it. Chords of three notes, ø and dim7 chords keep their root."
        case .under: "Right hand the tune with two notes of the chord under it, third and seventh where it has a seventh; left hand the bass note."
        case .block: "Left hand the root, right hand the chord, close to the one before. A 9, 11 or 13 in the symbol belongs to it."
        case .guide: "Left hand the root, right hand third and seventh, close to the ones before. A chord of three notes has its fifth in place of the seventh, C6 its sixth."
        case .spread: "Left hand third and seventh, right hand ninth and fifth, close to the chord before. On a dominant chord such as G7 the 13 takes the place of the fifth; before a minor chord whose root lies a fifth below they are ♭9 and ♭13. An 11 or 13 that the symbol names stands for the fifth. ø and dim7 chords have their root in place of the ninth; chords of three notes have root and fifth in the left hand, third and root in the right."
        case .stride: "Right hand the tune, left hand the bass note on the strong beats and the chord on the others."
        case .walking: "Right hand the tune, left hand the written bass line, in even steps."
        case .fills: "Where the tune pauses, the right hand fills in with the written notes of the chord. Left hand each chord, close to the one before. A 9, 11 or 13 in the symbol may be left out."
        }
    }
}

extension SoloWay {
    var task: String {
        switch self {
        case .tones: "Play a line from the notes of the current chord."
        case .scale: "Play a line from the scale that goes with each chord."
        case .guide: "Begin each new chord with its third or seventh, a chord of three notes with its third."
        case .fours: "The app plays four bars; answer with four of your own."
        case .motif: "Take a short motif through the chords."
        case .few: "Only two notes, the fifth of the key and the one above it, G and A in C major; in minor the one below it, G and F in C minor: make the line interesting by its rhythm."
        case .altered: "Over each chord that leads home, play the altered scale: ♭9, ♯9, ♯11 and ♭13."
        }
    }
}

extension Quiz.Kind {
    /// Its answers are chords, or some of them.
    var hasChords: Bool { [.chord, .progression, .numeral, .cadence, .tones, .figures, .tune, .made, .leads].contains(self) }

    var task: String {
        switch self {
        case .side: "Two notes: is the second one higher, lower or the same?"
        case .voices: "Play both lines that you hear, note by note."
        case .name: "Play the key with this name, in any octave."
        case .staff: "Play the written note in its octave."
        case .interval: "Play the two notes you hear."
        case .degree: "The chords give the key: play the note after them."
        case .mode: "Play the scale you hear, from its lowest note up to the octave."
        case .chord: "Play the chord you hear, with the same note at the bottom."
        case .melody: "Play the phrase you hear."
        case .bass: "Play the lowest notes of the progression, one after the other."
        case .progression: "Play the chords of the progression, in any position."
        case .signature: "Play the tonic of the signature, or the sharps or flats of a key in order, then its tonic."
        case .above: "Play the note this far above or below the written one."
        case .place: "Play the note at this place in the key."
        case .numeral: "Play the chord at this place in the key. With figures behind the numeral, as in V6, its lowest note counts, too; the lowest note of It+6, Fr+6 and Ger+6 is ♭6. Of all others any position is right."
        case .scale: "Play the scale from its tonic up to the octave."
        case .cadence: "Play the chords one after the other, in any position."
        case .tones: "Play the notes or the chord asked for, in any position."
        case .figures: "Play the chord that the figures ask for over the bass note."
        case .tune: "Play a chord that fits the notes of the tune, at each place that is marked."
        case .far: "Play the written note in its octave."
        case .clef: "Play the written note; the clef is not treble or bass."
        case .circle: "Play the tonic of the key asked for, in any octave. Some questions are answered by a tap."
        case .made: "A chord that is new: play its coloured notes together, with the same note at the bottom. Then say which chord it is, and later find it where nothing is coloured. Tap the answer, or play its key."
        case .leads: "The music stops after the coloured notes. Play the chord that comes next, in any position."
        case .home: "Play the tonic of the key that the passage is in."
        case .ending: "How does the phrase come to rest? Tap the answer, or play its key."
        case .foreign: "What does the coloured note do? Tap the answer, or play its key."
        case .moved: "Play the tonic of the key in which the passage ends."
        }
    }

    private static let signs = " The sharps and flats at the clef hold for every note with that letter, in every octave."
    var help: String {
        switch self {
        case .side: "The first note is on the staff. Higher notes are to the right on the piano, lower ones to the left. Hum both notes: does your voice go up or down?"
        case .voices: "The first two notes are on the staff. Follow the lower line first, then the upper one. Some notes stay while the other line moves on: do not play them again."
        case .name: "The white keys are C D E F G A B, again and again. C is just left of each group of two black keys, F just left of each group of three. A sharp ♯ is the next key to the right, a flat ♭ the next one to the left."
        case .staff: "The treble clef curls round the line of G4, the G above middle C, which is C4. The two dots of the bass clef sit around the line of F3, the F below it. From there each line and each space is one white key further." + Self.signs
        case .interval: "The first note is on the staff. Hear how far away the second one is, sing it, and play both."
        case .mode: "Listen for the half steps: in a major scale between 3 and 4 and between 7 and 8. A low third makes it minor, a high fourth or a low second gives a mode its colour."
        case .degree: "The chords tell you which note is home. Hear how far the last note is from it: 1 is home, 5 the fifth note of the scale."
        case .chord: "The lowest note is on the staff. Find the chord above it: is it major, minor, or a seventh chord?"
        case .melody: "Listen to the whole phrase, then play it."
        case .bass, .progression: "The first chord is on the staff. Listen to the lowest notes first: they carry the progression."
        case .signature: "The last sharp is the note below the tonic of a major key; the last flat but one is the tonic itself, and a single flat is F major. No signs at all: C major. The minor key with the same signs is three half steps lower: A minor for C major. Sharps come as F C G D A E B, flats the other way round."
        case .above: "Count the letters first, including the written one: a sixth from D is B. Then add a sharp or flat if the half steps need it."
        case .place: "Count from the tonic in the major scale; ♭ and ♯ move the note by a half step. In minor the third, sixth and seventh notes are ♭3, ♭6 and ♭7; ♮ is the note of the major scale."
        case .numeral: "The numeral says which note of the key the chord is built on; small letters are minor chords, ° and ø diminished ones. Figures name the lowest note: 6 the third, 6/4 the fifth; of a chord with a seventh 6/5 the third, 4/3 the fifth, 4/2 the seventh. V7/ii is the V7 of the key of ii. ♭ and ♯ count from the major scale, in minor too: ♭VI in C minor is A♭. Many books write VI there, without the ♭."
        case .scale: "You know a mode by its place in the major scale: Dorian from the second note, Mixolydian from the fifth, and so on."
        case .cadence: "Perfect: V–I. Plagal: IV–I. Half: it stops on V, and any chord that leads there may come before it. Deceptive: V goes to vi instead of I. Neapolitan: ♭II before V. In minor the chords are V–i, iv–i, and V–♭VI. V may have its seventh. British books call a half cadence imperfect and a deceptive one interrupted; American ones call V–I authentic, and perfect only with both roots lowest and the tonic on top. Numerals, where there are any, name the chords. Any octave and any position will do."
        case .tones: "Guide tones are the third and the seventh. The relative key has the same signature. The substitute for V7 is a tritone away."
        case .figures: "The figures count from the bass note up: 6 is a chord in first inversion, 6 4 one in second, 7 one with a seventh. A sign without a number is for the third above the bass: in minor it makes the leading note."
        case .tune: "A chord is right if it has the longest note, and most of the others; notes on the beat count double. I, IV and V fit most tunes. The chords of the key count, the dominants that lead to them, and those of the major or minor key on the same tonic. A chord with a seventh may lack its fifth or have a ninth; I and IV may have a sixth. The chord that the tune has in its book is always right."
        case .far: "Count from the nearest octave that you know: from one ledger line to the next is a third." + Self.signs
        case .clef: "The alto and tenor clefs mark middle C, on the third and the fourth line; the soprano clef on the first." + Self.signs
        case .circle: "C is at the top. Each step clockwise is a fifth up and one sharp more, each step counterclockwise a fifth down and one flat more. Major keys stand outside, minor keys inside: both keys of a place have the same signature. The names show after your answer."
        case .made: "Find the lowest note first, then the others, each once. What does not fit into thirds over one root passes by and is left out."
        case .leads: "Look for the leading note, a half step under its goal: it goes up, and the seventh of the chord goes down. What they reach belongs to the next chord. After V and V7 vi is right, too, in minor ♭VI. The chord may have its seventh."
        case .home: "Look at the signature, at the signs in the bars, and at the last chord. A major key and a minor one share each signature."
        case .ending: "Look at the last two chords and at the lowest notes: V to I closes, V alone leaves it open. The note on top is the highest one at the moment when I comes. British books call every V–I perfect, a half cadence imperfect and a deceptive one interrupted."
        case .foreign: "Look at the note before and the note after: steps or a leap, the same direction or back?"
        case .moved: "The passage begins in the key that is named. Look for signs that are new, and for the last V that goes to its I."
        }
    }
}

extension Guide {
    /// What a training is for and how it goes on, for the page on which it is set up; of none, the automatic practice.
    static func about(_ subject: Subject?, _ settings: Settings) -> Guide {
        let share = "So hard that you get \(settings.practiceLow) to \(settings.practiceHigh)% right: easier after mistakes, harder when it goes well."
        let own = "Switch “Automatic” off to choose everything on this page."
        switch subject {
        case nil:
            return Guide("Automatic practice", "It finds your weakest areas and works on each for a while every day.", [
                "The first days": "Each training begins with a short check-up, from the easiest things up, until the first mistakes show where to begin. What you already know comes back on two later days, and then seldom.",
                "Every day": "Each training has one turn a day, on the area that needs it most. Then come the bars that you added yourself, all of them. All the time that is left goes to what never runs out: sight reading, transposing at sight, melodies by ear, improvisation, lead sheets. What a short day did not reach comes first the next day.",
                "How long": "As long as you like. Stop at any time: tomorrow it goes on where it matters most.",
                "Something else": "“Skip” leaves the exercise or the question that is open. “Too easy” takes it as known, and the next harder thing comes; “Too hard” brings back the easier one before it, and this one waits until that is known. Both change what comes on the next days, too, and “Undo” in the message takes a press back. “Next training” goes on to the next one. One that you leave in its first \(settings.practiceShort) minutes comes once more after all others. “Skip the check-up” leaves out only the check-up. “Not today” leaves out the whole training until tomorrow. In a break of sheet music, “Once more” begins the exercise anew.",
                "What is off": "With the gear on this page you turn trainings off."])
        case .keys:
            return Guide("Sight reading", "New music, played straight away and in time.", [
                "What it is good for": "Reading as you play: seeing groups of notes, looking ahead, and keeping going after a mistake.",
                "How hard": share,
                "What comes": "Short extracts from real pieces of many styles, in every key, and exercises with Bach’s harmony. “What to read” sets styles, composers and what the music has to contain.",
                "Free tempo": "There is no beat. Play it as you like, stop, begin again: nothing is wrong. Press Done, or the pedal, when you are ready to go on. It is for music that is too hard to read in time.",
                "By hand": own])
        case .rhythm:
            return Guide("Rhythm", "Written rhythms, first for one hand, then for both.", [
                "What it is good for": "Keeping the beat, dividing it evenly, and playing two rhythms at once.",
                "How hard": share + " You work on a weak rhythm until it is perfect.",
                "In which order": "What comes most often in the piano pieces that the app has comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then on simple notes (one note, five fingers, broken chords, a scale), then in real pieces, easy ones first. Where even the easiest are hard, the hand that has the rhythm begins alone and the app plays the other one; then both hands play.",
                "How it starts": start(.rhythm, settings),
                "By hand": own])
        case .technique:
            return Guide(Subject.technique.title, "Exercises for the hands, through all keys, perfect before they get faster.", [
                "What it is good for": "Even and controlled playing: scales, arpeggios, chords, octaves, leaps without looking, trills, loudness, voices and pedal.",
                "From your music": "A few bars of a page in a photo, of a piece, or written by hand become an exercise of their own: first each hand, then both, then every key. No piece is added.",
                "How it goes": climb(settings) + (settings.push.keys > 0 ? " Each day has one key, the one that waited longest." : " One key is worked at a time, then the next one."),
                "How fast": "The goal is even sixteenth notes at \(settings.technique.most / 4) beats a minute; slower for chords, octaves and leaps. That is the tempo of the highest exam levels; one key and one tempo at a time lead there.",
                "How it starts": start(.technique, settings),
                "By hand": own])
        case .harmony:
            return Guide("Progressions", "Chords one after the other, from symbols, in every key.", [
                "What it is good for": "Knowing the progressions of songs, blues and jazz, and finding the shortest way from one chord to the next.",
                "How hard": share,
                "From easy to hard": "One chord, two chords, then whole progressions. First only the root, then the chord from its root up, then chords near each other, and chords without their root.",
                "How it starts": settings.harmony.isFree ? "At once, without a beat: each chord waits until you have found its keys. With “Free tempo” off, behind the gear on this page, progressions come with the metronome." : start(.harmony, settings),
                "By hand": own])
        case .leads:
            return Guide("Lead sheets", "Just a tune with chord symbols: you make up the rest.", [
                "What it is good for": "Playing songs and jazz standards from a songbook, alone or with a singer.",
                "How hard": share,
                "From easy to hard": "Bass notes under a tune that the app plays, whole chords under it, then tune and chords together, and finally bass and chord in turn and a walking bass.",
                "By hand": own])
        case .transposing:
            return Guide("Transposing at sight", "Music played in another key than the one that is written, at first sight except for the first tunes.", [
                "What it is good for": "Playing for a singer who wants a song higher or lower, playing from the part of a clarinet or a horn, and hearing a key as places around a home note.",
                "How hard": share,
                "By interval and finger": byFingers,
                "By place in the key": byPlaces,
                "A half step by the same letters": byLetters,
                "A third by another clef": byClef,
                "From easy to hard": stepsUp,
                "Beside Sight reading": "“Transpose at sight” there asks the same of the music of that training. Neither changes how hard the other one is.",
                "By hand": own])
        case .solo:
            return Guide("Improvisation", "Making up a line while the chords go by.", [
                "What it is good for": "Playing without notes. You learn it like a language: first copy, then speak.",
                "How hard": share,
                "From easy to hard": "Two notes, the notes of each chord, its scale, the notes that lead from chord to chord, four bars in turn, a short idea that changes, and the altered scales.",
                "By hand": own])
        case .passages:
            return Guide(Subject.passages.title, "Your own music, and the bars in it that went wrong.", [
                "What it is good for": "Turning a hard spot in a piece into an exercise: each hand, both, in every key, by heart.",
                "Where pieces come from": "A photo or a scan of the page, a file, notes that you write or play, chords that you play, and the app's own scores. You can correct everything before you save it.",
                "How it goes": climb(settings),
                "How it starts": start(.passages, settings),
                "From sight reading": "A bar in which you left out notes twice in free tempo comes here by itself."])
        case .byEar:
            return Guide(Subject.byEar.title, "You hear music and find it on the keys, without notes.", [
                "What it is good for": "Hearing how far apart two notes are, and which place in the key a note has. That helps you to play tunes that you know, to improvise, and to hear your own wrong notes.",
                "How hard": share,
                "By hand": own])
        case .notes, .chords, .theory:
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
            guard !$0, shown != nil else { return }   // no fault: without it that it is closed is said twice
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
                Text(guide.task).font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.87)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
