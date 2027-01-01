import Foundation
import Testing

/// "Default values": each button puts back what it names, and nothing that belongs to another training.
@MainActor struct FirstValuesTests {
    init() { begin() }

    struct Own: Sendable, CustomTestStringConvertible {
        let subject: Subject, paths: Set<String>
        init(_ subject: Subject, _ paths: String) { (self.subject, self.paths) = (subject, Set(paths.split(separator: " ").map(String.init))) }
        var testDescription: String { subject.title }
    }
    /// What stands behind the gear of each training and is not on its start page.
    nonisolated static let owns = [
        Own(.notes, "noteRule autoLow autoHigh autoCount autoTogether showNew askMistaken mistakenWithin noteOrder heardRule heard.first heard.exact heard.help heard.isFree heard.showNew heard.limited heard.bassLevel heard.chordLevel heard.goesBack"),
        Own(.chords, "chordRule autoFrequent autoChosen chordOrder chordHelp chordHelpAfter chordDuration chordSource inversions otherBass otherWritings omissions rootless rootLowest"),
        Own(.byEar, "byEarRule byEarOrder byEar.first byEar.exact byEar.help byEar.isFree byEar.showNew byEar.limited byEar.bassLevel byEar.chordLevel byEar.goesBack"),
        Own(.shift, "shiftRule shiftOrder shifted.first shifted.exact shifted.help shifted.isFree shifted.showNew shifted.limited shifted.bassLevel shifted.chordLevel shifted.goesBack"),
        Own(.spare, "spareRule spareOrder spare.beats spare.wrong spare.easier"),
        Own(.theory, "theoryRule theoryOrder theory.first theory.exact theory.help theory.isFree theory.showNew theory.limited theory.bassLevel theory.chordLevel theory.goesBack"),
        Own(.mistakes, "findingRule findingOrder finding"),
        Own(.rapid, "rapidRule rapidOrder rapid"),
        Own(.technique, "techniqueRule techniqueOrder technique.first technique.most technique.varied technique.opens technique.practice technique.slowest technique.pieces technique.piecesFrom"),
        Own(.harmony, "harmonyRule harmonyOrder harmony.isFree harmony.practice harmony.most harmony.step harmony.slowest harmony.varied harmony.oneKey harmony.timing harmony.drums harmony.drumming chordSource exact showsNew"),
        Own(.solo, "soloRule soloOrder solo.first solo.most solo.step solo.slowest solo.oneKey chordSource"),
        Own(.leads, "leadsRule leadsOrder leads.first leads.most leads.step leads.slowest leads.oneKey leads.timing harmony.drums harmony.drumming exact showsNew"),
        Own(.transposing, "transposingRule transposingOrder transposing.first transposing.most transposing.step transposing.slowest"),
        Own(.rhythm, "rhythmRule rhythmOrder rhythm.practice rhythm.most rhythm.slowest rhythm.step rhythm.varied rhythm.timing rhythm.share rhythm.split rhythm.judgesEvenness rhythm.bending weakHand"),
        Own(.performing, "performRule performOrder performing"),
        Own(.others, "othersRule othersOrder others.tries others.close others.loud others.steps others.slowest harmony.drums harmony.drumming"),
        Own(.fingers, "fingerRule fingerOrder fingering.count fingering.opens fingering.share fingering.most fingering.slowest fingering.rounds fingering.first fingering.ahead fingering.loose fingering.groups fingering.hides fingering.look fingering.wait"),
        Own(.passages, "passageRule passageOrder playing.practice playing.slowest playing.made playing.varied pieces.over pieces.days pieces.growth pieces.rest pieces.restGrowth pieces.slowest pieces.right pieces.section pieces.overlap pieces.start pieces.bars pieces.longer pieces.step pieces.above pieces.apart playing.within playing.heart"),
        Own(.keys, "keyRule keyOrder tempoStep slowest weakHand easyFirst autoGrades gradeSigns autoKeysChosen fitsLevels firstSteps"),
    ]

    /// Everything was changed before: the settings of this training are as at the first start, and all others as they were.
    @Test(arguments: owns) func eachTrainingGetsItsOwnBack(_ own: Own) throws {
        var before = try Settings.others()
        (before.verdictEverywhere, before.verdictIn) = (false, ["another"])
        let menu = OpenMenu { $0 = before }
        try menu.reset("Default values", own.subject.title)
        let after = Store.shared.settings
        #expect(Set(after.changes(since: before)) == own.paths)
        #expect(own.paths.intersection(after.changes(since: Settings())).isEmpty)
    }

    /// The player no longer says first how it went in this training; in the others as before.
    @Test(arguments: Subject.allCases.filter(\.hasVerdict)) func theOwnVerdictOfThisTrainingGoes(_ subject: Subject) throws {
        let menu = OpenMenu { $0.verdictEverywhere = true }
        try menu.reset("Default values", subject.title)
        #expect(Subject.allCases.filter { $0.hasVerdict && !Store.shared.settings.asksVerdict($0) } == [subject])
    }

