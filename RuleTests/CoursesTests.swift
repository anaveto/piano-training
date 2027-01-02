import Foundation
import Testing

/// The home screen: which trainings it shows and where, what Automatic practice goes through, and what is said of a training that is left out.
@MainActor struct CoursesTests {
    let folder = scratch.appending(path: UUID().uuidString)
    init() { begin() }

    /// Only these come in Automatic practice.
    private func only(_ subjects: [Subject], _ change: (inout Settings) -> Void = { _ in }) -> Settings {
        var settings = Settings()
        settings.practiceWithout = Set(Subject.allCases.filter { !subjects.contains($0) }.map(\.rawValue))
        change(&settings)
        return settings
    }
    /// Major scales in no major key: nothing goes with that.
    private func nothing(_ settings: inout Settings) { (settings.technique.chosen, settings.technique.materials, settings.technique.keys) = (true, ["major"], Set(MusicKey.minor)) }
    /// One run over two octaves in D major, which does not lie on 25 keys.
    private func tooWide(_ settings: inout Settings) {
        (settings.keyCount, settings.mostKeys) = (25, 25)
        (settings.technique.chosen, settings.technique.materials, settings.technique.forms, settings.technique.keys) = (true, ["major"], [.run], Set(MusicKey.major.filter { $0.rawValue == 9 }))
    }
    private func addPassage() -> String {
        var work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")]), source: .hand)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<2)]
        Pieces.shared.save(work)
        return work.id + "/1"
    }

    @Test(arguments: Subject.allCases) func eachTrainingHasItsOwnProgress(_ subject: Subject) {
        #expect(Courses(Settings(), folder)[subject].subject == subject)
    }

    /// On the page "Areas": what waits for another training says for which one, and everything else what it has reached itself.
    @Test func eachAreaSaysWhereItStands() {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings(), courses = Courses(settings, folder), states = AreaStates(courses, settings)
        func said(_ subject: Subject) -> Set<String> { Set(courses[subject].parts.map { states[Area(subject: subject, part: $0)] }) }
        #expect(said(.notes) == ["check-up first"] && said(.chords) == ["check-up first"])
        #expect(said(.shift) == ["after Playing by ear"] && said(.harmony) == ["after Chord notation"])
        #expect(states[Area(subject: .solo, part: SoloWay.few.rawValue)] == "when all else had its turn")
        #expect(said(.rhythm).isSubset(of: ["check-up first", "not begun"]))
    }

    /// A switch on the page "Areas" holds in Automatic practice: there its exercises do not come, and in the training itself they still do, whichever way it was switched before.
    @Test func anAreaThatIsOff() {
        var settings = Settings()
        let courses = Courses(settings, folder), all = courses.rhythm.path, part = courses.rhythm.parts[1], own = courses.rhythm.members[part] ?? []
        #expect(!own.isEmpty && own.count < all.count)
        func path(_ isOff: Bool, _ isAutomatic: Bool) -> [String] {
            settings.practiceWithoutAreas = isOff ? [Area(subject: .rhythm, part: part).id] : []
            settings.leavesAreas = isAutomatic
            courses.adopt(settings)
            #expect(courses.rhythm.settings.practiceWithoutAreas == settings.practiceWithoutAreas)
            return courses.rhythm.path
        }
        #expect(path(true, false) == all)
        #expect(path(true, true) == all.filter { !own.contains($0) })
        #expect(path(false, true) == all)
        #expect(path(true, true).count == all.count - own.count)
        #expect(path(true, false) == all && path(false, false) == all)
    }

    @Test(arguments: Subject.allCases) func aChangeReachesEveryTraining(_ subject: Subject) {
        let courses = Courses(Settings(), folder)
        var other = Settings()
        other.practiceBack = 65
        courses.adopt(other)
        #expect(courses[subject].settings.practiceBack == 65)
    }

    // MARK: Automatic practice

    /// At the very first start: all but Pieces, of which there are none.
    @Test func atFirstItGoesThroughEverythingButPieces() {
        let courses = Courses(Settings(), folder), all = courses.all(Settings(), hasTunes: true, hasMusic: true)
        #expect(Set(all.keys) == [.notes, .byEar, .chords, .harmony, .theory, .rhythm, .technique, .solo, .transposing, .leads, .keys, .spare, .shift, .mistakes, .performing, .fingers, .others, .rapid])
        #expect(all.allSatisfy { $0.value === courses[$0.key] })
        #expect(courses.notices(Settings(), lost: []) == [])
    }

    @Test(arguments: [(true, false, [Subject.keys, .spare, .mistakes, .performing, .fingers, .others]), (false, true, [.leads])]) func whatThereIsNoMusicForDoesNotCome(_ hasTunes: Bool, _ hasMusic: Bool, _ missing: [Subject]) {
        let courses = Courses(Settings(), folder), all = courses.all(Settings(), hasTunes: hasTunes, hasMusic: hasMusic)
        #expect(Set(Subject.allCases).subtracting(all.keys) == Set(missing + [.passages]))
    }

