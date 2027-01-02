import Foundation
import Testing

/// The page before the work of a training: whether there is something to play, what is said of what had its turn today, and how the work begins.
@MainActor struct StartPageTests {
    init() { begin() }

    private func settings(_ saved: String) throws -> Settings { try Settings(saved: Data(saved.utf8)) }
    /// These exercises had their turn today, in all of their keys.
    private func rest(_ all: [(id: String, keys: [Int])]) {
        let today = Date.days(since: 2026)
        Kept.set(Dictionary(uniqueKeysWithValues: all.flatMap { own in own.keys.map { ("\(own.id):\($0)", Speeds.Last(tempo: 80, day: today, isOver: true)) } }), "lastSpeeds")
        Speeds.shared = Speeds()
    }
    private func course(_ subject: Subject, _ settings: Settings) -> Course { session(subject, settings).r.course }

    // MARK: Whether there is something to play

    @Test(arguments: [(#"{"autoSolo":false}"#, false), (#"{"autoSolo":false,"solo":{"progressions":[]}}"#, true), (#"{"autoSolo":false,"solo":{"ways":[]}}"#, true), (#"{"autoSolo":false,"solo":{"keys":[]}}"#, true), (#"{"solo":{"progressions":[]}}"#, false)])
    func improvisationNeedsProgressionsWaysAndKeys(_ saved: String, _ isEmpty: Bool) throws {
        #expect(try settings(saved).soloStart == StartState(isEmpty: isEmpty))
    }

    @Test(arguments: [(#"{"autoHarmony":false}"#, false), (#"{"autoHarmony":false,"harmony":{"progressions":[]}}"#, true), (#"{"autoHarmony":false,"harmony":{"voicings":[]}}"#, true), (#"{"harmony":{"progressions":[]}}"#, false),
                      (#"{"autoHarmony":false,"harmony":{"isFree":false}}"#, false), (#"{"autoHarmony":false,"harmony":{"isFree":false,"voicings":[]}}"#, true)])
    func progressionsNeedAVoicing(_ saved: String, _ isEmpty: Bool) throws {
        let state = try settings(saved).harmonyStart
        #expect(state.isEmpty == isEmpty && state.note == nil)
    }

    /// Two tunes, one of them a waltz; also by itself only those that are chosen come.
    @Test(arguments: [(#"{"autoLeads":false}"#, false), (#"{"autoLeads":false,"leads":{"ways":[]}}"#, true), (#"{"autoLeads":false,"leads":{"keys":[]}}"#, true), (#"{"leads":{"ways":[]}}"#, false),
                      (#"{"leads":{"tunes":["none"]}}"#, true), (#"{"autoLeads":false,"leads":{"tunes":["none"]}}"#, true)]) func leadSheetsNeedAWayAKeyAndATune(_ saved: String, _ isEmpty: Bool) throws {
        try #require(!LeadBook.shared.tunes.isEmpty)
        #expect(try settings(saved).leadsStart() == StartState(isEmpty: isEmpty))
    }

    /// From beginning to end only a tune can be played that is there as a whole.
    @Test(arguments: [("left", false), ("whole", true)]) func aTuneWithoutItsWholeSongIsPlayedInParts(_ way: String, _ isEmpty: Bool) throws {
        let tune = try #require(LeadBook.shared.tunes.first { $0.song == nil }).id
        #expect(try settings(#"{"autoLeads":false,"leads":{"ways":["\#(way)"],"tunes":["\#(tune)"]}}"#).leadsStart().isEmpty == isEmpty)
    }

    /// A style stands in the place of a way, over a tune that has its metre.
    @Test(arguments: [("country", false), ("waltz", true)], [true, false]) func aStyleNeedsATuneOfItsMetre(_ style: (id: String, isEmpty: Bool), _ isAutomatic: Bool) throws {
        let tune = try #require(LeadBook.shared.tunes.first { $0.extracts.allSatisfy { $0.time == [4, 4] } }).id
        #expect(try settings(#"{"autoLeads":\#(isAutomatic),"leads":{"chosen":true,"ways":[],"rhythms":["\#(style.id)"],"tunes":["\#(tune)"]}}"#).leadsStart().isEmpty == style.isEmpty)
    }

    @Test(arguments: [("{}", false), (#"{"fingering":{"stages":[]}}"#, false), (#"{"autoFingers":false}"#, false), (#"{"autoFingers":false,"fingering":{"stages":[]}}"#, true)])
    func fingeringNeedsAStage(_ saved: String, _ isEmpty: Bool) throws {
        #expect(try settings(saved).fingersStart == StartState(isEmpty: isEmpty))
    }

    /// Of a choice for which there is no music only the band is left, which has tunes of its own.
    @Test(arguments: [("{}", false), (#"{"others":{"steps":[]}}"#, true), (#"{"others":{"pieces":["none"]}}"#, false), (#"{"others":{"pieces":["none"],"steps":["strict","free"]}}"#, true),
                      (#"{"autoOthers":false}"#, false), (#"{"autoOthers":false,"others":{"pieces":["none"]}}"#, true), (#"{"autoOthers":false,"others":{"pieces":["none"],"step":"band"}}"#, false)])
    func aPartnerNeedsMusic(_ saved: String, _ isEmpty: Bool) throws {
        Others.found = { Duets.shared.has($0, $1, $2) }
        defer { Others.found = { _, _, _ in true } }
        #expect(try settings(saved).othersStart == StartState(isEmpty: isEmpty))
    }

    @Test func leavingNotesOutNeedsKeysAndMusic() {
        var own = Settings()
        #expect(own.spareStart == StartState(isEmpty: false))
        own.spare.reading.chosen = []
        #expect(own.spareStart == StartState(isEmpty: true))
        (own.spare.reading.chosen, own.spare.keys) = (nil, [])
        #expect(own.spareStart == StartState(isEmpty: true))
    }

    /// By hand: a rhythm, or the two of a polyrhythm; keys, but where any key counts; and in real pieces one that stands in some.
    @Test(arguments: [
        ("{}", false), (#"{"skills":[]}"#, true), (#"{"kind":"Echo"}"#, false), (#"{"kind":"Echo","skills":[]}"#, true), (#"{"kind":"Polyrhythm","skills":[]}"#, false),
        (#"{"keys":[]}"#, false), (#"{"on":"Scales","keys":[]}"#, true), (#"{"on":"Scales"}"#, false), (#"{"kind":"Echo","on":"One note","keys":[]}"#, true),
        (#"{"on":"In real pieces"}"#, false), (#"{"on":"In real pieces","skills":["none"]}"#, true), (#"{"on":"In real pieces","kind":"Polyrhythm","ratio":{"right":22,"left":12,"beats":4}}"#, true),
    ]) func rhythmNeedsARhythmAndKeysForItsNotes(_ rhythm: String, _ isEmpty: Bool) throws {
        try #require(!RhythmBook.things.isEmpty)
        let state = try settings(#"{"autoRhythm":false,"rhythm":\#(rhythm)}"#).rhythmStart
        #expect(state.isEmpty == isEmpty && state.note == nil)
    }
    @Test func byItselfRhythmAlwaysHasSomething() throws {
        #expect(try settings(#"{"rhythm":{"skills":[],"keys":[],"on":"Scales"}}"#).rhythmStart == StartState(isEmpty: false))
    }

    @Test(arguments: [("", false), (#","isFree":true"#, false), (#","forms":[]"#, true), (#","isFree":true,"materials":[]"#, true)]) func techniqueNeedsNotesAndAWay(_ more: String, _ isEmpty: Bool) throws {
        let own = try settings(#"{"autoTechnique":false,"technique":{"keys":[7]\#(more)}}"#)
        #expect(own.techniqueStart(course(.technique, own)) == StartState(isEmpty: isEmpty))
    }

    // MARK: What rests until tomorrow

    /// Three are chosen; so many of them had their turn today.
    nonisolated static let resting: [(Int, String?, Bool)] = [(0, nil, false), (1, "1 rests until tomorrow", false), (2, "2 rest until tomorrow", false), (3, "Everything rests until tomorrow.", true)]

    @Test(arguments: resting) func progressionsThatHadTheirTurn(_ count: Int, _ note: String?, _ isEmpty: Bool) throws {
        var own = try settings(#"{"autoHarmony":false,"harmony":{"isFree":false,"progressions":["I-V-vi-IV","ii7-V7-Imaj7*2","I-IV-V-I"],"keys":[7,8]}}"#)
        let works = own.harmony.works
        try #require(works.count == 3)
        rest(works.prefix(count).map { ($0.id, $0.keys) })
        #expect(own.harmonyStart.note == note && own.harmonyStart.isEmpty == isEmpty)
        // In free tempo none gets faster, so none rests.
        own.harmony.isFree = true
        #expect(own.harmonyStart == StartState(isEmpty: false))
    }

    @Test(arguments: resting) func rhythmsThatHadTheirTurn(_ count: Int, _ note: String?, _ isEmpty: Bool) throws {
        let own = try settings(#"{"autoRhythm":false,"rhythm":{"skills":["\#(Skill.all.prefix(3).map(\.id).joined(separator: "\",\""))"]}}"#), works = own.rhythm.works
        try #require(works.count == 3)
        rest(works.prefix(count).map { ($0.id, $0.keys) })
        #expect(own.rhythmStart.note == note && own.rhythmStart.isEmpty == isEmpty)
    }

    @Test(arguments: resting) func exercisesThatHadTheirTurn(_ count: Int, _ note: String?, _ isEmpty: Bool) throws {
        let own = try settings(#"{"autoTechnique":false,"technique":{"materials":["major","harmonic","M"],"forms":["Scale or arpeggio"]}}"#), all = own.technique.exercises
        try #require(all.count == 3)
        rest(all.prefix(count).map { ($0.id, $0.keys.map(\.rawValue)) })
        let state = own.techniqueStart(course(.technique, own))
        #expect(state.note == note && state.isEmpty == isEmpty)
    }

    /// In place of the exercises come bars of real pieces, another one each time: nothing of them rests, and without a pattern there is nothing to look for.
    @Test(arguments: [#"["Scale or arpeggio"]"#, "[]"]) func realPiecesDoNotRest(_ forms: String) throws {
        let exercises = try settings(#"{"autoTechnique":false,"technique":{"materials":["major"],"forms":\#(forms)}}"#), pieces = try settings(#"{"autoTechnique":false,"technique":{"materials":["major"],"forms":\#(forms),"inPieces":true}}"#)
        rest(exercises.technique.exercises.map { ($0.id, $0.keys.map(\.rawValue)) })
        let state = pieces.techniqueStart(course(.technique, pieces))
        // A copy of the app without the pieces finds none for the scale either.
        #expect(state.note == nil && state.isEmpty == (forms == "[]" || !hasFigures))
    }

    /// An echo is new each time, and in free tempo nothing gets faster: there nothing rests.
    @Test func whatComesNewEachTimeDoesNotRest() throws {
        let read = try settings(#"{"autoRhythm":false}"#), echo = try settings(#"{"autoRhythm":false,"rhythm":{"kind":"Echo"}}"#), free = try settings(#"{"autoTechnique":false,"technique":{"keys":[7],"isFree":true}}"#)
        rest(read.rhythm.works.map { ($0.id, $0.keys) } + free.technique.exercises.map { ($0.id, [7]) })
        #expect(read.rhythmStart.isEmpty)
        #expect(echo.rhythmStart == StartState(isEmpty: false) && free.techniqueStart(course(.technique, free)) == StartState(isEmpty: false))
    }

    /// By itself, too, a few that are chosen may all have had their turn; a check-up comes all the same.
    @Test func byItselfTheChosenScaleRests() throws {
        let own = try settings(#"{"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"],"keys":[7]}}"#)
        let course = course(.technique, own), day = Date.days(since: 2026)
        #expect(own.techniqueStart(course) == StartState(isEmpty: false))
        // Each of its steps is done and comes back in a week, and the loudness had its turn.
        Kept.set(Dictionary(course.own.flatMap { course.exercises(in: $0) }.map { ($0.id, Speeds.Record(turns: [120], isDone: true, due: day + 7, gap: 7)) }) { first, _ in first }, "records")
        Speeds.shared = Speeds()
        course.train(Area.dynamics)
        #expect(own.techniqueStart(course) == StartState(isEmpty: true, resting: 1) && own.techniqueStart(course).note == "Everything rests until tomorrow.")
        course.startCheckUp()
        #expect(course.isResting && own.techniqueStart(course) == StartState(isEmpty: false), "the check-up cannot begin")
    }

    // MARK: The fastest

    private func clean(_ tempos: [Int: Int]) {
        Kept.set(Dictionary(uniqueKeysWithValues: tempos.map { ("major:run:2o4:\($0)", Speeds.Best(tempo: $1, at: Date(timeIntervalSince1970: 0))) }), "speeds")
        Speeds.shared = Speeds()
    }
    private func scales(_ isAutomatic: Bool = false) throws -> Settings { try settings(#"{"autoTechnique":\#(isAutomatic),"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"drill":{"figure":4,"octaves":2}}}"#) }

    @Test(arguments: [([:], nil), ([7: 80], "C major scale 80"), ([7: 80, 8: 96, 6: 60], "G major scale 96 · C major scale 80 · F major scale 60"), ([7: 80, 8: 96, 6: 60, 9: 100, 10: 40], "D major scale 100 · G major scale 96 · C major scale 80 · and 2 more")] as [([Int: Int], String?)])
    func theFastestThreeAreNamed(_ tempos: [Int: Int], _ words: String?) throws {
        clean(tempos)
        #expect(try scales().fastest == words)
        #expect(try scales(true).fastest == nil, "by itself the tempo is on its own page")
    }

    // MARK: The page

    @Test func theListOfErrorsComesWithTheFirstAnswer() throws {
        let desk = try Bench(.chords), page = StartPage(course: desk.engine.course, settings: desk.settings, statistics: desk.statistics)
        #expect(!page.hasErrors)
        desk.statistics.begin(.chords)
        desk.statistics.set(.chords, ["m7": Tally(points: 1, count: 2)])
        #expect(page.hasErrors)
    }

    /// Octaves with held notes and the widest leaps have no room on 25 keys.
    @Test(arguments: [(88, nil, false), (25, "Waits for a keyboard with more keys: the one in use has 25", true)] as [(Int, String?, Bool)]) func onAFewKeysItSaysWhatItWaitsFor(_ keys: Int, _ words: String?, _ isOff: Bool) async throws {
        var own = try settings(#"{"technique":{"chosen":true,"materials":["major"],"forms":["Leaps, without a look at the keys"],"reaches":[36],"keys":[7]}}"#)
        own.keyCount = keys
        await known(.technique, own.technique.items, on: own.room)
        let page = StartPage(course: course(.technique, own), settings: own, statistics: Statistics(scratch.appending(path: UUID().uuidString)))
        #expect(page.lacks == words && page.isOff == isOff)
    }
    @Test func withNothingChosenItCannotBegin() throws {
        let page = StartPage(course: course(.technique, Settings()), settings: Settings(), statistics: Statistics(scratch.appending(path: UUID().uuidString)), isEmpty: true)
        #expect(page.isOff && page.lacks == nil)
    }
    /// The same on a piano of which only five keys are to be used.
    @Test func onAPartOfTheKeysItSaysWhichAreSet() async throws {
        var own = try settings(#"{"technique":{"chosen":true,"materials":["major"],"keys":[7]}}"#)
        own.keyRange = 60...64
        await known(.technique, own.technique.items, on: own.room)
        let page = StartPage(course: course(.technique, own), settings: own, statistics: Statistics(scratch.appending(path: UUID().uuidString)))
        #expect(page.lacks == "Waits for more keys: only the keys from C4 to E4 are set for the keyboard in use" && page.isOff)
    }
    @Test(arguments: Subject.there) func onlySightReadingHasLevelsOnItsPageOfProgress(_ subject: Subject) {
        let page = StartPage(course: course(subject, Settings()), settings: Settings(), statistics: Statistics(scratch.appending(path: UUID().uuidString)))
        #expect((page.levels != nil) == (subject == .keys))
    }

    // MARK: How the work begins

    @Test(arguments: [(true, true, false), (true, false, true), (false, true, false), (false, false, false)]) func thePedalThatOpensThePageStartsTheWork(_ waitsForPedal: Bool, _ byPedal: Bool, _ waits: Bool) throws {
        var opens = StartOpens()
        #expect(!opens.isBegun)
        opens.start(byPedal: byPedal)
        #expect(try opens.isBegun && !opens.anyway && opens.waits(settings(#"{"waitForPedal":\#(waitsForPedal)}"#)) == waits)
    }

    /// 28 December: what rests is played all the same, once; the next start by the pedal is as before.
    @Test func whatRestsIsPlayedAnyway() {
        var opens = StartOpens()
        opens.start(byPedal: true)
        opens.isBegun = false
        opens.playAnyway()
        #expect(opens.isBegun && opens.anyway && opens.waits(Settings()))
        opens.isBegun = false
        opens.start(byPedal: true)
        #expect(!opens.anyway && !opens.waits(Settings()))
    }

    @Test func underAnotherPageThePedalDoesNotStart() {
        var opens = StartOpens()
        #expect(!opens.isCovered(false) && opens.isCovered(true))
        opens.showsSettings = true
        #expect(opens.isCovered(false))
        (opens.showsSettings, opens.showsProgress) = (false, true)
        #expect(opens.isCovered(false))
    }
}
