import Foundation
import Testing

/// Whole runs as in RunTests of the trainings that take their music from the app's files, with the pieces, tunes and exercises of MadeMusic.swift in their place.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct MadeMusicRunTests {
    init() throws {
        try MadeMusic.takesPlace()
        begin()
        Today.held = Date(timeIntervalSince1970: 1_793_966_400)
        (Log.on, Log.lines) = (true, [])
    }

    private typealias Plan = RunTests.Plan
    nonisolated private static func plan(_ name: String, _ subject: Subject, _ saved: String = "{}", _ skill: RunTests.Skill = .some, seconds: Double = 150, checkUp: Bool = false, _ acts: [(at: Double, act: RunTests.Act)] = []) -> RunTests.Plan {
        RunTests.Plan(name: name, subject: subject, saved: saved, skill: skill, seconds: seconds, acts: acts, checkUp: checkUp)
    }

    nonisolated static let plans: [RunTests.Plan] = [
        plan("sight reading", .keys), plan("sight reading played poorly", .keys, #"{"gap":2,"gapSame":1}"#, .poor, [(20, .pause), (25, .goOn), (60, .skip), (80, .again), (110, .slower)]),
        plan("a check-up of sight reading", .keys, seconds: 240, checkUp: true),
        plan("sight reading without a mistake", .keys, #"{"firstSteps":false}"#, .clean, seconds: 240),
        plan("the book for sight reading", .keys, #"{"autoKeys":false,"gap":4,"gapSame":1,"grade":6,"perKey":3,"reading":{"chosen":["\#(Reading.book)"]},"options":{"hidesPlayed":true,"look":2}}"#),
        plan("pieces of all levels", .keys, #"{"autoKeys":false,"gap":1,"gapSame":1,"levelLow":10,"levelHigh":100,"options":{"dynamics":"Counts","clickBars":1,"silentBars":1}}"#, seconds: 200, [(30, .faster), (90, .pause), (95, .goOn)]),
        plan("songs and hymns", .keys, #"{"autoKeys":false,"gap":1,"gapSame":1,"levelLow":30,"levelHigh":80,"once":true,"reading":{"chosen":["Jazz/\#(MadeMusic.composer)/Songs","Four parts/\#(MadeMusic.composer)/Hymns"]}}"#, .poor),
        plan("dances in three with leaps", .keys, #"{"autoKeys":false,"gap":1,"gapSame":1,"levelLow":10,"levelHigh":100,"reading":{"kinds":["Dance","Study"],"metres":["3/4"],"marks":["leaps","chords"],"byAmount":true}}"#, seconds: 90),
        plan("sight reading in free tempo", .keys, #"{"readsFree":true}"#, .poor, seconds: 60, [(20, .skip), (40, .timed)]),
        plan("sight reading on a small keyboard", .keys, #"{"autoKeys":false,"gap":1,"gapSame":1,"levelLow":10,"levelHigh":60,"options":{"hands":0,"accompanied":true,"transposes":true,"shift":2}}"#, seconds: 90),
        plan("lead sheets", .leads), plan("lead sheets played poorly", .leads, #"{"gap":1,"gapSame":1}"#, .poor, [(30, .pause), (33, .goOn), (70, .skip), (100, .faster)]),
        plan("a check-up of lead sheets", .leads, seconds: 240, checkUp: true),
        plan("tunes with chords in the left hand", .leads, #"{"autoLeads":false,"gap":1,"gapSame":1,"leads":{"ways":["roots","left","shell","rootless"],"keys":[0,2,-3],"showsNotes":true,"tempo":120}}"#, seconds: 200),
        plan("chords under the tune", .leads, #"{"autoLeads":false,"gap":1,"gapSame":1,"leads":{"ways":["under","stride","walking","fills"],"keys":[0,1,-1],"tempo":120,"styles":["Jazz","Bossa Nova"],"byLevel":true,"levelLow":20,"levelHigh":80}}"#, seconds: 200),
        plan("accompanying a tune", .leads, #"{"autoLeads":false,"gap":1,"gapSame":1,"leads":{"ways":["bass","position","block","guide","spread"],"keys":[0,4,-4],"order":"Random","tempo":120,"swings":{"made-12":true,"made-1":false}}}"#, seconds: 200),
        plan("transposing", .transposing), plan("transposing played poorly", .transposing, #"{"gap":1,"gapSame":1}"#, .poor, [(30, .pause), (33, .goOn), (70, .skip), (100, .slower)]),
        plan("a check-up of transposing", .transposing, seconds: 240, checkUp: true),
        plan("transposing music of all kinds", .transposing, #"{"autoTransposing":false,"gap":1,"gapSame":1,"transposing":{"perKey":1,"tempo":100}}"#, seconds: 240),
        plan("transposing up in one hand", .transposing, #"{"autoTransposing":false,"gap":1,"gapSame":1,"transposing":{"music":["five","line","lines","tunes"],"far":[1,2,7],"way":"Up","signs":3,"hands":"Left alone","tempo":90}}"#),
        plan("rhythm in real pieces", .rhythm, #"{"autoRhythm":false,"gap":1,"gapSame":1,"rhythm":{"on":"In real pieces","hands":"Both","skills":["eighths","dotted","triplets","slower","faster","waves","swing","ties"],"tempo":90}}"#, seconds: 200),
        plan("one hand's rhythm in real pieces", .rhythm, #"{"autoRhythm":false,"gap":1,"gapSame":1,"rhythm":{"on":"In real pieces","hands":"Right","accompanied":true,"skills":["sevens","sixteenths","syncopes"],"level":4,"keys":[7,9],"tempo":70}}"#, .poor, seconds: 90),
        plan("three against two in real pieces", .rhythm, #"{"autoRhythm":false,"gap":1,"gapSame":1,"rhythm":{"kind":"Polyrhythm","on":"In real pieces","tempo":80}}"#, seconds: 60),
    ]

    /// The melodies by ear that come out of the tunes, each level in major and minor, and how a question brings one.
    @Test func melodiesOfTunes() throws {
        var run = WholeRun()
        for level in 1...Phrase.levels {
            for isMinor in [false, true] {
                let all = Phrase.all(level, minor: isMinor)
                try #require(all.first?.source != nil, "too few tunes are made for \(Phrase.levels) levels")
                run.say("level \(level), \(all.count):\n" + all.map(MadeRunTests.told).joined(separator: "\n"))
                for (number, given) in [(0, true), (1, false)] {
                    guard let own = Question("melody:\(level)", in: MusicKey(rawValue: isMinor ? 22 + number : 7 - number), tempo: 90, given: given, phrase: number) else { run.say("no question"); continue }
                    run.say(MadeRunTests.told(own))
                }
            }
        }
        try run.compare("melodies of tunes")
    }

    @Test(arguments: plans) func nothingIsDifferent(_ plan: RunTests.Plan) throws {
        try #require(Library.shared.works.first?.composer == MadeMusic.composer, "the app's own music is there: this suite runs in a program of its own (tools/unit.py, apart)")
        try RunTests.compare(plan)
    }
}