    /// Where nobody says what there is, it is what this app has.
    @Test(.enabled(if: Library.isThere && LeadBook.isThere, "this copy of the app has no pieces")) func whatTheAppHasMusicForComes() {
        #expect(Set(Courses(Settings(), folder).all(Settings()).keys).isSuperset(of: [.keys, .spare, .leads]))
    }

    @Test func aTrainingThatIsSwitchedOffDoesNotCome() {
        let courses = Courses(Settings(), folder)
        #expect(Set(courses.all(only([.theory, .rhythm])).keys) == [.theory, .rhythm])
    }

    @Test func bitsOfPiecesComeOnceThereAreSome() {
        let part = addPassage(), courses = Courses(Settings(), folder)
        #expect(courses.all(only([.passages])).keys.first == .passages)
        #expect(courses.all(only([.passages]) { $0.practiceWithoutAreas = [Area(subject: .passages, part: part).id] }).isEmpty)
        #expect(courses.all(only([])).isEmpty)
    }

    /// The button says with what it begins, and why.
    @Test func theButtonSaysWithWhatItBegins() {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = only([.theory]), offer = Courses(settings, folder).offer(settings)
        #expect(offer == .init(isOpen: true, words: "Keys, intervals, analysis. Check-up: finds where to begin"))
    }

    @Test func withNothingToGoThroughItDoesNotOpen() {
        let settings = only([])
        #expect(Courses(settings, folder).offer(settings) == .init(isOpen: false, words: nil))
    }

    // MARK: What is left out is said

    /// Beside another training Automatic practice goes through that one alone; by itself there is none.
    @Test(arguments: [([Subject.technique, .theory], true), ([.technique], false)]) func aChoiceThatHoldsNothingIsLeftOut(_ subjects: [Subject], _ isOpen: Bool) {
        let settings = only(subjects, nothing), courses = Courses(settings, folder)
        #expect(courses.notices(settings, lost: []) == ["Left out of Automatic practice, because nothing goes with what is chosen there: Scales and exercises"])
        #expect(Set(courses.all(settings).keys) == Set(subjects).subtracting([.technique]))
        #expect(courses.offer(settings).isOpen == isOpen)
    }

    /// Sight reading has a choice of its own: no music at all.
    @Test func allThatAreLeftOutAreNamed() {
        let settings = only([.keys, .technique]) { nothing(&$0); $0.reading.chosen = [] }, courses = Courses(settings, folder)
        #expect(courses.empty(settings) == [.keys, .technique])
        #expect(courses.notices(settings, lost: []) == ["Left out of Automatic practice, because nothing goes with what is chosen there: Sight reading · Scales and exercises"])
        #expect(courses.all(settings, hasMusic: true).isEmpty)
    }

    @Test func whatNeedsMoreKeysSaysSo() async {
        let settings = only([.technique, .theory], tooWide)
        await known(.technique, settings.technique.items, on: settings.room)
        let courses = Courses(settings, folder)
        #expect(courses.notices(settings, lost: []) == ["Left out of Automatic practice until a keyboard with more keys is connected: Scales and exercises"])
        #expect(Set(courses.all(settings).keys) == [.theory])
    }

    /// Both reasons at once, each in a line of its own, after what could not be read.
    @Test func eachReasonHasItsLine() async {
        let settings = only([.keys, .technique]) { tooWide(&$0); $0.reading.chosen = [] }
        await known(.technique, settings.technique.items, on: settings.room)
        let lines = Courses(settings, folder).notices(settings, lost: ["Could not be read: the settings."])
        #expect(lines.count == 3 && lines[0] == "Could not be read: the settings.")
        #expect(lines.dropFirst().map { $0.components(separatedBy: ": ").last } == ["Sight reading", "Scales and exercises"])
    }

    /// Off in the settings, or without a piece: nothing is missing.
    @Test func nothingIsSaidOfWhatIsOffAnyway() {
        let settings = only([.theory, .passages], nothing)
        #expect(Courses(settings, folder).notices(settings, lost: []) == [])
    }

    // MARK: The cards

