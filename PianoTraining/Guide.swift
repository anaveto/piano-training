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

    private static let symbols = "The letter is the root: Dm7 is built on D. Nothing after it, or M: a major chord, 1 3 5. m: a minor chord. 7: add the seventh, a whole step below the octave. maj7: add the seventh a half step below the octave. dim, ø and m7♭5: a low third and a low fifth. A letter after a slash, as in C/E, is the bass note."
    private static let further = " m is also written −, mi or min, maj7 Δ, M7 or ma7, 7 dom7, dim °, ø m7♭5. In m(maj7) the m is for the third, the maj7 for the seventh. 5 or (no3): root and fifth alone. 6: add the sixth. sus4 or sus2: the fourth or the second instead of the third; sus alone is sus4. aug or +: a high fifth. 9, 11 and 13: with the seventh, and with the notes above the octave: 9 is the second, 11 the fourth, 13 the sixth. ♭ or ♯ before a number, or − or +: that note a half step lower or higher. add9, add2 or 2: the ninth without a seventh; add11 or add4: the eleventh. 6/9 or 69: sixth and ninth. alt: fifth and ninth each lowered or raised."
    private static let colours = "Green is right, yellow not quite, red wrong or missing. The sign beside a note says why: early, late, short, long, or the key you played instead. Tap it to read it in words. Notes held by the pedal count for as long as they sound."
    private static let freely = "What you played right turns green, and nothing is wrong. Notes that you leave out stay black."
    private static let swing = "Of two eighths, or of two sixteenths where it says 16ths, play the first one longer: about 2 : 1 at slow tempos, closer to even at fast ones."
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
    private static let climb = "You work on it until it is done for the day. Perfect, it gets faster, in large steps until the first mistake. After a mistake you play it without a beat some times, so that your hands learn it right. Then it goes on from a slower tempo in smaller steps. At the fastest tempo below the mistake, at \(Climb.fastest) beats a minute, or when it had its time, it rests until tomorrow. Only a real piece goes on to a faster tempo of its own. A little every day: over days and weeks the tempo grows by itself."

    /// Ways to transpose.
    private static let byFingers = "Put your hand on its new place with the same fingers. Then go as the line goes: a step up on the page is a step up in the other key, a leap of a fifth a leap of a fifth."
    private static let byPlaces = "Read each chord and note by its place in the key: 1 is home, 5 the fifth note, V the chord on it. Then play the same place in the other key."
    private static let byLetters = "The letters stay and only the signature changes: a page in D is played in D♭ as if it had five flats in place of its two sharps. A sign before a note moves it by a half step from there."
    private static let byClef = "A third by another clef: the treble staff read as if it were the bass staff, only two octaves up, gives a third up. The bass staff read as if it were the treble staff, two octaves down, gives a third down. The signs are those of the key that is played."
    private static let stepsUp = "First a tune that you know, under five fingers, then new ones; one line; a tune over the notes I and V, then over the chords I, ii, IV and V; a line in each hand; tunes over chords, then with the chords that you found for them in “Harmonising tunes”; lead sheets; hymns; accompaniments; parts for wind instruments. In each of them first a whole step away, then thirds, then a half step, and first the keys that most music is in."

    /// The styles in their order.
    private static let order = "Chords held; the ballad; rock and pop; sixteenths, and three beats in a bar; chords between the beats; swing and blues; gospel, soul and funk; Latin."

    /// What the app plays in a style.
    private static func band(_ style: Style, _ hasBass: Bool, _ settings: Settings, _ facts: Facts, tune: Bool) -> String? {
        guard !facts.waits else { return nil }
        let all = [tune ? "the tune" : nil, hasBass && !style.hasBass ? "the bass" : nil, settings.harmony.drums && !style.drums.isEmpty ? "the drums" : nil].compactMap { $0 }
        let own = all.isEmpty ? "Only the metronome." : (all.count < 3 ? all.joined(separator: " and ") : all.dropLast().joined(separator: ", ") + " and " + all.last!) + "."
        return own.prefix(1).uppercased() + own.dropFirst() + (style.hasBass ? "" : " If you like, play bass notes with the left hand, below C3: they do not count.")
    }

    private static func counts(_ style: Style, _ octave: String) -> String {
        (style.voicing == .guide ? "Third and seventh of each chord" : "All notes of each chord") + "\(octave), and the bass note, in the rhythm of the style. The same chord at another moment is wrong. " + (style.isDry ? "The notes with a dot are short: let go at once. " : "How long you hold them does not count, so you may use the pedal. ") + colours
    }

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
        /// Of Improvisation: what is done with the idea.
        var step = SoloStep.own
        /// There is no beat, and the player says when it is over. It gets faster after each perfect time. A piece that was opened to be played.
        var waits = false, pushes = false, isPiece = false
        /// It is only read, and not graded.
        var isPractice = false
        /// It is asked in a check-up, or the answer stands there: then its name and what is said of it give nothing away.
        var isCheckUp = false, isOpen = false, asked: MusicKey?
        /// Of a rhythm: its keys count, too. The loudness that is asked for. Another key than the written one.
        var hasKeys = false, loudness: String?, key: String?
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
        let kept: Set = ["Practice round", "On the page", "What to play", "What the app plays", "What counts", "What costs nothing", "The strong beats", "1. Listen", "2. Copy", "3. Your own", "Trading fours", "1. Find", "2. Tell"]
        own.rows = own.rows.filter { kept.contains($0.head) || subject == .notes && Quiz.kind(item) == nil && $0.head == "What to do" }
        if subject == .chords { own.rows.append(Row(head: "What counts", text: "All notes of the chord, in one hand or both, in any position.")) }
        own.rows.append(Row(head: "In a check-up", text: "Nothing is explained yet: what you do not know is explained when you work on it."))
        return own
    }

    @MainActor private static func whole(_ subject: Subject, _ item: String, _ settings: Settings, _ facts: Facts) -> Guide? {
        let parts = item.split(separator: ":").map(String.init), pattern = facts.under.map { "left hand as in \($0), on the notes of each chord." }
        let later = settings.scoresBars ? " The right notes of a bar appear when the next one begins." : " Each note appears when its time is over.", loudness = facts.loudness.map { ", " + $0 } ?? ""
        func octave(_ isExact: Bool) -> String { facts.shown == .notes ? ", in the written octave" : isExact ? ", in the right octave" : ", in any octave" }
        /// Of chords that come close to one another the octave is told by the one before.
        func place(_ isExact: Bool, _ isNear: Bool) -> String { isNear && !isExact && facts.shown != .notes && facts.under == nil ? ", each chord in the position nearest to the one before, the first one in any octave" : octave(isExact) }
        func doubled(_ isExact: Bool) -> String { facts.shown == .notes || isExact ? "" : Self.doubled }
        switch subject {
        case .harmony:
            guard let (progression, voicing) = Harmony.split(item) else { return nil }
            if let style = Harmony.style(item) {
                return Guide("Progressions: \(style.name)", style.task, [
                    "On the page": facts.shown == .notes ? "The notes, with the chord symbols above them." : (facts.shown == .symbols ? "Chord symbols" : settings.harmony.numbers ? "The chords as numbers" : "The chords as Roman numerals") + " over empty bars. The beginning is written out, to show the rhythm. It goes on like that." + later,
                    "The rhythm": style.task + " Count along: \(style.counted).",
                    "What the app plays": band(style, settings.playsBass, settings, facts, tune: false),
                    "Chord symbols": symbols,
                    "“Swing” over the music": style.isSwung ? swing : nil,
                    "What counts": counts(style, octave(settings.exact)),
                    "What helps": "Say the rhythm aloud, then clap it. Then play it on one chord until your hands do it by themselves.",
                    "From easy to hard": order + " Most styles come on one chord first, then on progressions that their songs are made of, then in songs that go well with them, in Lead sheets."])
            }
            let plays = settings.playsBass && voicing.needsBass && !facts.waits, way = switch facts.pattern {
            case .held: ""
            case .quarters: " On every beat."
            case .charleston: " Each twice: on the first beat, and half a beat before the third."
            case .broken: " One note after the other."
            }
            // Where the bass moves by itself, the left hand has another note than the root.
            let own = progression.chords.allSatisfy { $0.bass == nil } ? voicing.task : voicing == .root ? "Left hand: only the lowest note, B for G/B." : "Left hand the lowest note, B for G/B, right hand the whole chord, close to the one before."
            let task = (pattern.map { "Right hand the chord, \($0)" } ?? own) + way, seeks = facts.waits && !facts.isPractice
            let page = facts.shown == .notes ? "The notes, with the chord symbols above them." : (facts.shown == .symbols ? "Chord symbols" : settings.harmony.numbers ? "The chords as numbers" : "The chords as Roman numerals") + " over empty bars. \(voicing == .root ? "The first note" : "Only the first chord") is written out, to show where to begin." + later
            return Guide("Progressions", task + (plays ? " The app plays the root." : "") + (seeks ? " No beat: take the time you need." : ""), [
                "On the page": page,
                "What to play": "One chord for each symbol" + (facts.pattern == .held && facts.under == nil ? seeks ? ", as slowly as you like. " : ", on the beat, held until the next one. " : ". ") + task,
                "What the app plays": plays ? "The root of each chord, low and at the beginning of the bar, because your hands leave it out or may have another note at the bottom. You do not play it." : facts.waits ? nil : "Only the metronome.",
                "Chord symbols": symbols,
                "\(progression.title)": settings.harmony.numbers ? (facts.shown == .numerals ? "The numbers are" : "The small signs under the symbols are") + " the places of the chords in the key: \(progression.isMinor ? "in minor 6- is the home chord and 3 the one a fifth above it" : "1 is the chord on the first note of the key, 5 the one on the fifth"). A dash is a minor chord, ° a diminished one.\(progression.chords.contains { $0.bass != nil } ? " After the slash stands the lowest note, by its place in the key: 1/3 is the chord on 1 over the third note." : "") You play the same progression in every key."
                    : (facts.shown == .numerals ? "The numerals are" : "The small signs under the symbols are") + " the places of the chords in the key: \(progression.isMinor ? "i is the chord on the first note of the key, V the one on the fifth" : "I is the chord on the first note of the key, V the one on the fifth"). Small letters are minor chords, ° and ø diminished ones.\(progression.chords.contains { $0.bass != nil } ? " /3, /5 and /7 name the lowest note of the chord: V/3 is the V chord over its third." : "") You play the same progression in every key.",
                "What counts": seeks ? "The right keys\(place(settings.exact, !voicing.near.isEmpty)); not when they come, nor how long you hold them.\(voicing == .root ? "" : doubled(settings.exact)) A wrong key turns red and shows the notes of its chord, and you go on looking. The result is the share of the chords that you found without a wrong key."
                    : "The right keys\(place(settings.exact, !voicing.near.isEmpty)), on the beat, and held for their full length.\(voicing == .root ? "" : doubled(settings.exact)) " + colours,
                "How it goes on": seeks ? "There is no count-off and no metronome. The last chord found, the next progression comes. With less than \(settings.practiceLow)% right the same one comes once more, \(settings.tries) times in all on one day." : nil,
                "From easy to hard": "One chord, two chords, then progressions from songs, blues and jazz. First only the root, then the chord from its root up, the chord closest to the one before, chords without their root, and finally a triad of another root over third and seventh."])
        case .leads:
            if let style = Leads.style(item) {
                return Guide("Lead sheets: \(style.name)", style.task, [
                    "On the page": "The chord symbols" + (facts.shown == .notes ? " and the notes." : " over empty bars. The beginning is written out, to show the rhythm. It goes on like that." + later) + (settings.leads.tune ? " The tune is not there: the app plays it." : ""),
                    "The rhythm": style.task + " Where a chord begins in the middle of a bar, the same rhythm goes on with the new chord.",
                    "What the app plays": band(style, settings.playsBass, settings, facts, tune: settings.leads.tune),
                    "Chord symbols": symbols + further,
                    "“Swing” over the music": style.isSwung ? swing : nil,
                    "What counts": counts(style, octave(settings.exact)),
                    "From easy to hard": order + " In the end you choose the style yourself."])
            }
            guard let way = LeadWay(rawValue: parts[0]) else { return nil }
            if way == .chart {
                return Guide("Lead sheets: number chart", way.task + (settings.leads.tune ? " The app plays the tune." : ""), [
                    "What a number chart is": "Bands in Nashville write songs like this. Each number is a chord, by its place in the key: 1 is the chord on the first note of the key, 5 the one on the fifth. So one page is good for every key.",
                    "On the page": "The whole song, four bars to a line, one number for each bar. Two numbers with a line under them share a bar; where they do not share it evenly, the strokes over each number are its beats, in 2/2 its quarters. The key stands above it until the music begins: remember it.",
                    "What the signs mean": "A dash is a minor chord: 6-. ° is a diminished one. 5⁷ is a seventh chord on 5. 5/7 is the chord 5 with the note 7 at the bottom. In minor the home chord is 6- here; some write 1-. What stands after a number means the same as in a chord symbol.",
                    "What to play": way.task + " Hold it until the next number.",
                    "What the app plays": facts.waits ? nil : settings.leads.tune ? "The tune." : "Only the metronome.",
                    "What counts": "The right keys\(octave(settings.exact)), on the beat. A bar gets green when all its notes were right, yellow when some were, red when most were not. Then the chords are named under the numbers.",
                    "What helps": "Before you begin, play 1, 4, 5 and 6- of the key once: they come most."])
            }
            if way.group == .styles {
                let known = Style.Kind.heard(in: .four).map { $0 == .pop ? "Pop with chords held or on every beat" : $0.rawValue }.joined(separator: ", ")
                let drums = settings.harmony.drums ? "The tune and the drums. They begin two bars before you: they show the tempo and the style. A ballad comes without drums here: ticks show its tempo." : "The tune. You switched the drums off: two empty bars come before it."
                return Guide("Lead sheets: \(way == .named ? "one song, three styles" : "your own style")", way.task, [
                    "On the page": "The tune with its chord symbols. No rhythm is written for you.",
                    "What to play": way.task + (way == .named ? " Keep the style until the drums stop. After that comes the same music in another style." : ""),
                    "What the app plays": facts.waits ? nil : way == .named ? drums : "The tune.",
                    "Which styles come": way == .named ? "First those that you chose under “Styles” on the first page, then those that go well, then easy ones. Which song comes you can choose there, too, under “Tunes”." : nil,
                    "The styles that the app knows": known + ". In 3/4: Waltz and Ballad, in 6/8: Slow in six. A song in 2/4 is written in 4/4 here, one in 6/4 in 3/4, one in 12/8 in 6/8. You learned their rhythms in the steps before; some other common ones of each style are right, too.",
                    "Chord symbols": symbols + further,
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "What counts": "Two things. The rhythm: when you strike bass and chords is compared with the rhythms of the style, bar by bar; three quarters of the strokes in place are enough. And the chords: to each symbol its bass note, and the third or the seventh (of a sus chord the fourth or the second, of C6 the sixth), at any time before the next symbol. " + (way == .choice ? "The app marks the part of the song whose tune comes back: there your style changes, and each part keeps its own. Where no part comes back, the style changes in the middle. " : "") + colours,
                    "What is never wrong": "Every other note of the chord, its ninth, and over a seventh chord on the way home its thirteenth; in the last beat before a new symbol also a step to its bass note.",
                    "What helps": way == .named ? "Listen to the two bars of drums. Where are bass drum and snare drum? In country, waltz, funk, bossa and samba the left hand goes with the bass drum." : "Look at the tempo and at the words of the title: a slow song can be a ballad or gospel, a fast one country or samba. There is no wrong choice."])
            }
            let voicing = way.voicing, tune = way.group == .accompany && settings.leads.tune, bass = settings.playsBass && voicing?.needsBass == true && way != .left
            let plays = tune || bass ? "The app plays the " + (tune ? bass ? "tune and the bass." : "tune." : "bass.") : nil
            let task = pattern.map { "Right hand the tune, \($0)" } ?? [way.task, plays].compactMap { $0 }.joined(separator: " ")
            if way.group == .yours {
                let shown = settings.scoresBars ? "One way to play a chord comes up when its time is over and the next bar begins" : "One way to play a chord comes up when it was played or its time is over"
                return Guide("Lead sheets", task, [
                    "What a lead sheet is": "A tune with chord symbols above it, and no more: that is how songs stand in a songbook. What the left hand does with them is up to you.",
                    "On the page": (way == .heart ? "The tune with its chord symbols. Each time that it goes well, more notes and symbols are hidden, in the end all of them. Each one appears when you have played it or its time is over." : "The tune with its chord symbols" + (way == .whole ? ", from the first bar to the last." : ".")) + " \(shown): it is an example, any other way is as good.",
                    "What to play": task,
                    "What the app plays": "Only the metronome.",
                    "Chord symbols": symbols + further,
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "What counts": "The tune as it is written. To each symbol two things, at any time before the next symbol, together or one after the other: its bass note, lower than all else that is struck with it or before it; and the third or the seventh, in any octave below the tune. The bass note is the root, or the note behind the stroke. Instead of the third a sus chord has the fourth or the second, and instead of the seventh a sixth chord has the sixth. A note that is held on from the chord before counts as well.",
                    "What is never wrong": "Every other note of the chord, its ninth, and over a seventh chord on the way home its thirteenth; in the last beat before a new symbol also a step to its bass note. How often, how long and in what pattern the left hand plays is free.",
                    "Patterns to begin with": "Bass note and chord together. Or the bass note on the first beat, the third and the seventh on the next. Then bass, fifth and third one after the other, over and over.",
                    "From easy to hard": "Eight bars of easy tunes, as soon as “Tune and chords” goes well in the same key; then whole tunes; then the same tunes from memory. The tunes get harder, too. The colours: " + colours.prefix(1).lowercased() + colours.dropFirst()])
            }
            return Guide("Lead sheets", task, [
                "What a lead sheet is": "Just a tune with chord symbols above it. In sight reading every note is written; here you make the chords from the symbols.",
                "On the page": (way.group == .accompany ? "The chord symbols\(facts.shown == .notes ? " and the notes" : " over empty bars")" + (tune ? ": the app plays the tune." : ".") : "The tune, with the chord symbols above it.") + (facts.shown == .notes ? " The chords are written out." : " Only the first chord is written out, to show where to begin." + later) + (way == .walking ? " The bass line is written." : way == .fills ? " The fills are written out." : ""),
                "What to play": task,
                "What the app plays": tune ? "The tune" + (bass ? ", and the bass note of each chord." : ".") : bass ? "The bass note of each chord." : "Only the metronome.",
                "Chord symbols": symbols + further + ([.position, .left, .shell].contains(way) ? " Leave that bass note out here: a bass player would play it." : ""),
                "“Swing” over the music": facts.isSwung ? swing + " To play a tune without it: Tunes, on the page of Lead sheets." : nil,
                "Even or swung": facts.isEither ? either + " To be asked for swing: Tunes, on the page of Lead sheets." : nil,
                "What counts": "The right keys, those of the chords\(place(settings.exact, way == .fills || voicing?.near.isEmpty == false).dropFirst()), on the beat, and held until the next chord.\([.bass, .roots].contains(way) ? "" : doubled(settings.exact)) " + colours,
                "How it goes on": stays(settings),
                "From easy to hard": "Bass notes under a tune that the app plays; whole chords under it; the tune with bass notes, with chords, with shells; more notes under the tune; chords without their root; finally bass and chord in turn, a walking bass, and fills in the gaps of the tune. Once tune and chords go well, the left hand is free: you see only the tune and the symbols, first for eight bars, then for whole tunes, then you play from memory. The tunes get harder, too."])
        case .transposing:
            guard let step = settings.transposing.step(item) else { return nil }
            let key = facts.key, isLead = step.kind == .leads, way = step.keepsLetters ? Self.byLetters : step.kind == .five ? Self.byFingers : [.line, .lines, .parts].contains(step.kind) ? Self.byFingers + " " + Self.byClef : Self.byPlaces
            return Guide("Transposing at sight", key.map { "Play it in \($0), not in the key that is written." } ?? "First the tune as it is written. After it the same one comes in another key.", [
                "On the page": (step.isKnown ? "A tune for one hand that you have played before, or one that comes as it is written first." : step.way == .roots ? "A tune over the notes I and V, all written out." : step.kind.name + ". " + step.kind.details) + (isLead ? " Of the chords only the first one is written out, for the place to begin. The symbols are written in the key of the page, too." + later : ""),
                "What to play": "Every note as far up or down as the line above the music says. The page stays in its own key.",
                "What the app plays": isLead && !facts.waits && settings.playsBass && settings.transposing.chords.voicing?.needsBass == true && settings.transposing.chords != .left ? "The bass note of each chord, in the key that is played." : nil,
                "A way to do it": way,
                "What counts": facts.waits ? freely + " The octave is the one that the distance gives\(isLead && !settings.exact ? "; the chords may lie in any octave" : "")." : "The right keys\(key.map { " of \($0)" } ?? ""), in the octave that the distance gives\(isLead && !settings.exact ? ", those of the chords in any octave" : ""), on the beat, and held as long as they are written. " + colours + " A wrong key is drawn where it would stand on this page; the name beside it is that of the key that was played.",
                "How it goes on": (facts.waits ? "" : stays(settings)) + (settings.autoTransposing ? (facts.waits ? "Each time with other music. " : " ") + "What goes well gets \(facts.waits || settings.transposing.fixed > 0 ? "" : "faster and ")harder; what was right \(settings.transposingRule.known) times\(settings.transposingRule.nextDay ? ", the last time on another day," : "") is known, and the next step comes in." : facts.waits ? steady : ""),
                "From easy to hard": Self.stepsUp])
        case .rhythm:
            guard let (skill, ratio, way) = Rhythm.split(item) else { return nil }
            let keys = facts.hasKeys ? "with the written notes." : "on any key.", split = "\(keyNames[settings.rhythm.split % 12])\(settings.rhythm.split / 12 - 1)"
            let isReal = way == Rhythm.piece
            let task = isReal ? "\(ratio.map { "\($0.right) notes in the right hand against \($0.left) in the left" } ?? skill!.name) in a real piece: play what is written, in time." : ratio.map { "Both hands at once: \($0.right) even notes in the right hand against \($0.left) in the left\(facts.hasKeys ? ", with the written notes" : "")." }
                ?? (!settings.autoRhythm && settings.rhythm.kind == .echo ? "Listen, then play the same rhythm, " : way == 1 ? "Play the written rhythm with one hand, " : [2, Rhythm.notes].contains(way) ? "One hand plays the rhythm, the other the beat, " : "Each hand plays its own rhythm, ") + keys
            return Guide("Rhythm: \(skill?.name ?? ratio?.name ?? "")", task, [
                "On the page": "The upper staff is for the right hand, the lower one for the left. " + (isReal ? "Bars from a real piece that have this rhythm, different ones each time. " + (settings.autoRhythm ? "As they go well, the bars around the rhythm get harder." : "“How hard” sets how hard they are; at first as hard as Automatic has come.") + " If only one hand plays, the app plays the other one." : facts.hasKeys ? "The keys count, too." : "You can play any key: from \(split) up it counts as the right hand."),
                "The tempo": skill?.group != .tempo ? nil : "It changes evenly from the word above the staves. rit., ritardando: gradually slower. accel., accelerando: gradually faster. The number is the tempo it leads to; a tempo: straight back to the first tempo. "
                    + (skill!.id == "alone" ? "While it changes, the metronome ticks only on the first beat of each bar: you keep the rest." : "The metronome follows."),
                "The metronome": settings.divides && !facts.waits ? "Below \(settings.divideBelow) beats a minute it also ticks between the beats, lighter and higher, dividing them as the rhythm does." : nil,
                "What counts": "When you press each key, against the beat, and how long you hold it. " + (settings.rhythm.judgesEvenness ? "Each note is also compared with those around it. " : "") + colours,
                "Accents": skill?.name.lowercased().contains("accents") == true ? "A note with the sign > is louder than the others. After the exercise you read how many were." + (settings.options.dynamics == .counted ? " One that was not is a mistake." : "") : nil,
                "How it goes on": facts.pushes ? climb + (settings.autoRhythm && !Rhythm.steps(item).isEmpty ? " A new rhythm goes through the bar: on beat 1, on the other beats, on two, all through the bar, then mixed with others. The next step comes when this one was perfect at the full tempo." : "") : isReal && !facts.isCheckUp ? stays(settings) : !settings.autoRhythm && settings.rhythm.kind == .echo ? stays(settings, isHeard: true) : steady,
                "In which order": "What music has most often comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then on simple notes (one note, five fingers, broken chords, a scale), then in real pieces, easy ones first."])
        case .technique:
            guard let drill = Drill.split(item).flatMap({ Drill($0.group) }) else { return nil }
            if facts.isPiece {
                return Guide("\(Subject.technique.title): in a real piece", facts.waits ? "No beat: the music waits until each note is right." : "Play what is written, in time. Keep going if you make mistakes.", [
                    "What it is for": "The bars have \(Figures.isOwn(item) ? "the pattern of the exercise" : "a pattern like that of the exercise"): \(drill.name.lowercased()). Look for it before you begin.",
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "What counts": facts.waits ? "Right notes. " + colours : "The right keys, on the beat, held as long as written; not as strict as an exercise. " + colours,
                    "How it goes on": "Other bars each time. When they go well, the next ones with this pattern are harder."])
            }
            let page: String? = settings.autoTechnique || settings.technique.page == .notes ? nil
                : "The exercise named above the staves. Its notes are hidden and appear bar by bar once you have played them" + (settings.technique.page == .nothing ? "; the next key comes by itself, in the chosen order." : ".")
            return Guide("\(Subject.technique.title): \(drill.family.rawValue)", (facts.waits ? "No beat\(loudness): play it as often as you like, then press Done." : "Play it perfectly: every note right, even, on the beat\(loudness).") + (drill.form == .heldOctaves ? " Stop when your hand tires." : ""), [
                "What to play": page ?? (drill.form == .reach ? drill.leap.kind.isFind ? "Each written note or chord, with your hands off the keys before it." : "The written notes: from one position to another and back, the same two for four bars." : drill.form.hasFingers ? "The written notes, with the written fingering." : "The written notes."),
                "Where to look": drill.form == .reach ? "At the notes, not at your hands. Feel for the groups of two and three black keys; the corner of your eye sees the rest. Move to the next place at once and be there before the beat." : nil,
                "How loud": facts.loudness == nil ? nil : "As the signs between the staves say: pp very soft, p soft, mp and mf in between, f loud, ff very loud. crescendo: gradually louder. diminuendo: gradually softer.",
                "\(drill.form.rawValue)": drill.help,
                "What counts": facts.waits ? freely : "Right notes, played evenly: each is compared with its neighbours, in time and in loudness, the way you hear it. " + (drill.form == .reach ? "How long you hold a note does not count: your hand needs the time. " : "") + colours,
                "How it goes on": facts.waits ? nil : facts.pushes ? climb + (settings.push.keys > 0 ? " Each day has one key, the one that waited longest." : " One key is worked at a time, then the next one.") : steady,
                "How fast": "The goal is even sixteenth notes, four to a beat, at \(settings.technique.most / 4) beats a minute; less for chords, octaves and leaps. It gets faster than that only if you set the tempo yourself."])
        case .passages:
            if facts.isPiece {
                return Guide(Subject.passages.title, facts.waits ? "No beat: play it as often as you like, then press Done." : "Play the bars perfectly: every note right, even, on the beat.", [
                    "“Swing” over the music": facts.isSwung ? swing : nil,
                    "Even or swung": facts.isEither ? either : nil,
                    "What counts": facts.waits ? freely + " The result names the bars in which you left out notes." : "Right notes, on the beat and even. " + colours,
                    "How it goes on": facts.waits ? nil : facts.pushes ? climb : steady])
            }
            return Guide(Subject.passages.title, facts.waits ? "No beat: play it as often as you like, then press Done." : item.hasSuffix(":heart") ? "Play it by heart: the notes disappear, more of them each time." : item.hasSuffix(":in") ? "Play the passage with the bars around it." : "Play the passage perfectly.", [
                "What it is": "Bars that went wrong, or that you chose: from Sight reading, from a score, from a photo.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "Even or swung": facts.isEither ? either : nil,
                "How it goes on": climb + " First each hand alone, then both, then one key after the other until it goes in all of them, finally by heart."])
        case .performing: return nil
        case .rapid:
            let own = settings.rapid, time = "\(own.answer.formatted()) seconds"
            return Guide(subject.title, "A note sounds for a moment. Play it at once.", [
                "What to do": "Play what you hear, without thinking about it. As soon as you lift the right keys, the next question sounds. At the beginning a C sounds and stands on the staff, so that you have something to go by.",
                "What counts": "The very notes that sounded, all of a chord down together, within \(time) after the sound. Only the first answer counts for your score.",
                "After a mistake": "You hear it once more and have another \(time). If that goes wrong, too, the answer stands on the staff and sounds, and you play it. There is no time limit for that.",
                "What comes": "First C4 to G4. What you know makes room for new notes: the other white keys, the black ones, more octaves, then two notes at once, three, and more.",
                "How hard": "So hard that you get \(settings.practiceLow) to \(settings.practiceHigh)% right: easier after mistakes, harder when it goes well.",
                "How long": "\(counted(own.minutes, "minute")). The button at the top begins another round."])
        case .keys:
            let own = settings.options
            return Guide("Sight reading", facts.waits ? "No beat: play it as often as you like, then press Done. Look ahead." : (facts.key.map { "Play it in \($0), not in the written key, in time." } ?? "Play what is written, in time.") + " Keep going if you make mistakes.", [
                "On the page": facts.waits ? "Harder music than in time. Bars in which you left out notes come back once." : "Music you have not seen before, so hard that you get 80 to 90% right. The easiest pieces are for one hand that stays in place: a finger for each of five notes. The upright bar shows where the music is.",
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "Even or swung": facts.isEither ? either : nil,
                "In another key": facts.key.map { "All notes move by the same distance: the piece sounds the same, only higher or lower. Think in \($0), and of the steps between the notes." },
                "What the app plays": facts.waits ? nil : own.sings ? "In songs, the singer's part." : own.accompanied ? "The other hand." : "Only the metronome.",
                "What counts": facts.waits ? freely : "The right keys, on the beat, held as long as written. " + colours,
                "How it goes on": facts.waits ? nil : stays(settings),
                "What helps": "While it counts, look at signature, metre and the hardest bar. Keep your eyes ahead of your hands."])
        case .others:
            guard let (step, stage) = OthersStep.split(item) else { return nil }
            let limit = Int((Double(step.limits[stage - 1]) * Double(settings.others.close) / 100).rounded()), own = settings.others
            let task = switch step {
            case .strict: "Stay exactly with the other part. It does not wait for you, and it does not hurry."
            case .goesOn: "Stop playing where the bars are grey, and come back in on time after them."
            case .entries: "Come in, or let the singer come in, at exactly the right time."
            case .changes: "Slow down and speed up with the singer where the page says so."
            case .free: "Go with the singer, who takes time without a sign on the page."
            case .balance: "Stay softer than the singer, and get softer and louder together."
            case .leads: "You give the tempo. The app follows you."
            case .turns: "Lead in your phrases, and follow in the others."
            case .band: "Play the chords with bass and drums."
            case .trouble: "Keep listening: the singer will make a mistake. Find each other again."
            }
            return Guide("\(Subject.others.title): \(step.name.lowercased())", task, [
                "On the page": step == .band ? "Your chords in notes, with their symbols above. In a chord with a seventh the third and the seventh are in the left hand, and the root is mostly left to the bass. A plain triad keeps its root."
                    : "Your part on two staves." + (own.voice && step != .leads ? " The staff above them is the singer’s, or what the violin has." : own.voice ? " In hymns the tune stands above them." : ""),
                "“Swing” over the music": facts.isSwung ? swing : nil,
                "What the app plays": step == .band ? "The tune, the bass and \(settings.harmony.drums ? "the drums" : "the metronome")." : "The other part: a singer’s line, a violin’s, or the part of the second player at the piano." + (step == .entries ? " Before some entries it plays your part, too, until you come in." : ""),
                "The breath": own.breath && [.entries, .changes, .free, .balance, .strict, .goesOn].contains(step) && !(step == .entries && stage == 3) ? "The circle beside the text fills in the beat before the singer comes in. A singer breathes in just before the first note: watch and listen for that when you play with people." : nil,
                "How to follow": [.changes, .free, .turns].contains(step) ? "Listen to the words’ length, not to a beat in your head. Before a long note ends you hear where the next one will be." + (step == .changes ? " How much the singer changes is the app’s choice; a real one does it otherwise each time. Where no “a tempo” follows, the old tempo comes back after two bars." : "") : nil,
                "How to lead": [.leads, .turns].contains(step) ? "Show the tempo in the notes before: slow down over several notes, not on one. Give an entry with a small breath of your own. The app follows, but it has a tempo of its own, as people do." : nil,
                "Getting back in": [.goesOn, .trouble].contains(step) ? "Do not repair what is gone. Keep counting, look at the next bar, and come in there with the bass or with one hand." : nil,
                "Pushes and stops": step == .band && stage == 2 ? "A push is a chord half a beat before the bar: it is tied over, and the bass drum comes with it. At a stop all play one short chord and are silent until the next bar." : nil,
                "Your own four bars": step == .band && stage == 3 ? "In the green bars only the bass and \(settings.harmony.drums ? "the drums go on. Two strokes, on the snare drum and on a low drum, come just before them, and just before you play chords again" : "the metronome go on"). Play what you like, and be back with the chords on the first beat after them." : nil,
                "What counts": step == .trouble ? "A bar after the singer’s mistake you are together again. Then most notes come in time." : "The distance between two notes that belong together: here \(limit) thousandths of a second or less, on average. Enough of your notes come in time. After a slip you are back in the next bar."
                    + (step == .balance ? " And your keys go down about as softly as the singer’s, or more softly, and softer still where the singer is soft." : step == .leads ? " And you do what the page asks: slow down by 8% or more, hold a note a third longer or more." : ""),
                "What costs nothing": "A wrong note, or one left out, as long as you go on.",
                "How it goes on": "Two good ones in a row, and the next step comes. Each step comes back later with less help and a smaller distance."
                    + (settings.autoOthers && own.fixed > 0 ? " Your tempo of \(own.fixed) quarter notes a minute stays. Where that is slower than the step has it by itself, the step does not count as known." : "")])
        case .spare:
            guard let step = SpareStep(rawValue: parts[0]) else { return nil }
            let own = settings.options
            let help = step.kind != nil ? "Only the notes that this step is about are grey. You may leave out black notes, too, except the tune, the bass and one note of each chord."
                : step == .stage ? "The page as it is printed. After each bar, the notes that you could have left out turn grey." : step.isOpen ? "The notes that you may leave out are grey until the first beat, and again after each bar." : "Black notes count. You may leave out the grey ones."
            let plays = step.sounds ? "The grey notes, and the metronome." : step == .singer && own.sings ? "The singer’s line." : own.accompanied && own.hands < 2 ? "The other hand." : "Only the metronome."
            let counts = facts.waits ? "The notes that must be there. There is no beat, and the page does not count for the next step. "
                : "Above all that the beat goes on. Then the notes that must be there, on time. How long you hold them does not count. "
            return Guide("Leaving notes out: \(step.name.prefix(1).lowercased() + step.name.dropFirst())", step.task(isAlone: facts.waits, sings: own.sings) + (facts.waits ? " No beat: play it as you like, then press Done." : " Keep going."), [
                "On the page": "Real piano music, harder than what you can read at sight. " + help,
                "The strong beats": "1 and 3 in 4/4, both beats in 6/8, 1 in 2/4 and 3/4.",
                "One note of each chord": [.first, .strong, .outer, .tune, .choir].contains(step) ? nil : "If bass and tune do not have it, play the third above the bass: it makes the chord major or minor. If there is none, play the seventh. Any octave is right. You may play a note of a broken chord early, on the beat.",
                "In another key": facts.key.map { "All notes move by the same distance: the piece sounds the same, only higher or lower. Think in \($0), and of the steps between the notes." },
                "What the app plays": facts.waits ? nil : plays,
                "What counts": counts + colours,
                "What costs nothing": "Leaving out a grey note, or playing it. Playing the bass or a note of the chord in another octave or with the other hand. Adding a note of the same chord.",
                "The wrong line": step.hasTune ? "The app takes the top line of the right hand for the tune. If the tune is somewhere else: stop, tap “The tune is another line”, then tap one of its notes. The app remembers it." : nil])
        case .notes where Quiz.kind(item) == nil:
            return Guide(Subject.notes.title, "Listen, then play the same notes.", [
                "What to do": "Listen. When the sign at the top says “Play”, find the note on the piano and play it in the same octave. Play together what sounds together. In bars of a piece most of the notes are enough, in any rhythm. Only your first answer counts, for the score at the top and for how soon the note comes again. The speaker button plays the question again." + unknown + (facts.isCheckUp ? "" : skip),
                "What helps": "Sing the note before you play it. New notes come one by one, among the ones you know.",
                "From easy to hard": "One note at a time, then two or more in a row, with the steps that tunes use most. Then pairs, notes and chords in one hand, both hands, and bars of real pieces. What is new sounds twice at first, and the first time its first note is shown."])
        case .chords:
            return Guide("Chord notation", "Play the chord that the symbol names, in any octave.", [
                "What to do": "All notes of the chord, in one hand or both, in any position. A note may be doubled in another octave: C E G C is C, as C E G is, and the symbol stays the same. Only a letter after a slash, as in C/E, asks for that bass note." + unknown + skip,
                "Chord symbols": symbols + further,
                "From easy to hard": "Major and minor chords first, then sevenths, then all others, the most frequent in music first.",
                "Level": "Of the tunes whose symbols you can read: in four of five of them you know at least nine symbols of ten."])
        case .notes, .byEar, .shift, .theory:
            guard let kind = Quiz.kind(item) else { return nil }
            let quiz = settings[quiz: subject], isExact = quiz.exact, isFree = quiz.isFree && kind.hasBeat && subject != .theory
            var own = Guide(kind.title, kind.task, [
                "What to do": kind.help + (kind == .melody && !isFree ? " After the count-off play it in the same beat, with its lengths and rests." : "") + (subject == .theory ? "" : " The sign at the top says when to listen and when to play.") + (kind.hasBeat ? "" : unknown) + skip,
                "What counts": isFree ? "Only the notes, \(isExact ? "in the right octave" : [.bass, .progression].contains(kind) ? "each in any octave" : "in any octave that you stay in")." + (kind == .progression && !isExact ? Self.doubled : "") + " A wrong key turns red, and you go on looking. What you found with the first key counts for your level."
                    : kind.hasBeat && subject != .byEar ? "Notes, lengths, tempo and rests, as strictly as in Sight reading, \(isExact ? "in the right octave" : [.bass, .progression].contains(kind) ? "each in any octave" : "in any octave that you stay in")." + (kind == .progression && !isExact ? Self.doubled : "") + " The first try counts."
                    : kind == .melody ? "Notes, lengths, tempo and rests, as strictly as in Sight reading, \(isExact ? "in the right octave" : "in any octave that you stay in"). Of the easiest phrases only the notes count, until one was right. The first try counts."
                    : kind == .side ? "Only the direction: any key above or below the first note, or the same key."
                    : kind.isWhole || kind.base == .hands ? Self.recalled(kind) + (subject == .shift ? " The first try counts." : " The first try counts. The speaker button plays the question again.")
                    : kind == .circle ? "The right keys, each in any octave."
                    : "The right notes" + ([.staff, .far, .clef].contains(kind) ? ", in the written octave." : isExact ? ", in the right octave." : ", in any octave." + (kind.hasChords ? Self.doubled : "")) + (subject == .shift ? " The first try counts." : subject != .theory ? " The first try counts. The speaker button plays the question again." : ""),
                "How it goes on": kind.hasBeat ? stays(settings, isHeard: true, isFree: isFree) : nil,
                "How often it sounds": kind.isShift && !kind.isWhole ? "Twice until you got it right once, then once. You can answer before the second time." : nil,
                "After a mistake": kind.isShift && !kind.isWhole && kind.base != .hands ? "Play it in the key you heard, then in the new one. That is help and does not count." : nil])
            // What the very item means, unless that would be the answer.
            if facts.isOpen || !Quiz.isAnswer(item), let text = Quiz.explained(item, besides: facts.isOpen ? nil : facts.asked) { own.rows.insert(Row(head: Quiz.name(item) ?? kind.title, text: text), at: 0) }
            return own
        case .mistakes:
            guard let (step, _) = Finding.split(item) else { return nil }
            let one = settings[act: .left], other = settings[act: .right], names = step.isPair ? ("the first one", "the second one") : ("Incorrect", "Correct")
            let task = step == .own ? "Something that you played yourself, as it sounded. Say what went wrong." : step.isPair ? "The same music twice, once with a mistake. Say which one is wrong" + (step.asksPlace ? step.asksKind ? ", where, and what it is." : ", and where." : ".")
                : step == .heart ? "First as it is written, then to be judged: is it the same? If not, say what is wrong." : "Is it as it is written? If not, say what is wrong."
            return Guide("\(Subject.mistakes.title): \(step.name.lowercased())", task, [
                "What to do": "Read along while it sounds. The answer need not wait for the end." + (step.asksPlace ? " A mistake is pointed out with a tap on its note, or with its key on the piano; the same key again takes the next place where it stands." : "")
                    + (step.isPair ? "" : " There may be no mistake, one or several."),
                "The pedals": (step == .own ? "" : "\(Act.title(one)): \(names.0). \(Act.title(other)): \(names.1). ") + (step.asksKind ? "After that the two go along the kinds of mistakes, and \(Act.names(settings[act: .confirm])) takes one." : ""),
                "The kinds of mistakes": !step.asksKind ? nil : "Missing note: one that is written did not sound. Extra note: one sounded that is not written. Wrong key: another note in place of the written one. Rhythm: a note too early or too late. Stop: the music stood still for a moment."
                    + (step < .played ? "" : " Loud note: one note sticks out. Tune covered: the left hand is louder than the tune. Pedal: it stays down too long, and the harmonies run into each other. Tempo: it gets faster."),
                "What counts": step == .which ? "Which one is wrong." : "\(step.isPair ? "Which one, the place" : "Whether it is right, each place")\(step.asksKind ? " and the kind" : ""), all together. "
                    + (settings.verdictNear == .note ? "The place is the note itself." : "The place is right on the same \(settings.verdictNear == .beat ? "beat" : "bar") in the same hand."),
                "After the answer": "The place sounds once more, first with the mistake and then as it is written." + (step.asksKind && settings.finding.fix > 0 ? " Then the beat can be played as it should be; that is not judged." : ""),
                "What it is good for": "To hear in your own playing what went wrong, where, and what it was, so that you can practise it.",
                "From easy to hard": "Which of two is wrong; where; what it is; two hands; how it is played; mistakes that are hard to notice; one version alone; without the page; your own playing of that day."])
        case .solo:
            guard let way = Solo.way(item) else { return nil }
            let own = settings.solo, fours = way == .fours, bars = settings.bars
            if way.isOnSongs { return song(way, own, symbols + further) }
            let step = facts.step, isOwn = step == .own
            return Guide("Improvisation: \(way.name.lowercased())", isOwn ? way.task : step.name + ".", [
                "What it is": "Making up a line while the chords go by. You learn it like a language: first copy, then change what you copied, then speak.",
                "1. Listen": isOwn && fours || !own.hears(step) ? nil : "The app plays a short idea over the chords, once round. Then it counts you in: “Your turn in 4, 3, 2, 1” at the top of the page.",
                "2. Copy": isOwn && (fours || own.matches == 0) ? nil : (own.hears(step) ? "Play the same line" : own.writes ? "Play the line on the staff" : "Play the line") + (own.along ? " together with the app" : "") + (own.writes ? ". It is on the staff, and its keys light up on the keyboard as they sound." : own.hears(step) ? ". You find it by ear." : ".") + " Any octave will do." + (isOwn ? "" : " This time does not count yet."),
                "3. Alone": step == .copy ? "Once more, without the app." : nil,
                "3. Change one thing": step == .change ? "The page says which: another rhythm for the same notes; another last bar; or the idea, which you heard over the first chord, moved so that it fits each of the others. Keep the rest, so that the idea is still there." : nil,
                "3. One like it": step == .manner ? "A line of yours over the same chords: about as many notes as the idea, about as high, and not the idea itself." : nil,
                "3. Your own": !isOwn || fours || own.frees == 0 ? nil : "The chords go on, and the line is yours. Keep going: a simple line without a gap is better than a clever one with holes. Repeat a bit of the line you copied, change its rhythm, turn it round.",
                "Trading fours": isOwn && fours ? "The app plays four bars, and the sign at the top counts you in. Then you answer with four, and so on." : nil,
                "How it goes on": settings.once || bars.most == 1 || isOwn && !fours && own.matches == 0 ? nil : "If \(isOwn && fours ? "it" : "the line you copied") was \(bars.first)% right or more the first time, the next one comes. Otherwise the same stays, in free tempo and in time in turn, until it is \(bars.enough) in time, for \(bars.most) rounds in time at most. Skip leaves it.",
                "Chord symbols": symbols + further,
                "Which notes": way.details.prefix(1).uppercased() + way.details.dropFirst() + "." + (facts.shown == .notes ? " They are marked in blue on the keyboard on the page; the dark ones belong to the current chord." : "") + " Orange is what the app plays, green a key you play that fits, red one that does not.",
                "How many notes": way != .tones ? nil : "Over new chords one note of each chord, then two, then all of them; after that the scale. The page says how many. It is up to you which ones, once the line is yours.",
                "What counts": step == .copy ? "The right notes at the right time." : step == .change ? "That the idea is still there, that the one thing is new, that you keep going, and how many notes fit."
                    : step == .manner ? "That it is like the idea and no copy, that you keep going, and how many notes fit." : fours ? "How many notes fit." : "How much of the line was right; whether your own went on without a gap; and how many of its notes fit. There are no marks for taste.",
                "Where the ideas come from": Ideas.all.bars.isEmpty ? nil : "From the tunes of the app, those first that many tunes have.",
                "From easy to hard": "Each progression in each key: copy, change, and twice one like it. Once that goes well, your own ideas come there, while the next progression begins with copying. Then tunes that are changed, and whole songs. “What you do with an idea” on the page keeps to one of these."])
        case .fingers:
            guard let (stage, _) = Fingering.split(item) else { return nil }
            let own = settings.fingering
            return Guide("Fingering: \(stage.name.lowercased())", stage.task, [
                "On the page": "A short passage from a real piece. The numbers are fingers: 1 is the thumb, 5 the little finger. Those of the right hand mostly stand above the notes, those of the left hand below.",
                "1. Find": "Try it as often as you like. Nothing counts, and the music waits for you.",
                "2. Tell": "The app hears keys, not fingers. So you play your fingers on C D E F G in the rhythm of the passage: right hand with the thumb on C, left hand with the little finger on C. Notes that sound together are told together. A tap on a note corrects its finger.",
                "3. Look": "Beside your fingers stands another way, with the reason: from the printed score where it has numbers, else from the app. The app’s way is one good way, not the right one: of two good pianists each often takes another finger.",
                "4. Play both": "Slowly, then faster, \(own.rounds) tempos, in turns. The way that was clean more often is kept; without a clear difference yours stays.",
                "What counts": "How it sounds: the right keys, in time, held for their length. In a check-up fingers that fit the hand badly, as the app reckons it, count half. \(colours)",
                "How it goes on": "On later days the passage comes back" + (own.hides ? " without numbers" : "") + ". \(climb)",
                "If it hurts": "Stop and rest. Then try another finger. If it goes on hurting, ask a teacher or a doctor.",
                "In which order": Fingering.stagesThere.map(\.name).joined(separator: ". ") + "."])
        }
    }

    private static func song(_ way: SoloWay, _ own: Solo, _ symbols: String) -> Guide {
        let isChorus = way == .chorus
        return Guide("Improvisation: \(way.name.prefix(1).lowercased())\(way.name.dropFirst())", way.task, [
            "What it is": isChorus ? "What a soloist does with a song: its chords go by once, from the first bar to the last, and the line over them is new."
                : "What players have always done with a tune: they play it, and then play it in their own way. A changed note or rhythm is no mistake.",
            "1. Listen": !own.listens ? nil : isChorus ? "The app plays the first four bars of the tune, and you play them back." : "The app plays the tune over its chords: once, or twice where you have not met it yet." + (own.writes ? " It stands on the staff until your turn comes." : ""),
            "2. Your turn": isChorus ? "Bass and chords begin again and go on to the end of the song. Go with them, and come to rest with them."
                : way == .half ? "The chords begin again. Play the first half of the tune as you remember it; then go on in your own way: other notes, another rhythm, more notes or fewer." : "The chords begin again. Play the tune once as it is; the time after that play around it: other notes, another rhythm, more notes or fewer.",
            "How long": isChorus ? "First a short song like those that you play, or a blues of twelve bars. Then the others, short ones before long ones." : "Eight bars at first, then sixteen, and all of the tune once it is known.",
            "Chord symbols": symbols,
            "Which notes": "Those of the tune, and those that go with the chord that sounds; a half step on the way counts, too.",
            "What counts": (isChorus ? "Whether its first bars were right when you played them back, you kept going to the end of the song, and how many notes fit."
                : way == .half ? "Whether the first half can be recognised, the second is no copy, you kept going, and how many of its notes fit." : "Whether it was the tune the first time, no half of it is a copy after that, you kept going, and how many notes fit.") + " There are no marks for taste.",
            "From easy to hard": "Easy tunes first, and songs with the most frequent chords. They come once you have the tools for ideas of your own; in Automatic practice a song also waits until all its chords are firm."])
    }
}

