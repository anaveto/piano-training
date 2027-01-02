import Foundation
import Testing

/// The page of Improvisation: which chord is marked, what is told in words, and what is left for the ear and for the player's own verdict.
/// At 180 a minute the app plays the four chords alone (beats -28 to -12), counts twelve beats, and then come sixteen beats to copy and sixteen of one's own.
@MainActor struct SoloLookTests {
    init() { begin() }

    /// In C major alone.
    private func piece(_ way: String = "tones", _ progression: String = "I-V-vi-IV", _ more: String = "", _ besides: String = "") throws -> Soloing {
        try Soloing(saved: #"{"autoSolo":false,"gap":4,"gapSame":4\#(besides),"solo":{"progressions":["\#(progression)"],"ways":["\#(way)"],"keys":[7],"tempo":180\#(more)}}"#)
    }
    /// With the line on a staff. What was kept before version 35.12, without a word on the metronome by ear, has it off.
    private func written() throws -> Soloing { try piece("tones", "I-V-vi-IV", #","writes":true"#, #","earMetronome":false"#) }
    private func look(_ own: Soloing) throws -> SoloLook { SoloLook(trainer: own.solo, settings: own.settings, exercise: try #require(own.solo.exercise)) }
    /// Begins, and lets it go on to this beat.
    private func go(_ own: Soloing, to beat: Double) async {
        if own.solo.phase == .ready { own.solo.toggle() }
        await own.until { $0.solo.phase == .playing && $0.solo.beat == beat }
    }
    /// The chords that are marked as the present one, by their bars.
    private func now(_ look: SoloLook) -> [String] { look.chart.enumerated().flatMap { bar, cells in cells.filter(\.isNow).map { "\(bar + 1): \($0.symbol)" } } }
    /// Until the player is asked how it went.
    private func asked(_ way: String = "tones", isAstray: Bool = false) async throws -> Soloing {
        let own = try piece(way, "I-V-vi-IV", "", #","verdictEverywhere":true"#)
        (own.isExact, own.isAstray) = (!isAstray, isAstray)
        own.solo.toggle()
        await own.until { $0.solo.verdict.isAsking }
        return own
    }

    // MARK: Which chord it is

    @Test func beforeThePedalNoChordIsMarked() throws {
        let own = try piece(), look = try look(own)
        #expect(look.chart.map { $0.map(\.symbol) } == [["C"], ["G"], ["Am"], ["F"]])
        #expect(now(look) == [] && look.now == "" && look.text == " ")
        own.solo.stop()
    }

    @Test(arguments: [(-28.0, "1: C"), (-20, "3: Am"), (-13, "4: F"), (-12, "1: C"), (-1, "1: C"), (0, "1: C"), (4, "2: G"), (11.5, "3: Am"), (16, "1: C"), (28, "4: F")]) func theChordThatSoundsIsMarked(_ beat: Double, _ chord: String) async throws {
        let own = try piece()
        await go(own, to: beat)
        let look = try look(own)
        #expect(now(look) == [chord] && look.now == chord.dropFirst(3))
        own.solo.stop()
    }

    /// A blues of twelve bars: a chord that stays is named once, and the bar that sounds is marked.
    @Test func aChordThatGoesOnIsNamedOnce() async throws {
        let own = try piece("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7", #","listens":false"#)
        await go(own, to: 9)
        let look = try look(own)
        #expect(look.chart.map { $0.map(\.symbol) } == [["C7"], ["/"], ["/"], ["/"], ["F7"], ["/"], ["C7"], ["/"], ["G7"], ["F7"], ["C7"], ["G7"]])
        #expect(now(look) == ["3: /"] && look.now == "C7")
        own.solo.stop()
    }

    @Test(arguments: [(0.0, ["1: Dm7"]), (2, ["1: G7"]), (4, ["2: Cmaj7"]), (10, ["1: G7"])]) func twoChordsInABar(_ beat: Double, _ marked: [String]) async throws {
        let own = try piece("scale", "ii7*½-V7*½-Imaj7", #","listens":false"#)
        await go(own, to: beat)
        let look = try look(own)
        #expect(look.chart.map(\.count) == [2, 1] && look.chart.flatMap { $0 }.map(\.id) == [0, 1, 2])
        #expect(now(look) == marked)
        own.solo.stop()
    }

    /// In a pause the page shows where it will go on, also while that is counted off.
    @Test func inAPauseTheChordStaysWhereItGoesOn() async throws {
        let own = try piece()
        await go(own, to: 9.5)
        own.solo.toggle()
        #expect(try now(look(own)) == ["3: Am"] && look(own).text == " ")
        own.solo.toggle()
        await own.until { $0.solo.beat == 6 }
        #expect(try now(look(own)) == ["3: Am"])
        own.solo.stop()
    }

    @Test func pausedBeforeItsFirstBarNothingIsMarked() async throws {
        let own = try piece()
        await go(own, to: -27)
        own.solo.toggle()
        #expect(try now(look(own)) == [])
        own.solo.stop()
    }

    // MARK: What it says

    @Test(arguments: [(-28.0, " "), (-5, " "), (0, "Copy the line, the app plays along"), (15.5, "Copy the line, the app plays along"), (16, "Your own line now: keep going"), (31, "Your own line now: keep going")]) func itSaysWhatIsToBeDone(_ beat: Double, _ text: String) async throws {
        let own = try piece()
        await go(own, to: beat)
        #expect(try look(own).text == text)
        own.solo.stop()
    }

    /// A change of the settings takes the round away. Which one it was stands above what to do, until a key is struck.
    @Test func aRoundThatGoesIsNamed() async throws {
        let own = try piece(), words = " in C” is gone: the new settings ask for another key or another tempo"
        await go(own, to: 1)
        #expect(try look(own).gone == nil)
        var other = own.settings
        other.solo.keys = [try #require(MusicKey(rawValue: 8))]
        own.solo.adopt(other)
        await own.until { $0.solo.phase == .playing && $0.solo.beat == -2 }
        let said = try look(own).text
        #expect(said.hasPrefix("“") && said.hasSuffix(words))
        // Nobody strikes a key yet.
        await RuleTests.go(30) { own.solo.beat == 1 }
        #expect(try look(own).text == said + "\nCopy the line, the app plays along")
        own.solo.key(60, true, at: Clock.now, velocity: 80)
        #expect(try look(own).text == "Copy the line, the app plays along" && look(own).gone == nil)
        own.solo.stop()
    }
    /// Changed in a pause, it is said once the other one begins.
    @Test func aRoundThatGoesInAPause() async throws {
        let own = try piece()
        await go(own, to: 1)
        own.solo.toggle()
        var other = own.settings
        other.solo.keys = [try #require(MusicKey(rawValue: 8))]
        own.solo.adopt(other)
        #expect(try look(own).text == " " && look(own).gone == nil)
        own.solo.toggle()
        #expect(try look(own).gone != nil)
        own.solo.stop()
    }

    @Test func aloneTheLineIsCopiedWithoutTheApp() async throws {
        let own = try piece("tones", "I-V-vi-IV", #","along":false"#)
        await go(own, to: 0)
        #expect(try look(own).text == "Copy the line")
        own.solo.stop()
    }

    @Test(arguments: [0.0, 16]) func inTradingFoursTheSignSaysItAll(_ beat: Double) async throws {
        let own = try piece("fours", "ii7-V7-Imaj7*2")
        await go(own, to: beat)
        #expect(try look(own).text == " ")
        own.solo.stop()
    }

    /// Between two keys there is time to read how the last one went; what stands there is not said of the next one.
    @Test func theResultStandsUntilTheNextOneBegins() async throws {
        let own = try piece()
        own.isExact = true
        own.solo.toggle()
        await own.until { $0.solo.phase == .said }
        #expect(try look(own).text.hasPrefix("C: 100% right"))
        await go(own, to: 0)
        #expect(try look(own).text == "Copy the line, the app plays along")
        own.solo.stop()
    }

    @Test(arguments: [("tones", "I-V-vi-IV", "Copy the line, as slowly as you like"), ("fours", "ii7-V7-Imaj7*2", "You play, as slowly as you like")]) func inFreeTempoThePlayerHasAllTheTime(_ way: String, _ progression: String, _ text: String) async throws {
        let own = try piece(way, progression)
        own.isAstray = true
        own.solo.toggle()
        await own.until { $0.solo.asksDone }
        let look = try look(own)
        #expect(look.text == text && now(look) == [], "without a beat nothing marks a place")
        own.solo.stop()
    }

    /// Four bars of an idea that are copied are no turn of one's own.
    @Test func ofFoursThatAreCopiedItSaysSo() async throws {
        let own = try piece("fours", "ii7-V7-Imaj7*2", #","goal":"copy""#)
        own.isAstray = true
        own.solo.toggle()
        await own.until { $0.solo.asksDone }
        #expect(try look(own).text == "Copy the line, as slowly as you like")
        own.solo.stop()
    }

    // MARK: An idea that is copied, and what is done with it

    /// First with the app, or after it; then alone, or as the step asks.
    @Test(arguments: [("copy", 0.0, "Play it together with the app"), ("copy", 16, "Now alone"), ("change", 0, "Play it together with the app"), ("change", 16, "Change its rhythm, and keep its notes"), ("manner", 16, "Now one like it: keep going")])
    func anIdeaIsCopiedThenChanged(_ goal: String, _ beat: Double, _ text: String) async throws {
        let own = try piece("tones", "I-V-vi-IV", #","goal":"\#(goal)""#)
        await go(own, to: beat)
        #expect(try look(own).text == text && look(own).lines == 1)
        own.solo.stop()
    }
    @Test(arguments: [("", "Play it back"), (#","writes":true,"listens":false"#, "Play it")]) func withoutTheAppItIsPlayedBackOrRead(_ more: String, _ text: String) async throws {
        let own = try piece("tones", "I-V-vi-IV", #","goal":"copy","along":false"# + more, #","earMetronome":false"#)
        await go(own, to: 0)
        #expect(try look(own).text == text)
        own.solo.stop()
    }
    @Test(arguments: [("own", "Chord tones in C major", "Four chords: I V vi IV"), ("manner", "Chord tones in C major", "Play one like it · one note of each chord · Four chords: I V vi IV")])
    func theHeadingSaysWhatItIs(_ goal: String, _ title: String, _ about: String) throws {
        let own = try piece("tones", "I-V-vi-IV", #","goal":"\#(goal)","notes":\#(goal == "own" ? 3 : 1)"#)
        #expect(try look(own).title == title && look(own).about == about)
        own.solo.stop()
    }

    /// Learned by itself an idea is played from memory: while it sounds its staff is seen, once it is played back neither the staff nor the keys tell it, nor the notes that fit.
    @Test func byItselfItIsPlayedFromMemory() async throws {
        let own = try Soloing(saved: #"{"earMetronome":false,"solo":{"writes":true}}"#)
        own.solo.toggle()
        await own.until { !$0.solo.sounding.isEmpty }
        #expect(try look(own).sounding == own.solo.sounding, "what the app plays is not seen on the keys")
        await go(own, to: -6)
        #expect(try !look(own).isHidden)
        await own.until { $0.solo.beat == 0 }
        let copied = try look(own)
        #expect(copied.isHidden && copied.sounding.isEmpty && copied.fitting.strong.isEmpty)
        // In a pause it can be looked at.
        own.solo.toggle()
        #expect(try !look(own).isHidden)
        own.solo.stop()
    }
    /// What did not sound before is read from the staff the first time, and is played from memory then.
    @Test func whatDidNotSoundIsReadOnce() async throws {
        let own = try Soloing(saved: #"{"earMetronome":false,"solo":{"writes":true,"listens":false}}"#), copied = try #require(own.solo.exercise?.copied)
        await go(own, to: 0)
        #expect(try !look(own).isHidden)
        await own.until { $0.solo.beat == copied }
        #expect(try look(own).isHidden)
        own.solo.stop()
    }
    /// For a line of one's own the notes that fit are shown by itself, too.
    @Test func byItselfTheNotesThatFitStandThereForOnesOwnLine() async throws {
        let own = try Soloing(saved: #"{"earMetronome":false,"solo":{"always":"own"}}"#), copied = try #require(own.solo.exercise?.copied)
        await go(own, to: 0)
        #expect(try look(own).fitting.strong.isEmpty)
        await own.until { $0.solo.beat == copied }
        #expect(try own.stage == .own && !look(own).fitting.strong.isEmpty)
        own.solo.stop()
    }
    /// Trading fours has no line to play from memory: nothing is hidden while it is the player's turn.
    @Test func inTradingFoursNothingIsHidden() async throws {
        let own = try Soloing(saved: #"{"earMetronome":false,"soloOrder":["ii7-V7-Imaj7*2:fours:7"],"solo":{"writes":true,"always":"own"}}"#)
        try #require(own.solo.exercise?.way == .fours)
        own.solo.toggle()
        await own.until { $0.stage == .own }
        #expect(try !look(own).isHidden)
        own.solo.stop()
    }
    @Test func byHandTheStaffStays() async throws {
        let own = try piece("tones", "I-V-vi-IV", #","goal":"copy","writes":true"#, #","earMetronome":false"#)
        await go(own, to: 16)
        #expect(try !look(own).isHidden)
        own.solo.stop()
    }

    /// What was asked for is gone with a new setting: that stands above what to do in the round that came for it.
    @Test func whatIsGoneStandsAboveTheTask() async throws {
        let own = try piece()
        await go(own, to: 1)
        var other = own.settings
        other.solo.keys = [.init(rawValue: 9)]
        own.solo.adopt(other)
        await own.until { $0.solo.beat == -1 }
        await own.until { $0.solo.beat == 0 }
        let look = SoloLook(trainer: own.solo, settings: other, exercise: try #require(own.solo.exercise))
        #expect(look.text == "“Four chords in C” is gone: the new settings ask for another key or another tempo\nCopy the line, the app plays along" && look.lines == 3)
        own.solo.stop()
    }

    // MARK: Over a song

    private func song(_ way: SoloWay) throws -> (own: Soloing, song: Songs.Entry) {
        let song = try #require(Songs.order(way, .both).first)
        return (try Soloing(saved: #"{"autoSolo":false,"gap":4,"gapSame":4,"solo":{"songs":["\#(song.id)"],"ways":["\#(way.rawValue)"],"tempo":180}}"#), song)
    }
    /// The app plays the tune; then it is played as it is, and changed: half of it, or all of it.
    @Test(.enabled(if: !Songs.all.isEmpty, "this copy of the app has no songs"), arguments: [(SoloWay.half, 0.0, "Play the tune as it is"), (.half, 16, "Change it from here on: keep going"), (.varied, -4, "Play the tune as it is"), (.varied, 0, "Now change all of it: keep going"),
                                                                                       (.chorus, -4, "Play its first bars back"), (.chorus, 0, "Improvise: bar 1 of 12"), (.chorus, 9, "Improvise: bar 3 of 12")])
    func aTuneIsPlayedThenChanged(_ way: SoloWay, _ beat: Double, _ text: String) async throws {
        let (own, song) = try song(way)
        await own.until { $0.solo.phase == .ready }
        #expect(try look(own).title == song.title && look(own).about == "\(way.name) · \(song.key.full)")
        own.solo.toggle()
        await RuleTests.go(1)
        #expect(try look(own).text == (way == .chorus ? "Its first bars" : "The tune") && !look(own).isHidden)
        await go(own, to: beat)
        #expect(try look(own).text == text && look(own).isHidden)
        own.solo.stop()
    }

    /// Four bars stand in a row; of a long song five rows are seen, and the one that is played is the first of them, until the last ones are there.
    @Test func ofALongChartTheRowsAroundThePlaceAreSeen() throws {
        let own = try piece("scale", "I7*4-IV7*2-I7*2-V7-IV7-I7-V7"), look = try look(own)
        #expect(look.rows == (3, 3, 0))
        own.solo.stop()
    }
    @Test(.enabled(if: !Songs.all.isEmpty, "this copy of the app has no songs")) func ofALongSongSomeRowsAreSeen() async throws {
        let song = try #require(Songs.order(.chorus, .both).first { $0.bars >= 24 }), own = try Soloing(saved: #"{"autoSolo":false,"solo":{"songs":["\#(song.id)"],"ways":["chorus"],"length":0,"tempo":180}}"#)
        let rows = try look(own).rows
        #expect(rows.count >= 6 && rows.seen < rows.count && [3, 5].contains(rows.seen) && rows.top == 0, "\(rows)")
        own.solo.stop()
    }

    // MARK: The beats that are left

    @Test func theSignOfTheTurnCountsAlone() async throws {
        let own = try piece()
        await go(own, to: -2)
        #expect(try own.solo.turn == .soon(2) && look(own).left == nil, "it is counted twice")
        own.solo.stop()
    }
    @Test func whereNoSignStandsThePageCounts() async throws {
        let own = try piece("tones", "I-V-vi-IV", #","listens":false"#)
        await go(own, to: -2)
        #expect(try own.solo.turn == nil && look(own).left == 2)
        own.solo.stop()
    }

    // MARK: What is left for the ear

    /// "The line is on a staff … Off: you only hear it": neither the notes that fit nor the keys that sound tell it, until the line is one's own.
    @Test(arguments: [-28.0, -1, 0, 15]) func aLineThatIsOnlyHeardIsNotShown(_ beat: Double) async throws {
        let own = try piece()
        await go(own, to: beat)
        let look = try look(own)
        #expect(look.fitting.strong.isEmpty && look.fitting.light.isEmpty && look.sounding.isEmpty)
        own.solo.stop()
    }
    @Test func onAStaffItsKeysLightUp() async throws {
        let own = try written(), first = try #require(look(own).exercise.line.first)
        await go(own, to: first.on)
        let look = try look(own)
        #expect(look.sounding == [first.key])
        #expect(look.fitting.strong == [0, 4, 7])
        own.solo.stop()
    }

    /// Over C major: "only notes of the current chord", "all notes of the scale", "each new chord begins with its third".
    @Test(arguments: [("tones", [0, 4, 7], []), ("scale", [0, 4, 7], [2, 5, 9, 11]), ("guide", [4], [0, 2, 4, 5, 7, 9, 11])] as [(String, Set<Int>, Set<Int>)]) func forOnesOwnLineTheNotesThatFitAreShown(_ way: String, _ strong: Set<Int>, _ light: Set<Int>) async throws {
        let own = try piece(way)
        await go(own, to: 16)
        let fitting = try look(own).fitting
        #expect(fitting.strong == strong && fitting.light == light)
        own.solo.stop()
    }
    @Test func theyFollowTheChord() async throws {
        let own = try piece()
        await go(own, to: 20)
        #expect(try look(own).fitting.strong == [7, 11, 2])
        own.solo.stop()
    }
    @Test func switchedOffTheyAreNotShown() async throws {
        let own = try piece("scale", "I-V-vi-IV", #","shows":false"#)
        await go(own, to: 16)
        let fitting = try look(own).fitting
        #expect(fitting.strong.isEmpty && fitting.light.isEmpty)
        own.solo.stop()
    }
    /// In trading fours there is nothing to find by ear: they stand there while the app plays, too.
    @Test func inTradingFoursTheyAlwaysStandThere() async throws {
        let own = try piece("fours", "ii7-V7-Imaj7*2")
        await go(own, to: 0)
        #expect(try look(own).fitting.strong == [2, 5, 9, 0])
        own.solo.stop()
    }
    @Test func inFreeTempoNoChordHasItsNotesShown() async throws {
        let own = try written()
        own.isAstray = true
        own.solo.toggle()
        await own.until { $0.solo.asksDone }
        #expect(try look(own).fitting.strong.isEmpty)
        own.solo.stop()
    }

    // MARK: The staff

    /// The bar that is played is seen, and the line steps back once the player makes up another one.
    @Test(arguments: [(-24.0, 1, false), (0, 0, false), (9, 2, false), (16, 4, true)]) func theStaffGoesAlong(_ beat: Double, _ bar: Int, _ isPale: Bool) async throws {
        let own = try written()
        await go(own, to: beat)
        #expect(try look(own).bar == bar && look(own).isPale == isPale)
        own.solo.stop()
    }
    @Test func inAPauseTheStaffIsNotPale() async throws {
        let own = try written()
        await go(own, to: 21)
        own.solo.toggle()
        #expect(try !look(own).isPale)
        own.solo.stop()
    }

    // MARK: The player's own verdict

    /// The colour of a key would tell what the player is asked for.
    @Test func keysHaveNoColourBeforeTheVerdict() async throws {
        let own = try piece("tones", "I-V-vi-IV", "", #","verdictEverywhere":true"#), plain = try piece()
        #expect(try !look(own).tellsKeys && look(plain).tellsKeys)
        own.isAstray = true
        own.solo.toggle()
        await own.until { $0.solo.verdict.isAsking }
        own.solo.verdict.skip()
        await own.until { $0.solo.asksDone }
        #expect(try look(own).tellsKeys, "in free tempo nobody is asked")
        own.solo.stop()
        plain.solo.stop()
    }

    @Test func whatTheAppFoundIsSaidAfterTheVerdict() async throws {
        let own = try await asked()
        #expect(try look(own).text == " " && !look(own).canSkip)
        own.solo.verdict.act(.right)
        #expect(try look(own).text.hasPrefix("C: 100% right") && !look(own).canSkip)
        own.solo.stop()
    }

    /// What was said of the exercise before is not meant for this one.
    @Test func whileTheNextOneIsAskedAboutTheLastResultIsGone() async throws {
        let own = try await asked()
        own.solo.verdict.act(.right)
        own.solo.verdict.act(.middle)
        await own.until { $0.solo.verdict.isAsking }
        #expect(own.solo.report != nil)
        #expect(try look(own).text == " ")
        own.solo.stop()
    }

    @Test func aChordThatIsTappedIsMarked() async throws {
        let own = try await asked(isAstray: true)
        own.solo.verdict.act(.left)
        #expect(try look(own).chart.flatMap { $0 }.allSatisfy { !$0.isMarked && $0.fault == nil })
        own.solo.verdict.mark(try look(own).chart[1][0].place)
        #expect(try look(own).chart.flatMap { $0 }.map(\.isMarked) == [false, true, false, false])
        own.solo.verdict.act(.right)
        #expect(try look(own).chart.flatMap { $0 }.map(\.said) == ["red", "red", "red", "red"])
        own.solo.stop()
    }

    @Test(arguments: [(nil, ""), (.off, "yellow"), (.wrong, "red")] as [(Mark?, String)]) func theColourOfAChordIsSaidInAWord(_ fault: Mark?, _ word: String) {
        #expect(SoloLook.Cell(id: 0, symbol: "C", isNow: false, isMarked: false, fault: fault, place: .init(note: 0)).said == word)
    }

    // MARK: The buttons

    /// After "Skip" the next one waits where this one did.
    @Test func skippedInAPauseTheNextOneBegins() async throws {
        let own = try piece()
        var begun = 0
        await go(own, to: 1)
        #expect(try look(own).canSkip)
        try look(own).skip { begun += 1 }
        #expect(begun == 0 && own.solo.phase == .playing && own.solo.beat < 0, "it runs already")
        own.solo.toggle()
        try look(own).skip(.hard) { begun += 1 }
        #expect(begun == 1 && Notices.shared.open?.id == "level", "nothing is said of what was too hard")
        own.solo.stop()
        #expect(try !look(own).canSkip)
    }

    /// Left in its sixth bar: the staff of the next one stands at its first bar.
    @Test func skippedInAPauseTheStaffBeginsAnew() async throws {
        let own = try written()
        await go(own, to: 21)
        own.solo.toggle()
        try #require(try look(own).bar == 5)
        own.solo.skip()
        #expect(try own.solo.phase == .ready && own.solo.from == -28 && look(own).bar == 0)
        own.solo.stop()
    }

    @Test func onceMoreItComesFromItsBeginning() async throws {
        let own = try piece()
        var begun = 0
        await go(own, to: 9)
        own.solo.toggle()
        try look(own).onceMore { begun += 1 }
        #expect(try begun == 1 && own.solo.from == -28 && now(look(own)) == [])
        own.solo.stop()
    }

    /// The pedal pauses until the whole line was played; then it says that the round is over.
    @Test func doneIsOfferedInFreeTempoAlone() async throws {
        let own = try piece()
        own.isAstray = true
        #expect(try look(own).done == nil)
        own.solo.toggle()
        await own.until { $0.solo.phase == .said }
        // The hands stay off the keys from here on.
        await RuleTests.go(60) { own.solo.asksDone }
        let done = try #require(look(own).done)
        #expect(done.keys == own.settings[act: .done] && !done.isPedal)
        let line = try #require(own.solo.exercise).line
        for note in line {
            #expect(try look(own).done?.isPedal == false)
            own.solo.key(note.key, true, at: Clock.now, velocity: 60)
            own.solo.key(note.key, false, at: Clock.now, velocity: 0)
        }
        #expect(try !line.isEmpty && look(own).done?.isPedal == true)
        own.solo.stop()
    }
}

/// The keyboard on the page of Improvisation.
@MainActor struct KeysLookTests {
    init() { begin() }

    @Test func fourOctavesFromC3() {
        #expect(KeysLook.whites.count == 29 && KeysLook.whites.first == 48 && KeysLook.whites.last == 96)
        #expect(KeysLook.blacks.count == 20)
        #expect(KeysLook.blacks.prefix(5).map(\.key) == [49, 51, 54, 56, 58] && KeysLook.blacks.prefix(5).map(\.place) == [0, 1, 3, 4, 5])
        #expect(KeysLook.blacks.last?.key == 94)
    }

    /// The finger's own key before all others, then what the app plays; the rest by its name in every octave.
    @Test(arguments: [(60, .pressed), (64, .sounding), (72, .strong), (76, .strong), (62, .light), (86, .light), (61, .plain)] as [(Int, KeysLook.Look)]) func eachKeyShowsWhatMattersMost(_ key: Int, _ look: KeysLook.Look) {
        #expect(KeysLook(strong: [0, 4], light: [0, 2, 4], pressed: [60], sounding: [60, 64]).look(key) == look)
    }
}