    /// What other trainings show as well is told before it goes.
    @Test(arguments: [
        (.notes, "The other trainings"), (.byEar, "The other trainings"), (.theory, "The other trainings"), (.technique, "The other trainings"), (.transposing, "The other trainings"), (.passages, "The other trainings"),
        (.chords, "For the other trainings this goes back, too: “Most frequent in”. What they have for themselves"), (.solo, "For the other trainings this goes back, too: “Most frequent in”. What they have for themselves"),
        (.keys, "For the other trainings this goes back, too: “Weaker hand alone”. What they have for themselves"), (.rhythm, "For the other trainings this goes back, too: “Weaker hand alone”. What they have for themselves"),
        (.leads, "For the other trainings this goes back, too: “Show the notes of new exercises”, “The octave has to be right”, and “App plays the drums”. What they have for themselves"),
        (.harmony, "For the other trainings this goes back, too: “Most frequent in”, “Show the notes of new exercises”, “The octave has to be right”, and “App plays the drums”. What they have for themselves"),
        (.others, "For the other trainings this goes back, too: “App plays the drums”. What they have for themselves"), (.fingers, "The other trainings"),
    ] as [(Subject, String)]) func itSaysWhatGoes(_ subject: Subject, _ others: String) throws {
        #expect(try OpenMenu().loss("Default values", subject.title) == "The settings of “\(subject.title)” behind the gear go back to their first values, your own order too. \(others), what all trainings share, answers and progress stay.")
    }

    // MARK: The buttons of the top page

    @Test func whatAllTrainingsShare() throws {
        let shared: Set = Set("""
            push easySteps firstWait staffSize errors metronome earMetronome lineSize showsBar showsTask cursor scroll scoresBars longest countdown countWait countsFree weakBeat gap gapSame divides divideBelow divideLeast divideMost betweenBeat \
            autoAhead ahead reach shortest judgeTiming timing judgeLength length judgeRests judgeWrongKeys strict legato staccatoMost staccatoLeast longShare nextShare leastShare aloneShare repeatLift saysWhy mostEarly fermatas noteColors \
            leastPlayed yellow mistakeBeats once replayDone replayMost rightColor offColor wrongColor levels
            """.split(separator: " ").map(String.init))
        let before = try Settings.others(), menu = OpenMenu { $0 = before }
        try menu.reset("Default values of what all trainings share", "")
        let after = Store.shared.settings
        #expect(Set(after.changes(since: before)) == shared)
        #expect(shared.intersection(after.changes(since: Settings())).isEmpty)
    }

    private static let practice = "Default values of home screen, automatic practice and sound"

    @Test func homeScreenAndAutomaticPractice() throws {
        let own: Set = Set("""
            hidden homeOpen motion practiceLow practiceHigh practiceBlock practiceLength practiceWithout practiceCheckUp practiceWithoutAreas practiceNew practiceBreak practiceCard practiceBack placeShare \
            clean tries goalDays partTurns stuckTurns stuckDays otherBreak breakLength noticeHolds noticeSeconds verdictEverywhere verdictIn verdictNear \
            plan.between plan.round plan.others plan.together plan.technique plan.pieces plan.reading plan.improvising plan.ear plan.theory plan.rhythm
            """.split(separator: " ").map(String.init))
        let before = try Settings.others(), menu = OpenMenu { $0 = before }
        try menu.reset(Self.practice, "")
        let after = Store.shared.settings
        #expect(Set(after.changes(since: before)) == own)
        #expect(own.intersection(after.changes(since: Settings())).isEmpty)
    }

    /// The daily targets, and how long a pause still counts.
    @Test func theDailyTargets() throws {
        let menu = OpenMenu()
        (menu.statistics.targets, menu.statistics.idle) = (["rhythm": 20], 60)
        try menu.reset(Self.practice, "")
        #expect(menu.statistics.targets.isEmpty && menu.statistics.idle == 30)
    }

    @Test func theSoundAndItsLoudness() throws {
        let menu = OpenMenu(), player = menu.player
        (player.output, player.velocity, player.fading, player.clicksOnKeyboard) = (.keyboard, 90, 100, false)
        (player.beatLevel, player.subdivisionLevel, player.listenTempo, player.listenMetre) = (50, 40, 200, MetronomeMetre.all.last!)
        try menu.reset(Self.practice, "")
        #expect(player.output == .separate)
        #expect((player.velocity, player.fading, player.clicksOnKeyboard) == (49, 20, true))
        #expect((player.beatLevel, player.subdivisionLevel, player.listenTempo) == (100, 100, 60))
        #expect(player.listenMetre == MetronomeAudition.first.metre)
        #expect(player.resets == 1)
    }

    /// What is kept beside the settings: the check-up, the hour at which a day begins, the metronome's sound of earlier versions.
    @Test(arguments: ["checkUp", "dayBegins", MetronomeSound.defaultsKey, MetronomeLevels.legacyKey]) func whatIsKeptByItself(_ key: String) throws {
        UserDefaults.standard.set(1, forKey: key)
        try OpenMenu().reset(Self.practice, "")
        #expect(UserDefaults.standard.persistentDomain(forName: UserDefaults.name)?[key] == nil)
    }
}