extension Guide {
    /// The words of music, each with what the texts call it and what it means, for someone who never learned them.
    private static let glossary: [(word: String, found: [String], meaning: String)] = [
        ("Beat", ["beat"], "the even pulse that you tap your foot to."),
        ("Bar", ["bar", "bars"], "the space between two upright lines on the page, often four beats long."),
        ("Metre", ["metre", "metres"], "how many beats a bar has: the two numbers at the beginning, as 3 over 4."),
        ("Quarter, eighth, sixteenth", ["quarter", "quarters", "eighth", "eighths", "sixteenth", "sixteenths", "halves"], "how long a note is. In most music a quarter lasts one beat, an eighth half of it, a sixteenth a quarter of it, a half note two beats."),
        ("Dotted note", ["dotted"], "a note with a dot after it lasts half as long again."),
        ("Half step", ["half step", "half steps", "whole step"], "from one piano key to the next, black or white. A whole step is two of them."),
        ("Sharp ♯ and flat ♭", ["sharp", "sharps", "flat", "flats", "♭", "signs", "sign"], "♯ makes a note a half step higher, ♭ a half step lower."),
        ("Octave", ["octave", "octaves"], "from a note to the next one with the same name, 12 half steps away."),
        ("Scale", ["scale"], "the seven notes that a piece is built from, in a row up to the octave. C major: C D E F G A B C."),
        ("Key, as in C major", ["of the key", "in the key", "every key", "all keys", "the key", "major key", "relative key"], "the scale a piece uses, named after its first note, where the music comes to rest."),
        ("Tonic", ["tonic"], "the first note of the key, its home: C in C major."),
        ("Signature", ["signature"], "the sharps or flats at the beginning of each line. They hold for the whole line and tell the key."),
        ("Chord", ["chord", "chords"], "three or more notes that belong together. A major chord has 4 half steps, then 3: C E G. A minor chord has 3, then 4: C E♭ G."),
        ("Root", ["root"], "the note that a chord is built on and named after: C in C, Cm and C7."),
        ("Third, fifth, seventh, ninth", ["third", "thirds", "fifth", "seventh", "sevenths", "ninth", "thirteenth", "sixth", "fourth"], "notes counted along the scale, the first one included. From C: E is the third, G the fifth, B or B♭ the seventh, D above the octave the ninth."),
        ("Bass note", ["bass note", "bass notes", "lowest note", "lowest notes"], "the lowest note that sounds. It need not be the root."),
        ("Position, inversion", ["position", "inversion"], "which note of the chord is lowest. C E G has its root there; E G C is the first inversion, G C E the second."),
        ("Progression", ["progression", "progressions"], "chords that follow each other, as in the verse of a song."),
        ("Shell", ["shell", "shells"], "the smallest form of a chord: its root with its third or its seventh."),
        ("Guide tones", ["guide tones"], "third and seventh of a chord. They tell you its kind, and move least from chord to chord."),
        ("Triad", ["triad", "triads"], "a chord of three notes: root, third and fifth."),
        ("Walking bass", ["walking bass", "bass line"], "a line of even notes, one on each beat, that walks from the root of one chord to the root of the next."),
        ("Altered scale", ["altered scale", "altered scales"], "a scale for a chord that leads home, as G7 before C: root, third and seventh of the chord, and the tense notes between them, ♭9, ♯9, ♯11 and ♭13. On G: G A♭ B♭ B C♯ E♭ F."),
        ("Motif", ["motif"], "a few notes with a rhythm, easy to remember, that come back in other places."),
        ("Trading fours", ["trading fours"], "taking turns, four bars each."),
        ("Mode", ["mode", "dorian", "mixolydian", "lydian", "phrygian", "locrian"], "the seven notes of a major scale, starting from another of them. Dorian: D E F G A B C D."),
        ("Pentatonic and blues scale", ["pentatonic", "blues scale"], "five notes that fit almost everywhere, C D E G A; and the scale of the blues, C E♭ F G♭ G B♭."),
        ("Tritone", ["tritone"], "six half steps, half an octave."),
        ("Ledger line", ["ledger line"], "a short line for a note above or below the staff."),
        ("Clef", ["clef", "clefs"], "the sign at the beginning of a line. It says which note is where."),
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
        case .shell: "Left hand: root and seventh, or root and third, close to the chord before. The small line under the symbol says which."
        case .guide: "Left hand the root, right hand third and seventh, close to the ones before."
        case .rootless: "Left hand: third, fifth, seventh and ninth, F A C E for Dm7, close to the chord before."
        case .fourths: "Left hand: three notes about a fourth apart, close to the chord before. The small line under the symbol says which."
        case .spread: "Left hand third and seventh, right hand ninth and fifth or thirteenth, close to the chord before."
        case .upper: "Left hand third and seventh, right hand a triad of another root, as D over C7, close to the chord before. The small line under the symbol names it."
        case .drop2: "The chord in both hands, its second note from the top an octave lower, close to the chord before."
        }
    }
}

