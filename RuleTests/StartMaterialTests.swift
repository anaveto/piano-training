import Foundation
import Testing

/// What may be chosen on the pages before Progressions, Lead sheets, Rhythm and Technique, and what a tap there makes of it.
@MainActor struct StartMaterialTests {
    init() { begin() }

    // MARK: Progressions

    private func row(_ group: Progression.Group = .blues) -> ProgressionRow { ProgressionRow(group, .both) }

    @Test func eachGroupHasItsProgressionsAndNoOthers() {
        #expect(Progression.Group.allCases.allSatisfy { group in !row(group).all.isEmpty && row(group).all.allSatisfy { $0.group == group } })
        #expect(Progression.Group.allCases.reduce(0) { $0 + row($1).all.count } == Progression.all.count)
    }
    /// "I V vi IV" is in 78 of a thousand songs, "I IV V I" in 134.
    @Test func theMostFrequentOneOfAGroupComesFirst() throws {
        let titles = ProgressionRow(.major, .songs).all.map(\.title)
        #expect(titles.first == "I IV V I")
        #expect(try #require(titles.firstIndex(of: "I IV V I")) < #require(titles.firstIndex(of: "I V vi IV")))
    }
    @Test func theButtonChoosesAllOfAGroup() {
        let row = row(), other = ProgressionRow(.jazz, .both).all[0].id
        #expect(row.button([]) == "All" && row.button([row.all[0].id, other]) == "All")
        #expect(row.turned([row.all[0].id, other]) == Set(row.all.map(\.id)).union([other]))
    }
    @Test func aGroupThatIsChosenWholeIsTakenOutWhole() {
        let row = row(), other = ProgressionRow(.jazz, .both).all[0].id, all = Set(row.all.map(\.id)).union([other])
        #expect(row.button(all) == "None")
        #expect(row.turned(all) == [other])
    }
    @Test(arguments: [("I V vi IV", "Four chords: I V vi IV"), ("I V vi iii IV I IV V", "Pachelbel's canon: I V vi iii IV I IV V"), ("I IV V I", "I IV V I")]) func whatStandsOnTheButtonOfAProgression(_ title: String, _ said: String) throws {
        #expect(try #require(Progression.all.first { $0.title == title }).chip == said)
    }
    /// There is no room for both on one button.
    @Test func aLongProgressionGoesByItsNameAlone() {
        let long = Progression.all.filter { $0.title.count > 24 }
        #expect(long.contains { $0.name != nil } && long.allSatisfy { $0.chip == $0.name ?? $0.title })
    }