    @Test func eachTrainingStandsUnderItsCategory() {
        #expect(Category.allCases.map { $0.places.map(\.title) } == [
            ["Sight reading", "Leaving notes out", "Lead sheets", "Transposing at sight", "Sight Reading Factory", "Piano Marvel"], ["Notes and chords by ear", "Rapid fire by ear", "Playing by ear", "Transposing by ear", "Finding mistakes"], ["Chord notation", "Progressions", "Keys, intervals, analysis"],
            ["Scales and exercises", "Fingering", "Rhythm"], ["Improvisation", "Playing with others", "Free play"], ["Learn a piece", "Performing", "Repertoire"] + (Performances.isThere ? ["Great performances"] : [])])
    }

    @Test func aSwitchedOffTrainingLeavesItsCard() {
        var settings = Settings()
        settings.hidden = ["rhythm", "factory", "freePlay", "repertoire", "performances"]
        #expect(Category.technique.places(settings) == [.training(.technique), .training(.fingers)])
        #expect(!Category.reading.places(settings).contains(.site(.factory)))
        #expect(Category.music.places(settings) == [.training(.solo), .training(.others)])
        #expect(Category.pieces.places(settings) == [.training(.passages), .training(.performing)])
        #expect(settings.shown == Subject.there.filter { $0 != .rhythm })
    }

    /// Pieces, the longer card, stands under the shorter one where there are three columns.
    @Test(arguments: [(1, ["Reading", "Listening", "Theory", "Technique", "Making music", "Pieces"]), (2, ["Reading", "Listening", "Theory", "Technique", "Making music", "Pieces"]), (3, ["Reading", "Listening", "Theory", "Technique", "Pieces", "Making music"])])
    func theCardsHaveTheirOrder(_ columns: Int, _ names: [String]) {
        #expect(Category.cards(Settings(), columns: columns).map(\.rawValue) == names)
    }

    @Test(arguments: [2, 3]) func aCardWithNothingOnItGoes(_ columns: Int) {
        var settings = Settings()
        settings.hidden = ["solo", "others", "freePlay"]
        #expect(Category.cards(settings, columns: columns).map(\.rawValue) == ["Reading", "Listening", "Theory", "Technique", "Pieces"])
    }

    @Test(arguments: [(359.0, false, 1), (360, false, 2), (799, false, 2), (800, false, 3), (699, true, 1), (700, true, 2), (1200, true, 2)]) func asManyColumnsAsThereIsRoomFor(_ width: Double, _ isLarge: Bool, _ count: Int) {
        #expect(Category.columns(width, isLarge: isLarge) == count)
    }

    /// The cards go from left to right, and then below the first ones.
    @Test(arguments: [(1, [[0, 1, 2, 3, 4, 5]]), (2, [[0, 2, 4], [1, 3, 5]]), (3, [[0, 3], [1, 4], [2, 5]]), (4, [[0, 4], [1, 5], [2], [3]])]) func theCardsGoFromLeftToRight(_ count: Int, _ columns: [[Int]]) {
        let all = Array(Category.allCases.prefix(6))
        #expect((0..<count).map { Category.column($0, of: count, all) } == columns.map { $0.map { all[$0] } })
    }

    /// What was opened stays so at the next start, and what was closed too.
    @Test func theNumbersStayAsTheyWereLeft() throws {
        var settings = Settings()
        #expect(settings.homeOpen.isEmpty)
        settings.open("week", true)
        settings.open("weakest", true)
        settings.open("weakest", false)
        #expect(try Settings(saved: JSONEncoder().encode(settings)).homeOpen == ["week"])
    }

    // MARK: From one training of a category to another

    /// None stands there on the way: the one that is left has stopped before the next one begins.
    @Test func theOneThatIsLeftGoesFirst() {
        let statistics = Statistics(folder.appending(path: "statistics"))
        var pages = Opened(.training(.technique))
        #expect(pages.open == nil)
        pages.turn(statistics)
        #expect(pages.open == .training(.technique))
        pages.place = .training(.rhythm)
        #expect(pages.open == nil)
        pages.turn(statistics)
        #expect(pages.open == .training(.rhythm))
    }

    @Test func theSameOneChosenAgainStays() {
        var pages = Opened(.training(.technique))
        pages.turn(Statistics(folder.appending(path: "statistics")))
        pages.place = .training(.technique)
        #expect(pages.open == .training(.technique))
    }

    /// The minutes at the top go on from what was practised today, for each training from its own.
    @Test func eachOneGoesOnFromItsMinutesOfToday() {
        let statistics = Statistics(folder.appending(path: "statistics")), start = Date.now
        for second in [0.0, 20, 40] { statistics.practise(.rhythm, now: start + second) }
        statistics.rest(now: start + 40)
        var pages = Opened(.training(.technique))
        pages.turn(statistics)
        #expect(pages.before == 0)
        pages.place = .training(.rhythm)
        pages.turn(statistics)
        #expect(pages.before == 40)
    }

    /// The switch at the top has the number of the one that is chosen, and a tap on it chooses by number.
    @Test func theSwitchCountsTheTrainingsOfTheCategory() {
        let places: [Place] = [.training(.notes), .training(.keys), .training(.technique)]
        var pages = Opened(.training(.keys))
        #expect(pages[among: places] == 1)
        pages[among: places] = 2
        #expect(pages.place == .training(.technique))
        #expect(Opened(.training(.rhythm))[among: places] == 0, "one that is no longer among them")
    }

    @Test(arguments: [(1, 200.0, 1000.0, false, Switch.none), (2, 580, 1000, false, .bar), (2, 581, 1000, false, .row), (2, 968, 1000, false, .row), (2, 969, 1000, false, .menu), (2, 100, 1000, true, .menu), (1, 200, 1000, true, .none)])
    func theOthersStandWhereThereIsRoom(_ count: Int, _ wanted: Double, _ width: Double, _ isCompact: Bool, _ kind: Switch) {
        #expect(Switch(count, wanted: wanted, width: width, isCompact: isCompact) == kind)
    }
}