extension LeadWay {
    var task: String {
        switch self {
        case .bass: "Left hand: only the note that each symbol names."
        case .position: "Left hand: each chord from its root up."
        case .roots: "Right hand the tune, left hand only the note that each symbol names."
        case .left: "Right hand the tune, left hand each chord, close to the one before."
        case .shell: "Right hand the tune, left hand root and seventh, or root and third, as the small line under the symbol says, close to the chord before."
        case .rootless: "Right hand the tune, left hand each chord without its root, close to the one before."
        case .under: "Right hand the tune with two notes of the chord under it, left hand the bass note."
        case .block: "Left hand the root, right hand the chord, close to the one before."
        case .guide: "Left hand the root, right hand third and seventh, close to the ones before."
        case .spread: "Left hand third and seventh, right hand ninth and fifth, close to the chord before."
        case .stride: "Right hand the tune, left hand the bass note on the strong beats and the chord on the others."
        case .walking: "Right hand the tune, left hand the written bass line, in even steps."
        case .fills: "Where the tune pauses, the right hand fills in with the written notes of the chord. Left hand each chord, close to the one before."
        case .yours, .whole: "Right hand the tune. Left hand as you like: to each symbol its bass note and the third or seventh."
        case .heart: "From memory: right hand the tune, left hand as you like, to each symbol its bass note and the third or seventh."
        case .chart: "A chord for each number: left hand the root, or the number after the stroke; right hand the chord."
        case .named: "The app names a style and plays two bars of drums. Then accompany the tune in that style: bass left, chords right."
        case .choice: "Accompany the song in a style that you choose, bass left, chords right. Change it where the app says so, and go back to it."
        }
    }
}