    /// On both pages that offer it, from whichever it is removed.
    @Test func aLeftHandThatIsRemovedIsChosenNowhere() throws {
        var own = Settings()
        (own.harmony.own, own.harmony.chosenOwn, own.leads.accompaniment) = (try ["a", "b"].map(hand), "a", "a")
        own.remove(own.harmony.own[0])
        #expect(own.harmony.own.map(\.id) == ["b"] && own.harmony.chosenOwn == nil && own.leads.accompaniment == nil)
    }
    @Test func theChosenLeftHandStaysWhenAnotherOneIsRemoved() throws {
        var own = Settings()
        (own.harmony.own, own.harmony.chosenOwn, own.leads.accompaniment) = (try ["a", "b"].map(hand), "a", "a")
        own.remove(own.harmony.own[1])
        #expect(own.harmony.own.map(\.id) == ["a"] && own.harmony.chosenOwn == "a" && own.leads.accompaniment == "a")
    }
    private func hand(_ id: String) throws -> Accompaniment { try JSONDecoder().decode(Accompaniment.self, from: Data(#"{"id":"\#(id)","name":"Waltz, bar 3","ticks":1920,"strokes":[]}"#.utf8)) }

    // MARK: Lead sheets

    private func book() throws -> LeadBook {
        func tune(_ id: String, _ title: String, _ by: String, _ year: String?, _ styles: [String]) -> [String: Any] {
            var own: [String: Any] = ["id": id, "title": title, "by": by, "styles": styles, "from": "a test", "minor": false, "extracts": [Any]()]
            own["year"] = year
            return own
        }
        let tunes = [tune("1", "Tune 10", "Ada Éclair", "1931", ["Jazz"]), tune("2", "Tune 9", "Ben Stone", nil, ["Folk", "Jazz"]), tune("3", "A clear day", "", "1902", ["Folk"]), tune("4", "Zebra", "", nil, ["Latin"])]
        let file = scratch.appending(path: "\(UUID().uuidString).leads")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try ((JSONSerialization.data(withJSONObject: tunes) as NSData).compressed(using: .lzma) as Data).write(to: file)
        return LeadBook([file])
    }
    private func found(_ search: String = "", _ styles: Set<String> = []) throws -> [String] {
        var own = Leads()
        own.styles = styles
        return try book().found(own, search).map(\.title)
    }

    /// The ninth before the tenth, as a person counts.
    @Test func allTunesComeByTheirTitles() throws { #expect(try found() == ["A clear day", "Tune 9", "Tune 10", "Zebra"]) }
    @Test(arguments: [(["Folk"], ["A clear day", "Tune 9"]), (["Jazz", "Latin"], ["Tune 9", "Tune 10", "Zebra"]), (["Polka"], [])] as [(Set<String>, [String])]) func onlyTunesOfTheChosenStyles(_ styles: Set<String>, _ titles: [String]) throws {
        #expect(try found("", styles) == titles)
    }
    /// Without regard to capitals and accents, in the title or the name of who made it.
    @Test(arguments: [("tune", ["Tune 9", "Tune 10"]), ("stone", ["Tune 9"]), ("eclair", ["Tune 10"]), ("clear", ["A clear day"]), ("polka", [])]) func aTuneIsFoundByItsTitleOrByWhoMadeIt(_ search: String, _ titles: [String]) throws {
        #expect(try found(search) == titles)
    }
    @Test func theSearchGoesThroughTheChosenStylesAlone() throws { #expect(try found("tune 1", ["Folk"]) == []) }
    @Test func underATuneStandsWhatIsKnownOfIt() throws {
        #expect(try book().tunes.map(\.byline) == ["Ada Éclair, 1931", "Ben Stone", "1902", ""])
    }
    @Test(arguments: [(0, "–"), (1, "1♯"), (7, "7♯"), (-1, "1♭"), (-7, "7♭")]) func aKeyByItsSigns(_ sharps: Int, _ said: String) { #expect(Leads.chip(sharps) == said) }

    // MARK: Rhythm

    @Test(arguments: [(3, 2, 1), (8, 3, 1), (11, 12, 4), (22, 12, 4)]) func aPolyrhythmIsTakenWithItsTime(_ right: Int, _ left: Int, _ beats: Int) {
        var own = Rhythm()
        own.ratio = Ratio(right: 5, left: 4, beats: 2)
        own.take(Ratio(right: right, left: left))
        #expect(own.ratio == Ratio(right: right, left: left, beats: beats))
    }
    /// However many beats it lasts.
    @Test func oneOfTheButtonsIsLitForThePolyrhythmThatIsChosen() {
        var own = Rhythm()
        own.ratio = Ratio(right: 3, left: 4, beats: 3)
        #expect(Rhythm.pairs.filter(own.isOn).map(\.name) == ["3 against 4"])
        own.ratio = Ratio(right: 3, left: 7)
        #expect(!Rhythm.pairs.contains(where: own.isOn))
    }
    @Test func thePolyrhythmsOnTheButtons() {
        #expect(Rhythm.pairs.map(\.id) == ["3v2", "2v3", "4v3", "3v4", "5v3", "3v5", "5v4", "4v5", "7v4", "4v7", "8v3", "3v8", "11v12", "22v12"])
    }

    /// In a real piece there is no beat to keep: the other hand has its own notes.
    @Test(arguments: [(Rhythm.Hands.right, Rhythm.Hands.right), (.left, .left), (.beatLeft, .both), (.beatRight, .both), (.both, .both)]) func theHandsInARealPiece(_ chosen: Rhythm.Hands, _ shown: Rhythm.Hands) {
        var own = Rhythm()
        own.hands = chosen
        #expect(own.handsInPiece == shown)
    }

    private func foot(_ change: (inout Rhythm) -> Void) -> [String] {
        let menu = OpenMenu { own in
            own.autoRhythm = false
            (own.rhythm.kind, own.rhythm.on, own.rhythm.ratio) = (.against, .pieces, Ratio(right: 11, left: 12))
            change(&own.rhythm)
        }
        return menu.startTexts(RhythmWays(level: 3)).filter { $0.hasPrefix("No real piece") }
    }
    @Test(arguments: [(Rhythm.Hands.both, "No real piece here has 11 against 12."), (.right, "No real piece here has 11 against 12 in the right hand."), (.left, "No real piece here has 11 against 12 in the left hand.")]) func whatNoRealPieceHasIsSaid(_ hands: Rhythm.Hands, _ said: String) {
        #expect(foot { $0.pair = hands } == [said])
    }
    @Test func awayFromRealPiecesNothingLacks() { #expect(foot { $0.on = .tap } == []) }
    @Test(arguments: [([], nil), (["Triplets"], "No real piece here has Triplets in the left hand."), (["Triplets", "Eighths"], "No real piece here has Triplets or Eighths in the left hand."),
                      (["Ties", "Triplets", "Eighths"], "No real piece here has Ties, Triplets or Eighths in the left hand.")] as [([String], String?)]) func severalThatLackAreNamedInOneSentence(_ names: [String], _ said: String?) {
        #expect(Rhythm.lacking(names, hand: 1) == said)
    }

    private func lists(_ change: (inout Settings) -> Void, isAll: Bool = false) -> RhythmLists {
        var own = Settings()
        change(&own)
        return own.rhythmLists(isAll: isAll)
    }
    /// By itself the app chooses; what it may take is asked once the player wants to say it.
    @Test func automaticAsksForRhythmsOnlyWhereThePlayerChooses() {
        #expect(lists { ($0.autoRhythm, $0.rhythm.chosen) = (true, false) } == RhythmLists(skills: false, ratios: false, metres: false))
        #expect(lists { ($0.autoRhythm, $0.rhythm.chosen) = (true, true) } == RhythmLists(skills: true, ratios: true, metres: false))
    }
    @Test(arguments: [(Rhythm.Kind.read, true), (.echo, true), (.against, false)]) func withoutAutomaticTheListsGoWithTheExercise(_ kind: Rhythm.Kind, _ shown: Bool) {
        #expect(lists { ($0.autoRhythm, $0.rhythm.chosen, $0.rhythm.kind) = (false, true, kind) } == RhythmLists(skills: shown, ratios: false, metres: shown))
    }
    @Test func inTheMenuAllListsStand() {
        #expect(lists({ ($0.autoRhythm, $0.rhythm.chosen) = (true, false) }, isAll: true) == RhythmLists(skills: true, ratios: true, metres: true))
    }

    @Test func aMetreOfOnesOwnIsThereAndChosen() {
        var own = Rhythm()
        own.add(Metre([3, 4], 16))
        #expect(own.own == [Metre([3, 4], 16)] && own.metres == [Metre([3, 4], 16)])
        #expect(own.allMetres.first == Metre([4], 4) && own.allMetres.last == Metre([3, 4], 16))
    }
    @Test(arguments: [Metre([3, 3], 8), Metre([3, 4], 16)]) func aMetreThatIsThereIsOnlyChosen(_ metre: Metre) {
        var own = Rhythm()
        own.own = [Metre([3, 4], 16)]
        own.add(metre)
        #expect(own.own == [Metre([3, 4], 16)] && own.metres == [metre])
    }
    @Test func onesOwnMetresAreRemovedAndTheUsualOnesStay() {
        var own = Rhythm()
        (own.own, own.metres) = ([Metre([3, 4], 16)], [Metre([3, 4], 16), Metre([3, 3], 8)])
        own.removeOwn()
        #expect(own.own.isEmpty && own.metres == [Metre([3, 3], 8)])
    }
    @Test func aMetreIsReadWhileItIsPutTogether() {
        #expect(Metre([], 8).draft == "Tap the groups")
        #expect(Metre([2, 3], 8).draft == "5/8 (2+3)")
    }
    /// 20 beats take one group more, 21 none.
    @Test(arguments: [([], false), ([4, 4, 4, 4, 4], false), ([4, 4, 4, 4, 3, 2], true)] as [([Int], Bool)]) func aMetreEndsSomewhere(_ groups: [Int], _ isFull: Bool) { #expect(Metre(groups, 8).isFull == isFull) }

    // MARK: Technique

    /// A chord has no double thirds, and a bass pattern goes under chord changes alone.
    @Test func onlyWhatGoesWithTheNotesIsLit() {
        var own = Technique()
        own.materials = []
        #expect(own.possible.isEmpty)
        own.materials = ["major"]
        #expect(own.possible.isSuperset(of: [.run, .thirds, .five, .reach]) && !own.possible.contains(.boogie) && !own.possible.contains(.full))
        own.materials = [Material.all.first(where: \.isChord)!.id]
        #expect(own.possible.contains(.tremolo) && !own.possible.contains(.thirds))
        own.materials.insert("major")
        #expect(own.possible.isSuperset(of: [.tremolo, .thirds]))
    }
    @Test func onesOwnPatternsStandBetweenTheShortOnesAndHanon() {
        var own = Technique()
        own.patterns = ["h1", "p13", "p531", "p2413", "nonsense"]
        let ids = own.allPatterns.map(\.id)
        #expect(ids.prefix(Pattern.short.count) == ["p13", "p14", "p16", "p123", "p1234", "p1235", "p1353", "p1324", "p12131415"])
        #expect(ids.dropFirst(Pattern.short.count).prefix(3) == ["p2413", "p531", "h1"])
        #expect(ids.count == Pattern.short.count + 2 + 30)
    }
    /// Always four: the one that was chosen first makes room.
    @Test func aFifthNoteTakesThePlaceOfTheFirst() {
        var own = Technique()
        own.drill.four = [1, 2, 3, 5]
        own.take(note: 8)
        #expect(own.drill.four == [2, 3, 5, 8])
        own.take(note: 3)
        #expect(own.drill.four == [2, 3, 5, 8])
    }
    @Test(arguments: [("1 3 2 4", "1 3 2 4"), ("1,3,2,4", "1 3 2 4"), ("1-3-2-4", "1 3 2 4"), ("1324", "1 3 2 4"), ("19", "1 9"), ("1234567891234567", "1 2 3 4 5 6 7 8 9 1 2 3 4 5 6 7")]) func aPatternAsItIsTyped(_ typed: String, _ name: String) {
        #expect(Pattern.typed(typed)?.name == name)
    }
    @Test(arguments: ["", " ", "1", "1 0 2", "1 a 2", "12345678912345678"]) func whatIsNoPatternCannotBeAdded(_ typed: String) { #expect(Pattern.typed(typed) == nil) }
}
