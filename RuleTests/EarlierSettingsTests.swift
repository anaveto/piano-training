import Foundation
import Testing

/// What was set in an earlier version stays set after an update, though its settings had other names and places.
@MainActor struct EarlierSettingsTests {
    init() { begin() }

    /// `saved`: what the earlier version kept, of which only the part that matters stands here; `place`: where this version has it.
    struct Case: Sendable, CustomTestStringConvertible {
        let saved: String, place: String, value: String
        init(_ saved: String, _ place: String, _ value: String) { (self.saved, self.place, self.value) = (saved, place, value) }
        var testDescription: String { "\(saved): \(place) \(value)" }
    }

    private func check(_ own: Case) throws {
        var all: Any? = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings(saved: Data(own.saved.utf8))))
        for name in own.place.split(separator: ".") { all = (all as? [String: Any])?[String(name)] }
        let wanted = try JSONSerialization.jsonObject(with: Data(own.value.utf8), options: .fragmentsAllowed) as? NSObject
        #expect(all as? NSObject == wanted)
    }

    /// The number of the pedal was taken for whether the pedal is judged: no setting at all was read, and the app began with those of the first day.
    @Test(arguments: [Case(#"{"pedal":66,"tempo":84}"#, "tempo", "84"), Case(#"{"pedal":66}"#, "options.pedal", #""Off""#)]) func aPedalIsNoJudgement(_ own: Case) throws { try check(own) }

    /// Three lines had all acts among them: "Starts, pauses and confirms", "Left button" and "Right button". Each act keeps the pedals and keys of its line. Before there were buttons for pedals, whichever pedal started, the two others became the buttons.
    @Test(arguments: [
        (#"{"pedal":66}"#, [66], [67], [64]), (#"{"pedal":67}"#, [67], [66], [64]), (#"{"pedal":64}"#, [64], [67], [66]),
        (#"{"pedal":66,"leftButton":67,"rightButton":64,"alsoPedal":[1060],"alsoLeft":[],"alsoRight":[1021,1022]}"#, [66, 1060], [67], [64, 1021, 1022]),
        (#"{"pedal":64,"leftButton":1036,"rightButton":66}"#, [64], [1036], [66]),
    ] as [(String, [Int], [Int], [Int])]) func thePedalsStay(_ saved: String, _ middle: [Int], _ left: [Int], _ right: [Int]) throws {
        let settings = try Settings(saved: Data(saved.utf8))
        for act in [Act.take, .done, .again, .pause, .start, .factoryStart, .marvelPlay] { #expect(settings[act: act] == middle, "\(act)") }
        for act in [Act.no, .back, .earlier, .mine, .factoryRetry, .marvelAgain] { #expect(settings[act: act] == left, "\(act)") }
        for act in [Act.yes, .later, .accept, .factoryNext, .marvelNext] { #expect(settings[act: act] == right, "\(act)") }
        #expect(settings[act: .away] == middle + left && Set(settings[act: .confirm]) == Set(middle + right) && Set(settings[act: .goOn]) == Set(middle + right))
        // Kept and read again they are the same, and what is changed then stays changed.
        var next = try Settings(saved: JSONEncoder().encode(settings))
        #expect(next == settings)
        next[act: .start] = []
        #expect(try Settings(saved: JSONEncoder().encode(next))[act: .start] == [])
    }

    /// What the player had chosen goes to where it stands now.
    @Test(arguments: [
        // The options of reading stood by themselves.
        Case(#"{"hideBeats":2}"#, "options.hideBeats", "2"), Case(#"{"hideBeats":2,"pedal":66}"#, "options.hideBeats", "2"),
        // Several trainings had these each for itself.
        Case(#"{"harmony":{"listens":true}}"#, "listens", "true"), Case(#"{"rhythm":{"listens":true}}"#, "listens", "true"), Case(#"{"leads":{"exact":true}}"#, "exact", "true"),
        Case(#"{"harmony":{"showsNew":true}}"#, "showsNew", "true"), Case(#"{"leads":{"bass":false}}"#, "playsBass", "false"),
        Case(#"{"harmonyErrors":8}"#, "errors", "8"), Case(#"{"noteErrors":5,"rhythmErrors":3}"#, "errors", "3"),
        // The limits of the tunes were whole numbers.
        Case(#"{"leads":{"lowest":3,"highest":7}}"#, "leads.levelLow", "30"), Case(#"{"leads":{"lowest":3,"highest":7}}"#, "leads.levelHigh", "70"),
        Case(#"{"leads":{"lowest":1,"highest":10}}"#, "leads.levelLow", "0"), Case(#"{"leads":{"lowest":1,"highest":10}}"#, "leads.levelHigh", "100"),
        // A first tempo for rhythms and one for progressions.
        Case(#"{"rhythm":{"first":70}}"#, "push.firstTempo", "70"), Case(#"{"harmony":{"first":70}}"#, "push.firstTempo", "70"),
        // Playing by ear without its first note.
        Case(#"{"byEar":{"given":false}}"#, "byEar.first", #""Never""#),
        // After the line that was copied came one's own, without being asked for.
        Case(#"{"solo":{"tempo":90}}"#, "solo.goal", #""own""#),
    ]) func whatWasChosenMovesAlong(_ own: Case) throws { try check(own) }

    /// What nobody had chosen, as it was the first value then, takes the first value of now.
    @Test(arguments: [
        Case(#"{"technique":{"most":720}}"#, "technique.most", "480"), Case(#"{"stuckDays":7}"#, "stuckDays", "1"), Case(#"{"rhythm":{"most":160}}"#, "rhythm.most", "120"),
        Case(#"{"gap":4}"#, "gap", "8"), Case(#"{"autoAhead":2}"#, "autoAhead", "4"), Case(#"{"autoFrequent":192}"#, "autoFrequent", "100000"),
        Case(#"{"options":{"dynamics":"Counts"}}"#, "options.dynamics", #""Shown""#), Case(#"{"options":{"dynamics":"Off"}}"#, "options.dynamics", #""Shown""#),
        Case(#"{"rhythm":{"practice":"With the metronome"}}"#, "rhythm.practice", #""In free tempo""#), Case(#"{"harmony":{"practice":"With the metronome"}}"#, "harmony.practice", #""In free tempo""#),
        Case(#"{"options":{"sings":true}}"#, "options.sings", "false"), Case(#"{"theory":{"showNew":true}}"#, "theory.showNew", "false"),
        Case(#"{"rightColor":[0.45,0.78,0.53]}"#, "rightColor", "[0.50,0.73,0.56]"), Case(#"{"push":{"minutes":10}}"#, "push.minutes", "0"),
    ]) func anOldFirstValueGivesWay(_ own: Case) throws { try check(own) }

    /// Another value than the first one was chosen by the player: it stays.
    @Test(arguments: [
        Case(#"{"technique":{"most":600}}"#, "technique.most", "600"), Case(#"{"stuckDays":9}"#, "stuckDays", "9"), Case(#"{"rhythm":{"most":140}}"#, "rhythm.most", "140"),
        Case(#"{"gap":6}"#, "gap", "6"), Case(#"{"autoAhead":3}"#, "autoAhead", "3"), Case(#"{"autoFrequent":50}"#, "autoFrequent", "50"),
        Case(#"{"rightColor":[0.1,0.2,0.3]}"#, "rightColor", "[0.1,0.2,0.3]"), Case(#"{"solo":{"goal":"change"}}"#, "solo.goal", #""change""#),
        Case(#"{"push":{"minutes":15}}"#, "push.minutes", "15"), Case(#"{"plan":{"between":2},"push":{"minutes":10}}"#, "push.minutes", "10"),
    ]) func aValueOfOnesOwnStays(_ own: Case) throws { try check(own) }

    /// Who had all of the 16 kinds of chords that there were has all kinds of now; who had left some out has the same ones.
    @Test func allKindsOfChordsStayAll() throws {
        let first = Settings().chords, sixteen = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Array(first.sorted { $0.rawValue < $1.rawValue }.prefix(16)))) as! [String]
        func chosen(_ kinds: [String]) throws -> Set<ChordType> { try Settings(saved: JSONSerialization.data(withJSONObject: ["chords": kinds])).chords }
        #expect(try chosen(sixteen) == first)
        #expect(try chosen(Array(sixteen.prefix(3))).count == 3)
    }
}