extension SoloExercise {
    /// How many notes of each chord, where not all of them are asked for.
    var limit: String? { notes == 0 ? nil : notes == 1 ? "one note of each chord" : "two notes of each chord" }

    /// What is asked, under the title.
    var task: String {
        switch step {
        case .copy: "Play back what you hear."
        case .change: "Play back what you hear; then change one thing of it."
        case .manner: "Play back what you hear; then play one like it."
        case .own: way.task
        }
    }
}

extension SoloWay {
    var task: String {
        switch self {
        case .tones: "Play a line from the notes of the current chord."
        case .scale: "Play a line from the scale that goes with each chord."
        case .guide: "Begin each new chord with its third or seventh."
        case .fours: "The app plays four bars; answer with four of your own."
        case .motif: "Take a short motif through the chords."
        case .few: "A line on two notes."
        case .altered: "Over each chord that leads home, play the altered scale: ♭9, ♯9, ♯11 and ♭13."
        case .half: "Play the first half of the tune as it is, and change the second half."
        case .varied: "Play the tune, and change it from beginning to end."
        case .chorus: "Improvise over the whole song, from its first bar to its last one."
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
        case .whole: "Learn a whole tune by ear: play each phrase you hear, then more and more of them in a row."
        case .roots: "Add the bass to a tune that you already play by ear."
        case .backed: "Add chords to a tune that you already play by ear."
        case .hands: "Play back some bars of a real piece with both hands, in your own way."
        case .familiar: "Play the beginning of a tune in another key than you hear it, with the same five fingers."
        case .phrase: "Play the phrase you hear in another key."
        case .memory: "Learn a whole tune in another key than you hear it, phrase by phrase, then from memory."
        case .bassed: "Play eight bars of a tune in another key, with the bass."
        case .chorded: "Play eight bars of a tune in another key, with chords."
        case .row: "Play the chords you hear in another key, in any position."
        case .both: "Play back some bars of a real piece in another key, with both hands, in your own way."
        case .song: "Play a song with its chords, as much higher or lower as the page says."
        case .bass: "Play the lowest notes of the progression, one after the other."
        case .progression: "Play the chords of the progression, in any position."
        case .signature: "Play the tonic of the signature, or the sharps or flats of a key in order, then its tonic."
        case .above: "Play the note this far above or below the written one."
        case .place: "Play the note at this place in the key."
        case .numeral: "Play the chord at this place in the key, in any position."
        case .scale: "Play the scale from its tonic up to the octave."
        case .cadence: "Play the chords one after the other, in any position."
        case .tones: "Play the notes or the chord asked for."
        case .figures: "Play the chord that the figures ask for over the bass note."
        case .tune: "Play a chord that fits the notes of the tune, bar by bar."
        case .far: "Play the written note in its octave."
        case .clef: "Play the written note; the clef is not treble or bass."
        case .circle: "Play the tonic of the key asked for, in any octave. Some questions are answered by a tap."
        case .made: "A chord that is new: play its coloured notes together, with the same note at the bottom. Then say which chord it is, and later find it where nothing is coloured. Tap the answer, or play its key."
        case .leads: "The music stops after the coloured notes. Play the chord that comes next, in any position."
        case .home: "Play the tonic of the key that the passage is in."
        case .ending: "How does the phrase come to rest? Tap the answer, or play its key."
        case .foreign: "What does the coloured note do? Tap the answer, or play its key."
        case .moved: "Play the tonic of the key in which the passage ends."
        case .chart: "Which chord of the key is the coloured symbol, or in which bar is the one that is named? Tap the answer, or play its key."
        case .aims: "The tune stops after the coloured chords. Play the chord that they lead to, in any position."
        case .suits: "Play a scale that goes with the coloured chord, from its root up to the octave."
        case .returns: "In which line does the part begin? Tap the answer, or play its key."
        case .built: "Which parts of the tune are the same? Tap the answer, or play its key."
        case .section: "Which part of the tune is coloured? Tap the answer, or play its key."
        case .goes: "The music stops after the coloured note. Play the note that it wants to go to, in any octave."
        case .ornament: "Play the notes of the ornament one after the other, as slowly as you like, in any octave."
        case .sign: "What does the sign at the coloured note ask for? Tap the answer, or play its key. Under 8va play the note where it sounds."
        case .word: "What does the word over the coloured notes ask for? Tap the answer, or play its key."
        case .onward: "The tune stops after the coloured chord. Play the next chords, which are named by their places in the key, in any position."
        case .between: "Play three chords in any position: the coloured one, the dominant of the chord after it, and that chord."
        case .chain: "How do the roots of the coloured chords move? Tap the answer, or play its key."
        case .carry: "The music stops after the coloured part. Play what comes next when it goes on in the same way: the root of the next chord, or the next notes of the tune, in any octave."
        case .pattern: "The coloured bars come again right after, on other notes. How far away? Tap the answer, or play its key."
        case .swap: "What is the coloured chord there for? Tap the answer, or play its key."
        case .modal: "Which scale has all notes of the passage? Its tonic is named. Tap the answer, or play its key."
        case .modern: "What are the coloured notes made of? Tap the answer, or play its key."
        case .subject: "How far from the first voice does the second one begin? Tap the answer, or play its key."
        case .long: "The beginning of a piece, and under it eight bars from later on. What begins there? Tap the answer, or play its key."
        case .repeats: "The coloured bar is played for the first or the second time. Play the first note of the bar that comes next."
        }
    }

