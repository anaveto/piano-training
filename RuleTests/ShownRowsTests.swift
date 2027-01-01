import Foundation
import SwiftUI
import Testing

/// A row of the settings stands there when it has an effect, and only then.
@MainActor struct ShownRowsTests {
    init() { begin() }

    private func shows(_ name: String, _ page: String, _ change: (inout Settings) -> Void = { _ in }) -> Bool { OpenMenu(change).shows(name, page) }

    /// What the player chooses by hand has no effect while the app chooses.
    @Test(arguments: [
        ("Notes and chords by ear", "What is asked"), ("Chord notation", "Chords from"), ("Sight reading", "Level to read"), ("Sight reading", "Keys"), ("Progressions", "What is on the page"),
        ("Improvisation", "From key to key"), ("Improvisation", "Tempo"), ("Lead sheets", "Only tunes of some levels"), ("Lead sheets", "Show the notes of the chords"), ("Lead sheets", "Tempo"),
        ("Transposing at sight", "Hands"), ("Transposing at sight", "Level to read"), ("Leaving notes out", "What you have to play"), ("Leaving notes out", "Level to read"), ("Rhythm", "Exercise"), ("Rhythm", "Hands"), ("Rhythm", "Tempo"), ("Scales and exercises", "From key to key"), ("Scales and exercises", "Tempo"),
    ]) func byHandOnlyWithoutAutomatic(_ page: String, _ name: String) throws {
        let menu = OpenMenu()
        #expect(!menu.shows(name, page))
        try menu.set("Automatic", "off", page)
        #expect(menu.shows(name, page))
    }

    @Test(arguments: ["Progressions", "Improvisation", "Lead sheets", "Transposing at sight", "Rhythm", "Scales and exercises"]) func onlyWhatIsChosenIsForAutomatic(_ page: String) throws {
        let menu = OpenMenu()
        #expect(menu.shows("Only what is chosen", page))
        try menu.set("Automatic", "off", page)
        #expect(!menu.shows("Only what is chosen", page))
    }

    /// A switch and what stands under it: `isThere` at the first start, and the other way round once it was turned.
    @Test(arguments: [
        ("Notes and chords by ear", "After a miss, also ask the note that was played", "off", "Asked after", true),
        ("Notes and chords by ear", "Slow answers do not count", "off", "Slow: longer than", true),
        ("Notes and chords by ear › Intervals, chords and more", "Free tempo", "off", "Metronome by ear", false),
        ("Playing by ear", "Free tempo", "off", "Your own verdict first", false),
        ("Chord notation", "Show the notes of a new chord", "off", "Show them after", true),
        ("Chord notation", "Only chosen chords", "on", "Chosen chords", false),
        ("Sight reading", "Each passage only once", "on", "Tries in time, at most", true),
        ("Sight reading", "Bars disappear as they begin", "on", "Bars disappear earlier by", false),
        ("Sight reading", "Bars without the metronome", "2", "Bars with the metronome", false),
        ("Sight reading", "Transpose at sight", "on", "Transpose by", false),
        ("Sight reading", "Dynamics", "Off", "Signs where the music has none", true),
        ("Sight reading", "Melody louder", "Shown", "Louder by at least", false),
        ("Sight reading", "Only chosen keys", "on", "C♯m", false),
        ("Sight reading", "Your own verdict first", "on", "A mistake counts as found when you mark", false),
        ("Learn a piece", "Beat", "Free tempo", "Tempo", true),
        ("Strictness", "Uneven notes", "off", "In any case even up to", true),
        ("Strictness", "Ahead of or behind the beat", "off", "In any case on the beat up to", true),
        ("Count-off and metronome", "Ticks between slow beats", "off", "Ticks between beats below", true),
        ("Sheet music and colors", "Note colors", "off", "Say why a note is yellow or red", true),
        ("Sheet music and colors", "Cursor that moves with the music", "off", "Cursor moves", true),
        ("Breaks and messages", "Messages wait for you", "on", "A message stands for", true),
    ]) func aSwitchHasItsRows(_ page: String, _ name: String, _ said: String, _ row: String, _ isThere: Bool) throws {
        let menu = OpenMenu()
        #expect(menu.shows(row, page) == isThere)
        try menu.set(name, said, page)
        #expect(menu.shows(row, page) == !isThere)
    }

