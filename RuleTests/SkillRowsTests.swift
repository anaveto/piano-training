import Foundation
import Testing

/// The page of the skills: what it says of each ability and of the check-ups, and how much of a training it shows.
@MainActor struct SkillRowsTests {
    init() { begin() }

    /// So many answers about each of these, all of today.
    private func report(_ abilities: [String]) -> SkillReport {
        SkillReport(["today": Dictionary(uniqueKeysWithValues: abilities.map { ($0, Tally(points: 50, count: 100)) })], ["today"])
    }
    private func line(_ id: String, _ share: Double, _ count: Int, away: Int = 0) -> SkillReport.Line { .init(ability: Ability(id: id), share: share, count: count, away: away) }

    nonisolated static let six = ["r.right", "r.left", "r.leap", "r.two", "r.chords", "r.offbeat"]

    @Test func ofATrainingFiveAbilitiesStandThereUntilAllAreAskedFor() {
        var rows = SkillRows(report: report(Self.six + ["h.triplets"]))
        #expect(rows.lines(.keys).count == 5 && rows.button(.keys) == "All 6")
        #expect(rows.lines(.rhythm).map(\.ability.id) == ["h.triplets"] && rows.button(.rhythm) == nil && rows.lines(.solo).isEmpty)
        rows.open = [.rhythm]
        #expect(rows.lines(.keys).count == 5)
        rows.open = [.keys]
        #expect(rows.lines(.keys).count == 6 && rows.button(.keys) == "Fewer")
    }
    @Test func fiveNeedNoButton() { #expect(SkillRows(report: report(Array(Self.six.prefix(5)))).button(.keys) == nil) }
    @Test func onesOwnPiecesAreNoAbility() { #expect(!SkillRows.subjects.contains(.passages) && SkillRows.subjects.contains(.keys) && SkillRows.subjects.count == Subject.there.count - 1) }

    @Test func anEmptyPageSaysWhy() {
        let nothing = SkillRows(report: SkillReport())
        #expect(nothing.empty(isRead: false) == "Reading…")
        #expect(nothing.empty(isRead: true) == "Nothing was played yet. What you play in any training fills this page.")
        #expect(SkillRows(report: report(["r.right"])).empty(isRead: true) == nil)
    }

    /// Of Sight reading 60 notes are needed, of Theory 15 answers; before that only how many there were. All right is never quite sure.
    @Test(arguments: [("r.right", 0.5, 100, "50% ± 10"), ("r.right", 1, 60, "100% ± 2"), ("r.right", 0.5, 59, "59 notes"), ("r.right", 1, 1, "1 note"), ("y.chords", 0.8, 15, "80% ± 21"), ("y.chords", 0.5, 14, "14 answers"), ("y.chords", 0, 1, "1 answer")])
    func howWellItGoesIsSaidOnceEnoughWasPlayed(_ id: String, _ share: Double, _ count: Int, _ said: String) {
        #expect(line(id, share, count).numbers == said)
    }
    /// It was played before the four weeks that count.
    @Test func withoutNotesInFourWeeksOnlyTheDayIsThere() {
        let own = line("r.right", 0, 0, away: 40)
        #expect(own.numbers == nil && own.when == "40 days ago")
    }
    @Test(arguments: [(0, "today"), (1, "yesterday"), (2, "2 days ago")]) func whenItWasPlayedLast(_ away: Int, _ said: String) { #expect(line("r.right", 1, 1, away: away).when == said) }

    @Test func aGapStandsBesideTheRest() {
        let gap = SkillReport.Gap(ability: Ability(id: "r.left"), share: 0.715, rest: 0.9, count: 120)
        #expect(gap.shares == "72%, otherwise 90%" && gap.counted == "120 notes")
    }
    @Test(arguments: [(0.6, 0.8, "60% → 80%", true), (0.8, 0.6, "80% → 60%", false)]) func whatChangedThisWeek(_ before: Double, _ now: Double, _ said: String, _ isBetter: Bool) {
        let change = SkillReport.Change(ability: Ability(id: "y.chords"), before: before, now: now, count: 20)
        #expect(change.shares == said && change.counted == "20 answers" && change.isBetter == isBetter)
    }
    /// "Rhythm: not practised…", but what names the thing itself stands as it is.
    @Test func aWordAboutAWholeTrainingNamesIt() {
        #expect(SkillReport.Notice(id: "rhythm", subject: .rhythm, text: "Not practised for 9 days").line == "Rhythm: not practised for 9 days")
        #expect(SkillReport.Notice(id: "h.triplets", subject: .rhythm, text: "Triplets go wrong").line == "Triplets go wrong")
    }

    // MARK: The check-up

    /// A training that was never played begins with one by itself; that is no choice here.
    @Test func whatWasNeverPlayedBeginsWithACheckUp() {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = session(.rhythm, Settings()).r.course.checkUp
        #expect(own.says == "Begins with a check-up" && own.button == nil)
    }
    @Test func aCheckUpIsAskedForAndLeftOut() {
        let course = session(.rhythm, Settings()).r.course
        #expect(course.checkUp == ("Check-up: finds the level in a few minutes", "Check up"))
        course.turnCheckUp()
        #expect(course.isPlacing && course.checkUp == ("The check-up comes first the next time", "Leave it out"))
        course.turnCheckUp()
        #expect(!course.isPlacing && course.checkUp == ("Check-up: finds the level in a few minutes", "Check up"))
    }
    /// On 25 keys no scale of two octaves in both hands fits.
    @Test func onAFewKeysTheCheckUpWaits() {
        var settings = Settings()
        (settings.keyCount, settings.mostKeys) = (25, 88)
        let own = session(.technique, settings).r.course
        #expect(own.waitsForKeys && own.checkUp == ("The check-up waits for a keyboard with more keys", nil))
    }
}