    var help: String {
        switch self {
        case .side: "The first note is on the staff. Higher notes are to the right on the piano, lower ones to the left. Hum both notes: does your voice go up or down?"
        case .voices: "The first two notes are on the staff. Follow the lower line first, then the upper one. Some notes stay while the other line moves on: do not play them again."
        case .name: "The white keys are C D E F G A B, again and again. C is just left of each group of two black keys, F just left of each group of three. A sharp ♯ is the next key to the right, a flat ♭ the next one to the left."
        case .staff: "The treble clef curls round the line of G4, the G above middle C. The two dots of the bass clef sit around the line of F3, the F below it. From there each line and each space is one white key further."
        case .interval: "The first note is on the staff. Hear how far away the second one is, sing it, and play both."
        case .mode: "Listen for the half steps: in a major scale between 3 and 4 and between 7 and 8. A low third makes it minor, a high fourth or a low second gives a mode its colour."
        case .degree: "The chords tell you which note is home. Hear how far the last note is from it: 1 is home, 5 the fifth note of the scale."
        case .chord: "The lowest note is on the staff. Find the chord above it: is it major, minor, or a seventh chord?"
        case .melody: "Listen to the whole phrase, then play it."
        case .whole: "You hear the whole tune first; press a key when that is enough. Then it comes phrase by phrase, two in a row, four, and finally all of it. On another day you get only its name, in the same key: play it before you hear it. The speaker button plays it, but then it does not count as known by heart."
        case .roots: "The bass notes of a phrase come first, one after the other. Then play with both hands: the tune as you know it, and under each new chord its bass note. When you play it, and how often, is up to you."
        case .backed: "The chords of a phrase come first, in any position. Then play with both hands: under each new chord its bass note, and its third or seventh in either hand. Broken chords, blocks, a style: the left hand is your own."
        case .hands: "At the very beginning the first notes are on the staff. Follow the upper line, then the bass; what lies between them does not count."
        case .familiar: "At the very beginning the first note in the new key is on the staff. Put your hand there as it was before: each finger does the same again. Only the black keys change."
        case .phrase: "At the very beginning the first note in the new key is on the staff. Think of the notes as numbers of the scale: 1 is home in both keys, and 5 leads to it in both."
        case .memory: "You hear the whole tune first; press a key when that is enough. Then it comes phrase by phrase, two in a row, four, and finally all of it. On another day you get only its name, in another key each time: play it before you hear it. The speaker button plays it, but then it does not count as known by heart."
        case .bassed: "You hear the eight bars first; press a key when that is enough. For each half you play the tune, then its bass notes, then both together. The numbers name the chords by their place in the key: under I is 1, under V is 5, under IV is 4, in every key."
        case .chorded: "The chords of a half come first, in any position. Then play with both hands: the tune, and under each new chord its bass note and its third or seventh. The numbers are the same in every key; find I, V and IV in the new one before you begin."
        case .row: "At the very beginning the first chord in the new key is on the staff. Name the chords by their numbers as you hear them, such as I V I, then play these numbers in the new key."
        case .both: "At the very beginning the first notes in the new key are on the staff. Follow the upper line, then the bass; what lies between them does not count."
        case .song: "The page asks as a singer does: a whole step lower. Find the new tonic first; no note is given. The song comes phrase by phrase: the tune, its chords, then both hands. Once you know it, the key also goes up in the middle."
        case .bass, .progression: "The first chord is on the staff. Listen to the lowest notes first: they carry the progression."
        case .signature: "The last sharp is the note below the tonic of a major key; the last flat but one is the tonic itself, and a single flat is F major. No signs at all: C major. The minor key with the same signs is three half steps lower: A minor for C major. Sharps come as F C G D A E B, flats the other way round."
        case .above: "Count the letters first, including the written one: a sixth from D is B. Then add a sharp or flat if the half steps need it."
        case .place: "Count from the tonic in the major scale; ♭ and ♯ move the note by a half step. In minor the third, sixth and seventh notes are ♭3, ♭6 and ♭7; ♮ is the note of the major scale."
        case .numeral: "The numeral says which note of the key the chord is built on; small letters are minor chords, ° and ø diminished ones. V7/ii is the V7 of the key of ii."
        case .scale: "You know a mode by its place in the major scale: Dorian from the second note, Mixolydian from the fifth, and so on."
        case .cadence: "Perfect: V–I. Plagal: IV–I. Half: it stops on V. Deceptive: V goes to vi instead of I. Neapolitan: ♭II before V. Numerals, where there are any, name the chords. Any octave and any position will do."
        case .tones: "Guide tones are the third and the seventh. The relative key has the same signature. The substitute for V7 is a tritone away."
        case .figures: "The figures count from the bass note up: 6 is a chord in first inversion, 6 4 one in second, 7 one with a seventh. A sign without a number is for the third above the bass: in minor it makes the leading note."
        case .tune: "Look for a chord with the long notes and those on the beat. I, IV and V fit most tunes."
        case .far: "Count from the nearest octave that you know: each ledger line is a third."
        case .clef: "The alto and tenor clefs mark middle C, on the third and the fourth line; the soprano clef on the first."
        case .circle: "C is at the top. Each step clockwise is a fifth up and one sharp more, each step counterclockwise a fifth down and one flat more. Major keys stand outside, minor keys inside: both keys of a place have the same signature. The names show after your answer."
        case .made: "Find the lowest note first, then the others, each once. What does not fit into thirds over one root passes by and is left out."
        case .leads: "Look for the leading note, a half step under its goal: it goes up, and the seventh of the chord goes down. What they reach belongs to the next chord."
        case .home: "Look at the signature, at the signs in the bars, and at the last chord. A major key and a minor one share each signature."
        case .ending: "Look at the last two chords and at the lowest notes: V to I closes, V alone leaves it open."
        case .foreign: "Look at the note before and the note after: steps or a leap, the same direction or back?"
        case .moved: "The passage begins in the key that is named. Look for signs that are new, and for the last V that goes to its I."
        case .chart: "Name the root by its place in the key first, then the kind: a seventh chord on 2, 3, 6 or 7 with a major third is the dominant of the chord a fifth below."
        case .aims: "Go down a fifth from the root of the second chord, or up a fourth: there the goal is. It is major or minor as the key has it."
        case .suits: "Play the notes of the chord in your mind first, then fill the steps between them with notes of the key."
        case .returns: "Compare the first notes of each line with those of the first one. A part is mostly eight bars long: two lines."
        case .built: "Give the first eight bars the letter A. Then compare: the same tune has the same letter, a new one the next."
        case .section: "Compare its first notes with the beginning of the tune."
        case .goes: "Name the chord first. Its third goes up a half step, its seventh goes down a step."
        case .ornament: "The note above and the one below are those of the key, unless a sign stands at the ornament or before it in the bar."
        case .sign: "Listen after the answer: the app plays the sign as well."
        case .word: "Most of the words are Italian: rit. comes from ritardando, becoming slower, and dolce is sweet."
        case .onward: "Find the root of each chord first, then hear how each one wants to go to the next."
        case .between: "Go up a fifth from the root of the chord after it, and play a major chord with a small seventh there."
        case .chain: "Find the root of each chord first, the lowest note when it stands on its root. Then compare each with the next."
        case .carry: "Say the way from one chord or bar to the next. Then go the same way once more, with the signs of the key."
        case .pattern: "Compare the first note of both, then the last one."
        case .swap: "Look at the chords before and after it: how far does the root move?"
        case .modal: "Look at the third above the tonic: major or minor. Then at the note below the tonic, at the sixth, the fourth and the second."
        case .modern: "Look at the distances: seconds, fourths or thirds, and whether they all stay the same."
        case .subject: "Compare the first note of the second voice with the very first note, and see whether the steps after it are the same."
        case .long: "Compare the first notes, the signs and the lowest notes with those of the first line."
        case .repeats: "Follow the page with a finger: back at the dots, over the first ending the second time, and after D.C. or D.S. without the repeats."
        }
    }
}