    // MARK: When something is known

    /// Of what is played, whole exercises count; of what is asked, answers.
    @Test(arguments: [("Chord notation", "A miss takes back", "Asked often until", "7 right in a row", "questions"), ("Rhythm", "An exercise under the target takes back", "Comes often until", "4 on target", "exercises")])
    func itIsCalledByWhatCounts(_ page: String, _ loss: String, _ often: String, _ known: String, _ what: String) throws {
        let menu = OpenMenu()
        #expect(menu.shows(loss, page) && menu.shows(often, page))
        #expect(try menu.says("Known after", page) == known)
        #expect(try menu.line("How often known ones come", page).about.hasPrefix("How many of the \(what) go to what is known"))
    }

    /// Scales and passages are known when they were perfect at their goal tempo: none of the counts has a say there.
    @Test(arguments: [("Scales and exercises", false), ("Learn a piece", true)]) func whereSpeedCountsNothingElseIsCounted(_ page: String, _ hasHeart: Bool) {
        let menu = OpenMenu()
        #expect(!menu.shows("Known after", page) && !menu.shows("New ones at a time, at most", page) && !menu.shows("How often known ones come", page))
        #expect(menu.shows("Order", page) && menu.shows("Back after", page) && menu.shows("Longer each time", page))
        #expect(menu.shows("By heart: all notes hidden on", page) == hasHeart)
    }

