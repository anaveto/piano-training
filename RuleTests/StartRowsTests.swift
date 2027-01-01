import Foundation
import SwiftUI
import Testing

/// The rows of the settings on the start page of a training: what belongs to all trainings stands there, too, as far as it has an effect.
@MainActor struct StartRowsTests {
    init() { begin() }

    private func names(_ part: any Part, _ change: (inout Settings) -> Void = { _ in }) -> [String] { OpenMenu(change).start(part).map(\.name) }
    private let shared = ["Metronome", "Metronome by ear", "Each passage only once", "Note length", "Wait in the same key signature"]
    private func shared(_ part: any Part, _ change: (inout Settings) -> Void = { _ in }) -> [String] { names(part, change).filter(shared.contains) }

    /// Playing by ear in free tempo has no count-off and no beat: neither the metronome nor the strictness stands there.
    @Test func byEarInFreeTempoOrInTime() {
        #expect(shared(ByEarBeat()) == [])
        #expect(shared(ByEarBeat()) { $0.byEar.isFree = false } == ["Metronome by ear", "Each passage only once", "Wait in the same key signature", "Note length"])
        #expect(names(ByEarBeat()).contains("Note colors"))
    }

    /// Echo is played by ear and has the metronome for that; what is heard first, or stands in a real piece, comes again until it is right.
    @Test func rhythms() {
        #expect(shared(RhythmBeat()) == ["Metronome", "Each passage only once", "Wait in the same key signature", "Note length"])
        #expect(shared(RhythmBeat()) { ($0.autoRhythm, $0.rhythm.kind) = (false, .echo) } == ["Metronome by ear", "Each passage only once", "Wait in the same key signature", "Note length"])
        #expect(shared(RhythmBeat()) { ($0.autoRhythm, $0.rhythm.kind) = (true, .echo) }.first == "Metronome")
        #expect(shared(RhythmBeat()) { ($0.autoRhythm, $0.rhythm.kind) = (false, .read) } == ["Metronome", "Wait in the same key signature", "Note length"])
        #expect(shared(RhythmBeat()) { ($0.autoRhythm, $0.rhythm.kind, $0.rhythm.on) = (false, .read, .pieces) }.contains("Each passage only once"))
    }

    /// What is strict: chord symbols have octaves, rhythms neither rests nor wrong keys; the timing is that of the training.
    @Test(arguments: [
        (.keys, ["Timing", "Note length", "Rests", "Wrong keys"], "timing"), (.byEar, ["Timing", "Note length", "Rests", "Wrong keys"], "timing"), (.transposing, ["Timing", "Note length", "Rests", "Wrong keys"], "timing"),
        (.harmony, ["Timing", "Note length", "The octave has to be right"], "harmony.timing"), (.leads, ["Timing", "Note length", "The octave has to be right"], "leads.timing"), (.rhythm, ["Timing", "Note length"], "rhythm.timing"),
    ] as [(Subject, [String], String)]) func strictness(_ subject: Subject, _ rows: [String], _ timing: String) throws {
        let menu = OpenMenu(), lines = menu.start(Strictness(settings: Stored().projectedValue, subject: subject))
        #expect(lines.map(\.name) == rows)
        try #require(lines.first?.row).set("200")
        #expect(Store.shared.settings.changes(since: Settings()) == [timing])
    }