extension Guide {
    private static func stops(_ settings: Settings) -> String? {
        settings.wall.isOn ? "If it stands still for \(counted(settings.wall.turns, "turn")) although all is clean below, a trial of about a minute shows where it stops, and you try something else there. “Where does it stop?” on the page of an exercise asks for it at any time." : nil
    }

    /// Beside what comes at a wall.
    static func wall(_ rule: Wall.Rule) -> Guide {
        Guide("Where a tempo stops", "Find the place, change something there, and let the piano decide.", [
            "Why it comes": "The exercise got no faster for some time, though all is clean below, and it went wrong at the same place. Teachers then look for another movement, other fingers or other groups at that place.",
            "1. Find the place": "Short groups, each by itself up to the first note of the next one, a little faster than your limit. Each has two tries. If one hand is enough to stop it, the app finds that out, too.",
            "2. Change something": "One movement, or other fingers, for this kind of place. The drawing shows it at half the tempo. Begin without sound, then two notes, then the group. “Something else” shows what other changes there are for it. In a rhythm it is another grouping, between two chords which keys stay down. Where no place is slower than the rest, one thing changes in all of it.",
            "3. Play both ways": "Yours and the new one, in turns, slowly, at your limit and faster. The new way stays only if it is clearly clean more often.",
            "4. The days after": "The place comes by itself for \(counted(rule.sure, "day")) or more, until it is clean faster than your limit. The whole exercise stays below the limit meanwhile, then it gets faster again.",
            "If it does not help": "Something else comes, then it is left out for \(counted(rule.rest, "turn")): \(counted(rule.rest, "day")) if you play it every day, longer if you play less often. If the limit still stands, the next change comes, until each one that fits has had its turn. Then it comes once in \(counted(rule.turns, "turn")), and later the place is looked for anew.",
            "What the app knows": "It hears the result, not the movement. It names the place and what often helps there, never a cause.",
            "If it hurts": "Stop and rest."])
    }

