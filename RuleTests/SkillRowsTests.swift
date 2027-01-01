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
    @Test func onesOwnPiecesARecitalAndRapidFireAreNoAbility() { #expect(Subject.there.filter { !SkillRows.subjects.contains($0) } == [.rapid, .passages, .performing]) }

    @Test func anEmptyPageSaysWhy() {
        let nothing = SkillRows(report: SkillReport())
        #expect(nothing.empty(isRead: false) == "Reading…")
        #expect(nothing.empty(isRead: true) == "Nothing was played yet. What you play in any training fills this page.")
        #expect(SkillRows(report: report(["r.right"])).empty(isRead: true) == nil)
    }

    /// Of Sight reading 60 notes are needed, of Theory 15 answers; before that only how many there were. All right is never quite sure.
    /// By Wilson's interval of 95 % (Wikipedia, Binomial proportion confidence interval): 60 of 60 may be 94 %, 12 of 15 may be 55 %, 50 of 100 may be 40 %.
    @Test(arguments: [("r.right", 0.5, 100, "50% ± 10"), ("r.right", 1, 60, "100% ± 7"), ("r.right", 0.5, 59, "59 notes"), ("r.right", 1, 1, "1 note"), ("y.chords", 0.8, 15, "80% ± 26"), ("y.chords", 0.5, 14, "14 answers"), ("y.chords", 0, 1, "1 answer")])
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

    // MARK: What trains an ability

    /// What goes wrong in one training or in music is practised by these of its items.
    @Test(arguments: [
        ("e.note.0", "60", "61"), ("e.row.3", "x3", "x4"), ("c.root.7", "7:m7", "0:7"), ("c.kind.m7", "7:m7", "7:7"), ("c.bass", "0:|4", "0:"), ("f.c.m7", "2:m7", "2:"), ("h.ratio.3v2", "3v2:0", "3v2:1"), ("h.triplets", "triplets:2", "quarters:2"),
        ("p.voicing.close", "I-V-vi-IV:close:7", "I-V-vi-IV:left:7"), ("i.way.tones", "I-V-vi-IV:tones:7", "I-V-vi-IV:scale:7"), ("l.way.left", "left:0", "roots:0"), ("m.kind.line", "line:1", "five:1"), ("t.form.run", "major:run:7", "major:octaves:7"),
        ("t.group.scales", "major:run:7", "M:run:7"), ("r.signs.0", "2:7", "2:8"), ("r.sharps.1", "2:10", "2:11"), ("r.flats.4", "2:3", "2:4")
    ]) func anAbilityIsTrainedByItsOwnItems(_ ability: String, _ item: String, _ other: String) {
        #expect(Ability(id: ability).trains(item) && !Ability(id: ability).trains(other))
    }
    /// Keys with up to three signs, and those with four and more: the last number of an item is its key, of Lead sheets its signs.
    @Test(arguments: [("p", "I-V-vi-IV:close:", 7), ("i", "I-V-vi-IV:tones:", 7), ("t", "major:run:", 7), ("l", "left:", 0)], [(0, true), (3, true), (-3, true), (4, false), (-4, false), (7, false), (-7, false)])
    func keysWithFewSignsAndWithManyAreApart(_ training: (letter: String, item: String, c: Int), _ key: (signs: Int, isFew: Bool)) {
        let item = training.item + "\(training.c + key.signs)"
        #expect(Ability(id: training.letter + ".keys.few").trains(item) == key.isFew && Ability(id: training.letter + ".keys.many").trains(item) == !key.isFew)
    }
    /// Which hand went wrong, whether the notes stood there and how even it was says nothing about what comes next.
    @Test(arguments: [("p.hand.0", "I-V-vi-IV:close:7"), ("p.shown.notes", "I-V-vi-IV:close:7"), ("i.hand.1", "I-V-vi-IV:tones:7"), ("i.shown.symbols", "I-V-vi-IV:tones:7"), ("l.hand.0", "left:0"), ("l.hand.1", "left:-3"), ("l.shown.notes", "left:3"),
                      ("t.hand.0", "major:run:7"), ("t.even", "major:run:7"), ("r.right", "2:7"), ("l", "left:0")])
    func whatIsNoMatterOfTheItemIsTrainedByNone(_ ability: String, _ item: String) { #expect(!Ability(id: ability).trains(item)) }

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