    /// Only for single notes and chords the time of each answer is kept.
    @Test(arguments: [("Notes and chords by ear", true), ("Chord notation", true), ("Notes and chords by ear › Intervals, chords and more", false), ("Playing by ear", false), ("Keys, intervals, analysis", false), ("Rhythm", false)])
    func slowAnswersWhereTheyAreTimed(_ page: String, _ isTimed: Bool) { #expect(shows("Slow answers do not count", page) == isTimed) }

    /// A miss that makes something known one to be learned leaves nothing that comes back earlier; then a slow answer alone does, where it is timed.
    @Test(arguments: [
        ("Notes and chords by ear", 1, true, "Back after a slow answer", "after a slow answer. After a mistake it is asked often anyway."), ("Notes and chords by ear", 2, true, "Back after a mistake", "after a wrong or a slow answer."),
        ("Notes and chords by ear", 2, false, "Back after a mistake", "after a wrong answer."), ("Playing by ear", 2, true, "Back after a mistake", "after a wrong answer."),
        ("Rhythm", 1, false, "Back after a mistake", "after an exercise under the target."),
    ]) func whatComesBackEarlier(_ page: String, _ slips: Int, _ judgesSlow: Bool, _ name: String, _ about: String) throws {
        let menu = OpenMenu { for rule in [\Settings.noteRule, \.byEarRule, \.rhythmRule] { ($0[keyPath: rule].slips, $0[keyPath: rule].judgeSlow) = (slips, judgesSlow) } }
        #expect(try menu.line(name, page).about.contains(about + " Usual: 1 day."))
        #expect(menu.names(page).filter { $0.hasPrefix("Back after a ") } == [name])
    }
    @Test(arguments: [("Notes and chords by ear", false), ("Playing by ear", true)]) func nothingComesBackEarlier(_ page: String, _ judgesSlow: Bool) {
        #expect(OpenMenu { ($0.noteRule.judgeSlow, $0.byEarRule.judgeSlow) = (judgesSlow, judgesSlow) }.names(page).filter { $0.hasPrefix("Back after a ") } == [])
    }

    /// The rule in a sentence: as it is at first, right twice on one day, once, nothing between, and of exercises.
    @Test(arguments: [
        ("Chord notation", 7, 2, true, "At least 2, 4, 8, 16, 32 other questions between. The last one on another day."), ("Chord notation", 2, 2, false, "At least 2 other questions between."),
        ("Chord notation", 2, 2, true, "The last one on another day."), ("Chord notation", 1, 2, true, ""), ("Chord notation", 4, 0, true, "The last one on another day."), ("Chord notation", 4, 0, false, ""),
        ("Rhythm", 4, 2, true, "At least 2, 4 other exercises between. The last one on another day."),
    ]) func theRuleInASentence(_ page: String, _ known: Int, _ distance: Int, _ nextDay: Bool, _ sentence: String) {
        let menu = OpenMenu { for rule in [\Settings.chordRule, \.rhythmRule] { ($0[keyPath: rule].known, $0[keyPath: rule].distance, $0[keyPath: rule].nextDay) = (known, distance, nextDay) } }
        #expect(menu.texts(page).filter { $0.hasPrefix("At least") || $0.hasPrefix("The last one on") } == (sentence.isEmpty ? [] : [sentence]))
    }

    /// Where the player has an own order, that one names every key and level.
    @Test func theOwnOrderDecidesTheLevelsOfTheBook() {
        #expect(shows("Next level of the book after", "Sight reading"))
        #expect(!shows("Next level of the book after", "Sight reading") { $0.keyOrder = ["C:2"] })
    }

    // MARK: The trainings

    /// The kinds of chord that are ticked count where only they come: in Automatic when it is asked for, by hand unless the most frequent ones come.
    @Test(arguments: [(true, false, false, false), (true, true, false, true), (false, false, false, true), (false, false, true, false), (true, false, true, false)]) func chosenChords(_ isAutomatic: Bool, _ isChosen: Bool, _ isFrequent: Bool, _ isThere: Bool) {
        #expect(shows("Chosen chords", "Chord notation") { ($0.autoChords, $0.autoChosen, $0.byFrequency) = (isAutomatic, isChosen, isFrequent) } == isThere)
    }

    /// Loudness that is asked for: one level, one that changes, two in turn, one hand or one voice above the other.
    @Test(arguments: [
        (nil, []), (.level, ["How loud"]), (.growing, ["Softest", "Loudest", "Each change lasts"]), (.echo, ["Softest", "Loudest", "Each lasts"]), (.right, ["Softest", "Loudest"]), (.left, ["Softest", "Loudest"]), (.top, []), (.bottom, []),
    ] as [(Drill.Loudness?, [String])]) func loudness(_ shape: Drill.Loudness?, _ rows: [String]) {
        let menu = OpenMenu { $0.playing.shade = shape.map { Shade(shape: $0) } }
        #expect(menu.names("Learn a piece").filter { ["How loud", "Softest", "Loudest", "Each change lasts", "Each lasts"].contains($0) } == rows)
    }
    @Test(arguments: [(.growing, 0, "Each change lasts", "The whole exercise"), (.growing, 4, "Each change lasts", "4 beats"), (.echo, 0, "Each lasts", "A bar"), (.echo, 1, "Each lasts", "1 beat")] as [(Drill.Loudness, Int, String, String)])
    func howLongAChangeLasts(_ shape: Drill.Loudness, _ beats: Int, _ name: String, _ said: String) throws {
        #expect(try OpenMenu { $0.playing.shade = Shade(shape: shape, beats: beats) }.says(name, "Learn a piece") == said)
    }
    /// Free again: nothing of it is kept.
    @Test func freeLoudness() throws {
        let menu = OpenMenu { $0.playing.shade = Shade(shape: .growing) }
        #expect(try menu.says("Loudness", "Learn a piece") == "Growing")
        try menu.set("Loudness", "Free", "Learn a piece")
        #expect(Store.shared.settings.playing.shade == nil)
    }

    /// Two rhythms at once are set only where they are played.
    @Test func polyrhythms() {
        let rows = ["Right hand", "Left hand", "Together in", "In turns with another one"]
        #expect(rows.allSatisfy { shows($0, "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (false, .against) } })
        #expect(!rows.contains { shows($0, "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (true, .against) } })
        #expect(!rows.contains { shows($0, "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (false, .read) } })
        #expect(shows("Its right hand", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind, $0.rhythm.switches) = (false, .against, true) })
        #expect(!shows("Its right hand", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind, $0.rhythm.switches) = (false, .against, false) })
    }

    /// A real piece has its own bars and its own other hand.
    @Test func rhythmsInRealPieces() {
        func change(_ on: Rhythm.On) -> (inout Settings) -> Void { { ($0.autoRhythm, $0.rhythm.kind, $0.rhythm.pair, $0.rhythm.on) = (false, .against, .right, on) } }
        for row in ["Together in", "In turns with another one", "App plays the other hand"] {
            #expect(shows(row, "Rhythm", change(.tap)), "\(row)")
            #expect(!shows(row, "Rhythm", change(.pieces)), "\(row)")
        }
        #expect(shows("How hard", "Rhythm", change(.pieces)) && !shows("How hard", "Rhythm", change(.tap)))
    }
    /// There the other hand keeps no beat: what was set so is both hands, and stays set for the rhythms alone.
    @Test func theHandsOfRealPieces() throws {
        let menu = OpenMenu { ($0.autoRhythm, $0.rhythm.hands, $0.rhythm.on) = (false, .beatLeft, .pieces) }
        #expect(try menu.says("Hands", "Rhythm") == "Both")
        try menu.set("Hands", "Left, beat in the right", "Rhythm")
        #expect(Store.shared.settings.rhythm.hands == .beatLeft)
        try menu.set("Played on", "Any key", "Rhythm")
        #expect(try menu.says("Hands", "Rhythm") == "Right, beat in the left")
    }
    @Test func theOtherHandWhereOneHandPlays() {
        #expect(shows("App plays the other hand", "Rhythm") { ($0.autoRhythm, $0.rhythm.hands) = (false, .right) })
        #expect(!shows("App plays the other hand", "Rhythm") { ($0.autoRhythm, $0.rhythm.hands) = (false, .both) })
    }
    /// On any key no key is asked for.
    @Test func keysOfRhythms() {
        #expect(!shows("C♯m", "Rhythm") { ($0.autoRhythm, $0.rhythm.on) = (false, .tap) })
        #expect(shows("C♯m", "Rhythm") { ($0.autoRhythm, $0.rhythm.on) = (false, .scale) })
    }
    /// What is heard first in any case needs no switch for it; Automatic has other exercises than the one that is set by hand.
    @Test func listenFirst() {
        #expect(!shows("Listen first", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (false, .echo) })
        #expect(shows("Listen first", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (true, .echo) })
        #expect(shows("Listen first", "Rhythm") { ($0.autoRhythm, $0.rhythm.kind) = (false, .read) })
    }

    /// Ways of playing that only some exercises have.
    @Test func scalesAndExercises() {
        func rows(_ change: (inout Settings) -> Void) -> Set<String> {
            Set(OpenMenu { $0.autoTechnique = false; change(&$0) }.names("Scales and exercises")).intersection(["Hands together", "Left hand's touch", "Finger that holds its key", "Chords in two parts: the second part first", "Times in each key", "Loudness"])
        }
        #expect(rows { _ in } == ["Hands together", "Left hand's touch", "Loudness"])
        #expect(rows { $0.technique.drill.hands = 0 } == ["Loudness"])
        #expect(rows { $0.technique.changes = true } == ["Hands together", "Left hand's touch"])
        #expect(rows { ($0.technique.drill.hands, $0.technique.forms) = (0, [.held]) } == ["Finger that holds its key", "Loudness"])
        #expect(rows { ($0.technique.drill.hands, $0.technique.forms) = (0, [.run, .splitLow]) } == ["Chords in two parts: the second part first", "Loudness"])
        #expect(rows { ($0.technique.drill.hands, $0.technique.isFree) = (0, true) } == ["Times in each key", "Loudness"])
    }
    @Test func theTouchOfEachHand() {
        #expect(shows("Touch", "Scales and exercises") { $0.autoTechnique = false })
        #expect(shows("Right hand's touch", "Scales and exercises") { ($0.autoTechnique, $0.technique.drill.leftTouch) = (false, .staccato) })
    }
    /// Without a beat there is no speed to push.
    @Test func noSpeedInFreeTempo() throws {
        #expect(try !OpenMenu { $0.autoTechnique = false }.line("Get faster when perfect", "Scales and exercises").isGrey)
        #expect(try OpenMenu { ($0.autoTechnique, $0.technique.isFree) = (false, true) }.line("Get faster when perfect", "Scales and exercises").isGrey)
    }

    /// Without a line to copy the app has none to play along, and the player's own one has to come.
    @Test func improvisationWithoutALineToCopy() throws {
        let menu = OpenMenu { ($0.autoSolo, $0.solo.goal, $0.solo.matches, $0.solo.frees) = (false, .own, 0, 1) }
        #expect(try menu.line("App plays the line along", "Improvisation").isGrey)
        try menu.set("Then your own line", "0", "Improvisation")
        #expect(Store.shared.settings.solo.frees == 1)
        try menu.set("Copy the line", "1", "Improvisation")
        try menu.set("Then your own line", "0", "Improvisation")
        #expect(Store.shared.settings.solo.frees == 0)
        #expect(try !menu.line("App plays the line along", "Improvisation").isGrey)
    }
    @Test func tradingFours() {
        #expect(shows("Trading fours in each key", "Improvisation"))
        #expect(!shows("Trading fours in each key", "Improvisation") { ($0.autoSolo, $0.solo.goal, $0.solo.ways) = (false, .own, [.tones]) })
        #expect(shows("Trading fours in each key", "Improvisation") { ($0.autoSolo, $0.solo.goal, $0.solo.ways) = (false, .own, [.tones, .fours]) })
    }
    /// A line of one's own belongs to "Play your own": an idea that is only copied or changed has none of its rows.
    @Test(arguments: [SoloStep.copy, .change, .manner]) func improvisationWithoutALineOfOnesOwn(_ goal: SoloStep) {
        let names = Set(OpenMenu { ($0.autoSolo, $0.solo.goal, $0.solo.ways) = (false, goal, [.tones, .fours]) }.lines("Improvisation").map(\.name))
        #expect(names.isDisjoint(with: ["Copy the line", "Then your own line", "Trading fours in each key"]) && names.contains("App plays the line along"))
    }

    /// The left hand of a lead sheet has what can be made of its symbols, under the tune that the right hand plays.
    @Test func chordsOfALeadSheet() {
        #expect(TransposingWays().nodes.first { $0.words.name == "Chords of a lead sheet" }?.also == ["Tune and bass notes", "Tune and chords", "Tune and shells", "Tune and rootless chords", "Tune and stride"])
    }

    /// Of a piece the hand is chosen where it is opened, and nobody sings beside it.
    @Test func optionsOfReadingAndOfPieces() {
        let menu = OpenMenu()
        #expect(menu.shows("App plays the singer's part", "Sight reading") && menu.shows("Hands", "Sight reading"))
        #expect(!menu.shows("App plays the singer's part", "Learn a piece") && !menu.shows("Hands", "Learn a piece"))
    }
    /// In free tempo no beat hides a bar or plays along: these rows are grey behind the gear as on the start page, and it is said why.
    @Test func optionsInFreeTempo() {
        let page = "Sight reading", menu = OpenMenu { ($0.options.hidesPlayed, $0.options.transposes) = (true, true) }
        func why() -> Bool { menu.texts(page).contains { $0.hasPrefix("In free tempo the grey rows do nothing") } }
        #expect(menu.lines(page).filter(\.isGrey).map(\.name) == [] && !why())
        #expect(menu.shows("Bars disappear earlier by", page) && menu.shows("Transpose by", page))
        Store.shared.settings.readsFree = true
        #expect(menu.lines(page).filter(\.isGrey).map(\.name) == ["Bars disappear as they begin", "Look at each exercise before it begins", "App plays the other hand", "App plays the singer's part", "Rhythm only: any key counts", "Transpose at sight"] && why())
        #expect(!menu.shows("Bars disappear earlier by", page) && !menu.shows("Transpose by", page))
    }
    /// Without the metronome it cannot fall silent.
    @Test(arguments: ["Sight reading", "Learn a piece"]) func barsWithoutTheMetronome(_ page: String) {
        #expect(shows("Bars without the metronome", page))
        #expect(!shows("Bars without the metronome", page) { $0.metronome = false })
        #expect(!shows("Bars with the metronome", page) { ($0.metronome, $0.options.silentBars, $0.playing.options.silentBars) = (false, 2, 2) })
    }

    /// By ear in free tempo nothing is judged as a whole: the player is not asked how it went, also where that is set for all trainings.
    @Test func theOwnVerdictByEar() {
        let near = "A mistake counts as found when you mark"
        #expect(!shows(near, "Playing by ear") { ($0.byEar.isFree, $0.verdictEverywhere) = (true, true) })
        #expect(shows(near, "Playing by ear") { ($0.byEar.isFree, $0.verdictEverywhere) = (false, true) })
        #expect(!shows(near, "Playing by ear") { ($0.byEar.isFree, $0.verdictEverywhere) = (false, false) })
        #expect(shows(near, "Rhythm") { ($0.byEar.isFree, $0.verdictEverywhere) = (true, true) })
    }

    /// Each training leads to what it shares with others, and to nothing that has no part in it.
    @Test(arguments: Subject.allCases) func theSameInAllTrainings(_ subject: Subject) {
        let played = ["Strictness", "Count-off and metronome", "Tempo and practice round", "Loudness signs", "Sheet music and colors", "Pedals"]
        let expected: [Subject: [String]] = [.notes: ["Strictness", "Count-off and metronome", "Sheet music and colors", "Questions", "Pedals"], .byEar: ["Strictness", "Count-off and metronome", "Sheet music and colors", "Pedals"], .chords: ["Questions", "Pedals"], .theory: ["Questions", "Pedals"], .shift: ["Questions", "Pedals"],
                                                .mistakes: ["Sheet music and colors", "Questions", "Pedals"], .rapid: ["Sheet music and colors", "Questions", "Pedals"], .performing: ["Sheet music and colors", "Pedals"],
                                                .others: ["Count-off and metronome", "Loudness signs", "Sheet music and colors", "Pedals"]]
        #expect(OpenMenu().lines(subject.title).filter { $0.section == "The same in all trainings" }.map(\.name) == (expected[subject] ?? played) + ["Rows under “Most errors”"])
    }

    // MARK: From where to where

    /// Two limits do not pass each other, and a tempo does not pass the one it grows to: what lies beyond is not taken, the last one is.
    @Test(arguments: [
        ("Automatic practice", "Easier below", "89", "88"), ("Automatic practice", "Harder above", "81", "82"), ("Automatic practice", "Other fields between two sessions of one", "7", "6"), ("Automatic practice", "Questions in a row", "2", "3"), ("Automatic practice", "Octaves, leaps and the like come after", "0", "1"), ("Automatic practice", "Shorter notes once the rest is as fast", "45", "50"),
        ("Loudness signs", "ppp", "0", "1"), ("Loudness signs", "ppp", "32", "31"), ("Loudness signs", "p", "32", "33"), ("Loudness signs", "p", "56", "55"), ("Loudness signs", "fff", "96", "97"), ("Loudness signs", "fff", "128", "127"),
        ("Tempo and practice round", "First tempo", "121", "120"), ("Rhythm", "Goal tempo for rhythms", "59", "60"), ("Scales and exercises", "The check-up begins at", "481", "480"), ("Scales and exercises", "Goal tempo for scales", "119", "120"),
        ("Improvisation", "Tempo at the very start", "121", "120"), ("Improvisation", "Fastest", "69", "70"), ("Lead sheets", "Tempo at the very start", "121", "120"), ("Lead sheets", "Fastest", "59", "60"),
        ("Transposing at sight", "Tempo at the very start", "121", "120"), ("Transposing at sight", "Fastest", "59", "60"),
    ]) func limits(_ page: String, _ name: String, _ beyond: String, _ last: String) throws {
        let menu = OpenMenu(), before = Store.shared.settings
        try menu.set(name, beyond, page)
        #expect(Store.shared.settings == before)
        try menu.set(name, last, page)
        #expect(Store.shared.settings.changes(since: before).count == 1)
    }
    /// With a beat Progressions have a tempo, too.
    @Test func theTempoOfProgressions() throws {
        let page = "Progressions", menu = OpenMenu { $0.harmony.isFree = false }, before = Store.shared.settings
        try menu.set("Fastest", "59", page)
        #expect(Store.shared.settings == before)
        try menu.set("Fastest", "60", page)
        #expect(Store.shared.settings.harmony.most == 60)
        #expect(!menu.shows("Tempo", page))
        try menu.set("Automatic", "off", page)
        #expect(menu.shows("Tempo", page))
        try menu.set("Free tempo", "on", page)
        #expect(!menu.shows("Tempo", page))
    }

    /// What a row tells as usual is what the first start has.
    @Test(arguments: Subject.allCases.map(\.title) + ["", "Notes and chords by ear › Intervals, chords and more", "Transposing at sight › Music and distances", "Automatic practice", "Home screen and daily targets", "Sound and keyboard", "Breaks and messages", "Strictness", "Count-off and metronome", "Tempo and practice round", "Loudness signs", "Sheet music and colors", "Questions"])
    func usual(_ page: String) {
        let menu = OpenMenu()
        menu.player.velocity = 49
        let wrong = menu.lines(page).filter { $0.row != nil && $0.about.contains("Usual: ") && !$0.about.hasSuffix("Usual: \($0.says).") }
        #expect(wrong.map { "\($0.name): \($0.says)" } == [])
    }

    /// The words beside a number: the smallest, one of it, more, and none.
    @Test(arguments: [
        ("Improvisation", "Copy the line", "0", "not"), ("Improvisation", "Copy the line", "1", "once"), ("Improvisation", "Copy the line", "3", "3 times"), ("Improvisation", "Then your own line", "1", "once round"), ("Improvisation", "Then your own line", "2", "2 times round"),
        ("Improvisation", "Swing", "50", "off"), ("Improvisation", "Swing", "67", "67 : 33, as in triplets"), ("Rhythm", "Swing", "67", "67 : 33, as in triplets"), ("Rhythm", "Swing", "60", "60 : 40"),
        ("Chord notation", "A miss takes back", "0", "all of them"), ("Chord notation", "A miss takes back", "2", "2 of them"), ("Chord notation", "A known chord is learned again after", "1", "1 miss"), ("Chord notation", "A known chord is learned again after", "2", "2 misses in a row"),
        ("Notes and chords by ear", "Asked after", "1", "1 other question"), ("Notes and chords by ear", "Asked after", "4", "1 to 4 other questions"), ("Keys, intervals, analysis", "Show the notes after", "1", "1 miss"), ("Keys, intervals, analysis", "Show the notes after", "2", "2 misses"),
        ("Sight reading", "Next level of the book after", "0", "0 keys"), ("Sight reading", "Next level of the book after", "15", "15 keys"), ("Sight reading", "Tries in time, at most", "1", "1 try"), ("Sight reading", "Tries in time, at most", "10", "10 tries"),
        ("Sight reading", "Bars without the metronome", "0", "none"), ("Sight reading", "Signs where the music has none", "0", "never"), ("Sight reading", "Signs where the music has none", "100", "in 100% of the exercises"),
        ("Strictness", "One mistake, not two, within", "1", "1 beat"), ("Strictness", "One mistake, not two, within", "3", "3 beats"), ("Count-off and metronome", "Count before the start", "1", "1 beat at 60"), ("Count-off and metronome", "Wait in the same key signature", "0", "0 beats"),
        ("Automatic practice", "The hard spot alone after", "0", "never"), ("Automatic practice", "The hard spot alone after", "1", "1 day without a gain"), ("Automatic practice", "Put aside after", "0", "never"), ("Automatic practice", "Put aside for", "0", "no day"), ("Automatic practice", "Put aside for", "7", "7 days"),
        ("Automatic practice", "What you know comes back for at most", "100", "no limit"), ("Automatic practice", "What you know comes back for at most", "5", "5% of the day"), ("Automatic practice", "Suggests a break after", "0", "never"), ("Automatic practice", "A session ends after", "0", "no time"), ("Automatic practice", "A session ends after", "90", "90 min"),
        ("Breaks and messages", "Suggests a break after", "0", "never"), ("Tempo and practice round", "Longest time for one exercise", "0", "no limit"),
    ]) func words(_ page: String, _ name: String, _ typed: String, _ said: String) throws {
        let menu = OpenMenu()
        try menu.set(name, typed, page)
        #expect(try menu.says(name, page) == said)
    }
}