    /// What a training is for and how it goes on, for the page on which it is set up; of none, the automatic practice.
    static func about(_ subject: Subject?, _ settings: Settings) -> Guide {
        let share = "So hard that you get \(settings.practiceLow) to \(settings.practiceHigh)% right: easier after mistakes, harder when it goes well."
        let own = "Switch “Automatic” off to choose everything on this page."
        switch subject {
        case nil:
            return Guide("Automatic practice", "Many short sessions, each in another field than the two before it.", [
                "The first days": "Each training begins with a short check-up, from the easiest things up, until the first mistakes show where to begin. What you already know is left out.",
                "What comes": "Technique, pieces, reading and transposing, improvising, listening, theory and rhythm take turns, about five minutes each. A weak field comes more often. Of each the area comes that waited longest, and new ones come in from day to day. What a short day did not reach comes first the next day.",
                "How long": "As long as you like. Stop at any time: tomorrow it goes on where it matters most.",
                "Something else": "“Skip” leaves the exercise or the question that is open. “Too easy” takes it as known, and the next harder thing comes; “Too hard” brings back the easier one before it, and this one waits until that is known. Both change what comes on the next days, too, and “Undo” in the message takes a press back. “Next training” goes on to the next one. What you leave before you have finished anything in it comes once more after all others. “Skip the check-up” leaves out only the check-up. “Not today” leaves out the whole training until tomorrow. In a break of sheet music, “Once more” begins the exercise anew.",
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
                "In which order": "What music has most often comes first: quarters, eighths, rests, ties, dotted and syncopated notes, sixteenths, a ritardando, triplets; later 3 against 2, then what is rare. Each one on any key, then on simple notes (one note, five fingers, broken chords, a scale), then in real pieces, easy ones first. Where even the easiest are hard, the hand that has the rhythm begins alone and the app plays the other one; then both hands play.",
                "When it gets no faster": stops(settings),
                "How it starts": start(.rhythm, settings),
                "By hand": own])
        case .technique:
            return Guide(Subject.technique.title, "Exercises for the hands, through all keys, perfect before they get faster.", [
                "What it is good for": "Even and controlled playing: scales, arpeggios, chords, octaves, leaps without looking, trills, loudness, voices and pedal.",
                "From your music": "A few bars of a page in a photo, of a piece, or written by hand become an exercise of their own: hands together, then in every key. No piece is added.",
                "How it goes": climb + (settings.push.keys > 0 ? " Each day has one key, the one that waited longest." : " One key is worked at a time, then the next one."),
                "When it gets no faster": stops(settings),
                "In real pieces": settings.technique.pieces ? "Once an exercise is clean at \(settings.technique.piecesFrom)% of its goal, or at the end of its quarter notes, some bars of a real piece with the same pattern come after it, easy ones first. In the key of the day they come once the tempo of its level was clean, for each pattern once a day." : nil,
                "How fast": "The goal is even sixteenth notes at \(settings.technique.most / 4) beats a minute; slower for chords, octaves and leaps.",
                "How it starts": start(.technique, settings),
                "By hand": own])
        case .fingers:
            return Guide(Subject.fingers.title, "Which finger takes which key: you find it, compare it and keep it.", [
                "What it is good for": "A passage that is hard is often only fingered badly. Good fingers make it easier at once, and the same patterns come again in many pieces.",
                "How it goes": "You find your own fingers, tell them to the app, and see another way. Where they differ you play both, slowly and then faster, and what goes better stays.",
                "From easy to hard": "Five neighbouring keys first, then an open hand, a key that comes again, a new place, thumb under. Then chords, held keys, octaves, both hands, and hard pieces, your own among them. In real pieces from the first day.",
                "Where its fingers come from": "Printed numbers stand in the scores themselves. Where a score has none, the app looks for a way by itself, after the free program auto-fingering: a small network that learned from printed fingerings, and rules for reaching, crossing and moving" + (Fingers.Weights.isGiven ? ", some of them learned from the fingers of pianists" : ", set by hand") + ". No pianist has looked at these.",
                "Small and large hands": "The app asks once how far each hand reaches, when a passage needs it, and then looks for fingers that fit your hand.",
                "How fast": "A passage is done at \(settings.fingering.share)% of the speed at which your scales and pieces go by now, so it gets faster as you do. Chords and octaves go slower.",
                "When it gets no faster": stops(settings),
                "By hand": own + " Then you also choose the hand, the keys and the tempo. “List of passages” shows every passage behind each stage, and those that you found: a tap plays one, also while “Automatic” is on."])
        case .harmony:
            return Guide("Progressions", "Chords one after the other, from symbols, in every key.", [
                "What it is good for": "Knowing the progressions of songs, blues and jazz, and finding the shortest way from one chord to the next.",
                "How hard": share,
                "From easy to hard": "One chord, two chords, then whole progressions. First only the root, then the chord from its root up, then chords near each other, and chords without their root.",
                "In a song": "A tune that has these chords. The app plays the tune, and you play the chords: first eight bars, then the whole song. The next time another tune comes.",
                "When it gets no faster": settings.harmony.hasBeat(settings.autoHarmony) ? stops(settings) : nil,
                "How it starts": settings.harmony.isFree ? "At once, without a beat: each chord waits until you have found its keys. A style keeps its beat, and is counted off. With “Free tempo” off, behind the gear on this page, progressions come with the metronome." : start(.harmony, settings),
                "By hand": own])
        case .leads:
            return Guide("Lead sheets", "Just a tune with chord symbols: you make up the rest.", [
                "What it is good for": "Playing songs and jazz standards from a songbook, alone or with a singer.",
                "How hard": share,
                "From easy to hard": "Bass notes under a tune that the app plays, whole chords under it, then tune and chords together, and finally bass and chord in turn and a walking bass. Beside that the left hand becomes free: eight bars with only the tune and the symbols, then whole tunes, then the same from memory.",
                "Which tunes come first": "Those whose chords occur most, as in Chord notation, near your level. In Automatic practice only tunes whose chords are firm in Chord notation.",
                "Progressions in real songs": "In Automatic practice each progression that is firm in Progressions comes in a real song, the newest one first: the app plays the tune, and you play the chords. First eight bars, then the whole song. It is in the key in which the progression is firm, or in another one if no tune with firm chords has it there. The name of the progression is over the music: “I V vi IV in G”. At any other time you find them with “In a song” on the page of Progressions.",
                "By hand": own])
        case .spare:
            return Guide(Subject.spare.title, "Music that is too hard to read at sight, played in time all the same, with fewer notes.", [
                "What it is good for": "Playing with a singer, a choir or an orchestra, where nobody waits for you. You keep the beat, the bass, the tune and the chords, and leave out octaves, repeated notes, figures and inner notes.",
                "How hard": "The pages are up to three levels harder than what you read in Sight reading. " + share,
                "From easy to hard": "First only the bass on the first beat of each bar, then on every strong beat, then bass and tune, then one more note for the chord. After that the page shows less and less of what you may leave out. Finally songs with a singer, music for a choir, symphonies and operas.",
                "What counts": "The beat goes on: you play a note that counts on \(settings.spare.beats)% of the strong beats and never miss two of them in a row. You also need two of three bass notes, and few wrong keys.",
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
        case .others:
            return Guide(Subject.others.title, "The app plays the other part, as a singer, a second player or a band would.", [
                "What it is good for": "Playing with people: hearing them while you play, going on after a slip, coming in at the right time, following, leading.",
                "What counts": "How far apart two notes are that belong together, in thousandths of a second. Trained players manage 30 to 50. The steps in strict time ask for 80, then 50, then 30; those with a free tempo for 100, 70 and 50.",
                "From easy to hard": "In strict time; going on after bars that you leave out; entries; written changes of tempo; a free singer; staying softer; leading; leading in turns; a band; and things that go wrong. Each step comes in three stages, between the others.",
                "Which music comes": "Songs with piano, hymns and chorales, pieces for two at the piano, sonatas with violin, and tunes with chords. The music is easier than what you read in Sight reading, because your ears have to be with the other one. It gets harder when your notes come in time.",
                "The free singer": "How long the bars take comes from nine recordings of Schubert’s “Winterreise”. In other songs that is borrowed from there, so it need not fit the words.",
                "The same music again": "A piece comes again until it is good, at most \(settings.others.tries) times.",
                "By hand": own])
        case .solo:
            return Guide("Improvisation", "Making up a line while the chords go by.", [
                "What it is good for": "Playing without notes. You learn it like a language: first copy, then speak.",
                "How hard": share,
                "From easy to hard": "Over each progression first copy an idea, then change one thing of it, then play one like it; once enough of them are known, your own. The ideas have two notes, then the notes of each chord, then its scale. Then real music: a tune that is changed, and a chorus over a whole song.",
                "By hand": own])
        case .passages:
            return Guide(Subject.passages.title, "Your own music, and the bars in it that went wrong.", [
                "What it is good for": "Learning a piece in short steps, and turning a hard spot in it into an exercise: in every key, by heart.",
                "Where pieces come from": "A photo or a scan of the page, a file, notes that you write or play, chords that you play, and the app's own scores. You can correct everything before you save it.",
                "How it goes": climb,
                "When it gets no faster": stops(settings),
                "How it starts": start(.passages, settings),
                "From sight reading": "A bar in which you left out notes twice in free tempo comes here by itself."])
        case .performing:
            let own = settings.performing
            return Guide(Subject.performing.title, "Playing a piece once, from beginning to end, as before listeners.", [
                "What it is good for": "The first time decides: on a stage you can try the piano with a few notes at most. You learn to begin cold and to go on after a slip.",
                "The cold start": "The piece that you are working on, first thing in the day. The first key begins it; there is no second one that day. The piece can be changed before that.",
                "While you play": "No beat, no colours, no pause: the pedals only sound. If you do not know where to go on, tap the page: it names the next place.",
                "What is said afterwards": "First whether you reached the end. Then where you stopped, and whether you went on, left something out or went back. Then how many of the notes came, and whether the tempo held. A slower tempo does not count against you here.",
                "A stop": "Longer than \(own.stop.formatted()) seconds more than the music asks for; at a fermata, a rest or the end of a section \(own.pause.formatted()) seconds.",
                "The steps": "A short piece once; your own piece cold; going on when the page goes dark; beginning anywhere; by heart; several pieces in a row; with listeners; a recital."])
        case .notes, .chords, .byEar, .shift, .theory, .mistakes, .rapid:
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

/// The line above an exercise. Its place stays at the end, when there is nothing to do any more: the music does not move.
struct TaskLine: View {
    let guide: Guide?
    @State private var high = 0.0

    var body: some View {
        ZStack {
            if let guide {
                ViewThatFits(in: .horizontal) {
                    Text(guide.task).font(.title3.weight(.medium)).lineLimit(1)
                    Text(guide.task).font(.body.weight(.medium)).lineLimit(1)
                    // As many lines as it takes: this says what to do.
                    Text(guide.task).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { high = $0 }
            }
        }
        // Larger it would take the room of the music in a small window.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity, minHeight: max(40, high))
    }
}