    // MARK: The words below them

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)]) func whatHappensInProgressions(_ listens: Bool, _ showsNew: Bool) throws {
        let texts = OpenMenu { ($0.listens, $0.showsNew) = (listens, showsNew) }.startTexts(HarmonyStart(course: Courses.shared.harmony)), text = try #require(texts.first)
        #expect(texts.count == 1 && text.hasPrefix("From easy to hard, each in all keys."))
        #expect(text.contains("The app plays each one first.") == listens)
        #expect(text.contains("A new one shows its notes; later only the chord symbols.") == showsNew)
    }
    @Test func whatHappensInChosenProgressions() {
        #expect(OpenMenu { $0.autoHarmony = false }.startTexts(HarmonyStart(course: Courses.shared.harmony)) == ["Every chosen progression with every chosen voicing that fits it, in all chosen keys."])
    }
    @Test(arguments: [(true, "Eight bars of a tune with its chord symbols"), (false, "Every chosen way in every chosen key.")]) func whatHappensInLeadSheets(_ isAutomatic: Bool, _ begins: String) {
        #expect(OpenMenu { $0.autoLeads = isAutomatic }.startTexts(LeadStart(course: Courses.shared.leads)).map { $0.hasPrefix(begins) } == [true])
    }
    @Test(arguments: [(true, true), (false, false)]) func whatHappensInImprovisation(_ isAutomatic: Bool, _ tellsTheWay: Bool) {
        #expect(OpenMenu { $0.autoSolo = isAutomatic }.startTexts(SoloStart(course: Courses.shared.solo)).map { $0.contains("The most frequent progressions first") } == [tellsTheWay])
    }
    @Test(arguments: [(true, "; only the first step moves tunes that you have played before."), (false, "The music is new each time. The level is that of the key that you play.")]) func whatHappensInTransposing(_ isAutomatic: Bool, _ ends: String) {
        #expect(OpenMenu { $0.autoTransposing = isAutomatic }.startTexts(TransposingStart(course: Courses.shared.transposing)).map { $0.hasSuffix(ends) } == [true])
    }
    @Test(arguments: [(true, Rhythm.Kind.echo, "Play what is written."), (false, .echo, "The page shows only what you played")]) func whatHappensInRhythm(_ isAutomatic: Bool, _ kind: Rhythm.Kind, _ begins: String) {
        #expect(OpenMenu { ($0.autoRhythm, $0.rhythm.kind) = (isAutomatic, kind) }.startTexts(RhythmStart(course: Courses.shared.rhythm)).contains { $0.hasPrefix(begins) })
    }
    @Test func nothingToSayOfAChosenRhythm() { #expect(OpenMenu { $0.autoRhythm = false }.startTexts(RhythmStart(course: Courses.shared.rhythm)) == []) }

    /// A melody that is looked for has no first time as a whole; in time the next one comes from so much right.
    @Test(arguments: [(true, "A melody counts as known when you found"), (false, "From ")]) func whenAMelodyIsKnown(_ isFree: Bool, _ begins: String) {
        #expect(OpenMenu { $0.byEar.isFree = isFree }.texts("Playing by ear").contains { $0.hasPrefix(begins) })
        #expect(OpenMenu { $0.byEar.isFree = isFree }.texts("Playing by ear").contains { $0.hasPrefix(isFree ? "Listen, then find the same notes" : "Listen, then play the same in the same time.") })
    }

    /// Which tunes come, beside the way to them.
    @Test(arguments: [([], [], "All"), ([], ["Swing", "Ballad"], "Ballad, Swing"), (["a", "b"], ["Swing"], "2 chosen")] as [(Set<String>, Set<String>, String)]) func tunes(_ tunes: Set<String>, _ styles: Set<String>, _ told: String) throws {
        #expect(try OpenMenu { ($0.leads.tunes, $0.leads.styles) = (tunes, styles) }.line("Tunes", "Lead sheets").about == told)
    }

    // MARK: Values that are offered

    private func offered(_ name: String, _ page: String, _ change: (inout Settings) -> Void) throws -> [String] { try #require(try OpenMenu(change).line(name, page).row as? any Row).said }

    /// In Nashville numbers there are no numerals.
    @Test func numbersInsteadOfNumerals() throws {
        #expect(try offered("What is on the page", "Progressions") { $0.autoHarmony = false } == ["Notes", "Chord symbols", "Numerals"])
        #expect(try offered("What is on the page", "Progressions") { ($0.autoHarmony, $0.harmony.numbers) = (false, true) } == ["Notes", "Chord symbols", "Numbers"])
    }
    @Test func handsOfARhythm() throws {
        #expect(try offered("Hands", "Rhythm") { $0.autoRhythm = false } == ["Right", "Left", "Right, beat in the left", "Left, beat in the right", "Both"])
        #expect(try offered("Hands", "Rhythm") { ($0.autoRhythm, $0.rhythm.on) = (false, .pieces) } == ["Right", "Left", "Both"])
        #expect(try offered("Hands", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (false, .against) } == ["Right", "Left", "Both"])
    }

    /// Each choice of how an exercise is played, and its words.
    @Test(arguments: [
        ("Hands together", "Contrary", "motion"), ("Octaves", "3", "octaves"), ("Notes to a beat", "4", "figure"), ("Long and short notes", "Long, short", "lengths"), ("Swing", "60 : 40", "swing"), ("Each note or chord", "3 times", "repeats"), ("Touch", "Staccato", "touch"),
        ("Left hand's touch", "Legato", "leftTouch"), ("Accent on every", "2nd", "accent"), ("Accent on every", "3rd", "accent"), ("Accent on every", "5th", "accent"), ("Loudness", "Growing", "loudness"), ("Only these fingers", "1 2 3", "given"), ("Begin and turn on", "note 3", "start"),
    ]) func waysToPlayAnExercise(_ name: String, _ said: String, _ part: String) throws {
        let menu = OpenMenu { $0.autoTechnique = false }, page = "Scales and exercises", before = Store.shared.settings.technique.drill
        // Numbers are typed by their first one.
        try menu.set(name, ["Swing", "Begin and turn on"].contains(name) ? String(said.drop { !$0.isNumber }.prefix { $0.isNumber }) : said, page)
        #expect(try menu.says(name, page) == said)
        let changed = zip(Mirror(reflecting: Store.shared.settings.technique.drill).children, Mirror(reflecting: before).children).filter { "\($0.value)" != "\($1.value)" }.compactMap(\.0.label)
        #expect(changed == [part])
    }
    @Test func theFirstWaysToPlayAnExercise() throws {
        let menu = OpenMenu { $0.autoTechnique = false }, page = "Scales and exercises"
        #expect(try ["Each note or chord", "Left hand's touch", "Accent on every", "Only these fingers", "Begin and turn on"].map { try menu.says($0, page) } == ["Once", "The same", "None", "All", "the first note"])
    }
    @Test(arguments: [("1", "1 step off"), ("2", "2 steps off")]) func howFarFromTheSign(_ typed: String, _ said: String) throws {
        let menu = OpenMenu()
        try menu.set("Loudness asked for: up to", typed, "Strictness")
        #expect(try menu.says("Loudness asked for: up to", "Strictness") == said)
    }

    /// What a finger pattern or a leap is made of has a say once that is chosen: the search tells it.
    @Test func whatIsMadeOfChosenExercises() {
        var own = Technique()
        func needs(_ name: String) -> String? { TechniqueMaterial.nodes(own).first { $0.words.name == name }?.needs?.told }
        own.forms = [.run]
        #expect(needs("One hand after the other") == "with “Leaps, without a look at the keys” chosen")
        own.forms = [.run, .reach]
        #expect(needs("One hand after the other") == nil)
    }
    /// A left hand that was taken from a piece can be chosen once there is one.
    @Test func leftHandsOfOnesOwn() throws {
        let own = try JSONDecoder().decode(Accompaniment.self, from: Data(#"{"id":"a","name":"Waltz, bar 3","ticks":1440,"strokes":[]}"#.utf8)), name = "Left hand in “\(LeadWay.left.name)”"
        #expect(!OpenMenu { $0.autoLeads = false }.shows(name, "Lead sheets"))
        #expect(OpenMenu { ($0.autoLeads, $0.harmony.own) = (false, [own]) }.shows(name, "Lead sheets"))
        #expect(OwnAccompaniments(chosen: .constant(nil), all: [own], way: "Close") { _ in }.nodes.map(\.also) == [["Waltz, bar 3"]])
    }

    /// Beside an area stands what it waits for. Improvisation over two notes needs no chords, but it comes last.
    @Test(arguments: [("Two notes", "Improvisation", false, "when all else had its turn"), ("Chord tones", "Improvisation", false, "after Chord notation"), ("Eighths", "Rhythm", true, "check-up first")])
    func whatAnAreaWaitsFor(_ area: String, _ training: String, _ checksUp: Bool, _ told: String) throws {
        UserDefaults.standard.register(defaults: ["checkUp": checksUp])
        let row = try #require(try OpenMenu().line(area, "Automatic practice › Areas", in: training).row)
        #expect(Look.words(row).contains(told))
    }

    /// The name of a key as it is typed or said.
    @Test(arguments: [("C♯m", ["C sharp minor", "C#m"]), ("B♭", ["B flat major", "Bb"]), ("C", ["C major", "C"]), ("Am", ["A minor", "Am"])]) func namesOfKeys(_ name: String, _ said: [String]) { #expect(SightKeyPicker.said(name) == said) }

    @Test(arguments: [(false, "Off"), (true, "No ratings yet")]) func ratingsOfPieces(_ isOn: Bool, _ told: String) throws {
        let before = Repertoire.shared
        defer { Repertoire.shared = before }
        Repertoire.shared = Repertoire(scratch.appending(path: UUID().uuidString))
        Repertoire.shared.taste.isOn = isOn
        #expect(try OpenMenu().line("Your taste", "Repertoire").about == told)
    }
}
