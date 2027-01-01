import Foundation
import Testing

/// "there should also just be buttons for "too easy" and "too hard" on everything […] if something is too easy, treat it as known and go on to the next difficulty increment. if something is too hard, fall
/// back to the previous difficulty increment". What a press means in each training that has a path, without a page.
@MainActor struct LevelsTests {
    init() { begin() }

    nonisolated static let paths: [Subject] = [.notes, .byEar, .shift, .chords, .theory, .rhythm, .harmony, .leads, .transposing, .solo, .spare, .mistakes, .fingers, .others]
    enum Place: CaseIterable { case first, middle, last }
    enum Before: CaseIterable { case new, begun, almost, known }

    private func course(_ subject: Subject, _ settings: Settings = Settings(), in folder: URL = scratch.appending(path: UUID().uuidString)) -> Course {
        let own = Course(subject, settings, folder)
        (own.today, Speeds.shared.today) = ({ 100 }, { 100 })
        own.begin()
        return own
    }
    private func isKnown(_ course: Course, _ item: String) -> Bool { course[item].stage == .known || course[item].isTaken == true }
    private func item(_ course: Course, _ place: Place) -> String { course.things[course.ladder[place == .first ? 0 : place == .middle ? course.ladder.count / 2 : course.ladder.count - 1]]![0] }
    /// How hard it is within its area: more different chords, and sevenths; more notes in a chord; else what stands later on the path.
    private func size(_ course: Course, _ item: String) -> Int {
        switch course.subject {
        case .harmony, .solo:
            // A whole song is no progression: the songs stand in their path from the easiest on.
            if course.subject == .solo, Songs.split(item) != nil { return course.ladder.firstIndex(of: course.thing(item)) ?? unknown(item) }
            return Progression.named[String(item.prefix { $0 != ":" })].map(size) ?? unknown(item)
        case .notes where item.hasPrefix("progression:") || item.hasPrefix("bass:"): return Progression.named[String(item.split(separator: ":")[1])].map(size) ?? unknown(item)
        case .chords: return Chord(id: item).map { $0.bass == nil ? $0.type.intervals.count : 3 } ?? unknown(item)
        default: return course.ladder.firstIndex(of: course.thing(item)) ?? unknown(item)
        }
    }
    /// What has no size fails the test by its name and does not end the program.
    private func unknown(_ item: String) -> Int { Issue.record("no size is known of \(item)"); return -1 }
    private func size(_ own: Progression) -> Int { Set(own.chords.map(\.text)).count + (own.chords.contains { $0.text.contains { "679".contains($0) } } ? 2 : 0) }
    private func put(_ item: String, _ before: Before, in course: Course) {
        guard before != .new else { return }
        course.work(on: item)
        var state = course[item]
        state.steps = before == .begun ? 1 : course.needed(item) - 1
        if before == .known { (state.stage, state.steps, state.due) = (.known, course.needed(item), 90) }
        course.set(item, state)
    }

    /// It counts as known and does not come again in this session, whatever was known of it. Something harder comes at once; after the last step harder music, or what is still open.
    @Test(arguments: paths, Place.allCases) func tooEasy(_ subject: Subject, _ place: Place) {
        for before in Before.allCases {
            let own = course(subject), item = item(own, place)
            put(item, before, in: own)
            let said = own.say(.easy, of: item)
            #expect(own[item].stage == .known && own[item].due > 100, "\(before): \(own[item])")
            #expect((own.things[own.thing(item)] ?? []).allSatisfy { own[$0].stage == .known || own[$0].isTaken == true }, "\(before)")
            let next = own.next()
            #expect(next == said.next ?? item, "\(before): \(said.next ?? "the same") was named, \(next) comes")
            guard let named = said.next else {
                // Of playing by ear the last level goes on, in other melodies; of Leaving notes out whole pages, which are no easier than the player can read.
                #expect(place == .last && ([.byEar, .spare].contains(subject) || said.isAgain && [.leads, .transposing].contains(subject) && own.tuneLevel == 2), "\(before): \(said)")
                continue
            }
            // In its own area it is harder; only where nothing harder is left in it another area comes, from its beginning.
            if place != .last, own.part(of: named) == own.part(of: item) { #expect(size(own, named) >= size(own, item), "\(before): \(named)") }
            for _ in 0..<60 {
                let next = own.next()
                #expect(own.thing(next) != own.thing(item), "\(before)")
            }
        }
    }

    /// The step before comes at once, to be worked on. The thing itself does not come until that is known, nor what is harder than it; then it does.
    @Test(arguments: paths, [Place.middle, .last]) func tooHard(_ subject: Subject, _ place: Place) throws {
        for before in Before.allCases {
            let own = course(subject), item = item(own, place)
            put(item, before, in: own)
            let said = own.say(.hard, of: item), named = try #require(said.next, "\(before)")
            #expect(own[named].stage == .learning && own[item].stage == .waiting, "\(before): \(named) \(own[named].stage)")
            if own.part(of: named) == own.part(of: item) { #expect(size(own, named) <= size(own, item), "\(before): \(named)") }
            #expect(own.next() == named, "\(before)")
            for _ in 0..<60 {
                let next = own.next()
                #expect(own.thing(next) != own.thing(item), "\(before)")
            }
            _ = own.say(.easy, of: named)
            #expect(!own.isHeld(item), "\(before)")
        }
    }

    /// All before it is known, so that nothing else keeps it away: it waits all the same until the step before it is known again, and then it comes.
    @Test(arguments: paths) func waitsUntilThatIsKnown(_ subject: Subject) throws {
        let own = course(subject), item = own.things[own.ladder[2]]![0]
        for thing in own.ladder.prefix(2) { for one in own.things[thing]! { put(one, .known, in: own) } }
        put(item, .begun, in: own)
        let named = try #require(own.say(.hard, of: item).next)
        for _ in 0..<60 { #expect(own.thing(own.next()) != own.thing(item)) }
        #expect(own[item].stage == .waiting)
        let then = try #require(own.say(.easy, of: named).next)
        #expect(own.thing(then) == own.thing(item))
    }

    /// Nothing is easier than the first step: it comes again, anew, slower or in easier music, and nothing waits for good. A rhythm is at the slowest tempo that is set, and comes on the next day.
    @Test(arguments: paths) func tooHardAtTheFirstStep(_ subject: Subject) {
        let own = course(subject), item = own.path[0]
        put(item, .almost, in: own)
        let said = own.say(.hard, of: item)
        #expect(said.next == nil && own[item].stage == .learning && own[item].steps == 0, "\(said), \(own[item])")
        #expect(own.held.isEmpty && !own.isHeld(item))
        // What rests is not said to begin anew: it comes on the next day.
        if !said.isAgain { #expect(own.words(said).contains(subject == .rhythm ? "comes again tomorrow: nothing is easier here" : "begins anew: nothing is easier here"), "\(own.words(said))") }
        let day = subject == .rhythm ? 101 : 100
        (own.today, Speeds.shared.today) = ({ day }, { day })
        own.begin()
        #expect((0..<60).contains { _ in own.thing(own.next()) == own.thing(item) })
    }

    /// Pressed again and again: up to the end of the path each thing comes once at most, and never one that is known by now; down it ends at the first step.
    @Test(arguments: paths) func pressedAgainAndAgain(_ subject: Subject) {
        let own = course(subject), area = own.part(of: own.path[0]), most = own.ladder.count
        // Of hundreds of tunes or songs in an area thirty are open, from its beginning to its end.
        for all in Dictionary(grouping: own.ladder, by: { own.part(of: own.things[$0]![0]) }).values where all.count > 60 {
            for (place, thing) in all.enumerated() where place % (all.count / 30) > 0 { for one in own.things[thing]! { put(one, .known, in: own) } }
        }
        var item = own.path[0], came: Set<String> = [own.thing(item)], times = 0
        while let next = own.say(.easy, of: item).next, times < most {
            #expect(came.insert(own.thing(next)).inserted, "\(next) comes twice")
            (item, times) = (next, times + 1)
        }
        #expect(times > 1 && times < most)
        // Nothing was left out: neither of the first area nor, but where harder music comes, of the others.
        let left = own.path.filter { !isKnown(own, $0) && $0 != Finding.own && (own.part(of: $0) == area || ![.leads, .transposing].contains(subject)) }
        #expect(left.isEmpty, "\(left.prefix(5)) was left out")
        times = 0
        item = own.path.last { $0 != Finding.own }!
        while let next = own.say(.hard, of: item).next, times < most { (item, times) = (next, times + 1) }
        #expect(times > 0 && times < most)
        #expect((0..<60).allSatisfy { _ in own.path.contains(own.next()) })
    }

    /// Up, up, up and down: the one before the last comes back. Up from there: the one that was too hard. In Playing with others the three stages of a step come first, and the first stage of the next step is hardly harder than the
    /// first one of all: that one comes back.
    @Test(arguments: paths) func upAndDown(_ subject: Subject) throws {
        let own = course(subject)
        var row = [own.path[0]]
        for _ in 0..<3 { row.append(try #require(own.say(.easy, of: row.last!).next)) }
        let back = try #require(own.say(.hard, of: row[3]).next)
        #expect(own.thing(back) == own.thing(row[subject == .others ? 0 : 2]), "\(row), then \(back)")
        #expect(own.next() == back)
        let again = try #require(own.say(.easy, of: back).next)
        #expect(own.thing(again) == own.thing(row[3]), "\(row), \(back), then \(again)")
    }

    /// After the app was closed the same comes, and the same waits.
    @Test(arguments: paths, Level.allCases) func staysAfterARestart(_ subject: Subject, _ level: Level) throws {
        let folder = scratch.appending(path: UUID().uuidString), own = course(subject, in: folder), item = item(own, .middle), said = own.say(level, of: item)
        own.flush()
        let again = course(subject, in: folder)
        #expect(again[item] == own[item] && again.held == own.held)
        #expect(again.next() == said.next)
    }

    /// A press by mistake: all of it is as it was, the speeds and the kinds of loudness, too.
    @Test(arguments: paths + [.keys, .technique], Level.allCases) func undone(_ subject: Subject, _ level: Level) throws {
        let own = course(subject), before = own.wayBack
        func all() -> String { "\(own.path.map { "\($0) \(own[$0])" }) \(own.held) \(own.wanted ?? "") \(own.levels) \(own.reader ?? 0) \(own.tuneLevel) \(Speeds.shared.last) \(Speeds.shared.records) \(Speeds.shared.climbs)" }
        let old = all(), back = before()
        if subject == .technique { _ = own.say(level, of: own.exercises(in: "Scales")[1], own.exercises(in: "Scales")[1].keys[0]) } else if subject == .keys { _ = own.say(level, of: "", reading: 3, .timed) } else { _ = own.say(level, of: item(own, .middle)) }
        #expect(all() != old)
        back()
        #expect(all() == old)
    }

    /// A kind of chord is one thing: with one chord of it known, the others are only asked on later days, and another kind comes.
    @Test func aKindOfChord() throws {
        let own = course(.chords), item = own.path[0], said = own.say(.easy, of: item), next = try #require(said.next)
        #expect(Chord(id: next)?.type != Chord(id: item)?.type, "\(item), then \(next)")
        #expect(own.path.filter { own.kind(of: $0) == own.kind(of: item) && $0 != item }.allSatisfy { own[$0].stage == .learning && own[$0].due > 100 })
    }

    /// A progression that is too easy is known in all its keys, and another one comes.
    @Test func aProgressionInAllItsKeys() throws {
        let own = course(.harmony), item = own.path[0], next = try #require(own.say(.easy, of: item).next)
        #expect(Harmony.group(next) != Harmony.group(item))
        #expect(own.path.filter { Harmony.group($0) == Harmony.group(item) }.allSatisfy { own[$0].stage == .known })
    }

    /// Three notes in a row were too hard: two; too easy: four.
    @Test(arguments: [(Level.hard, "x2"), (.easy, "x4")]) func notesInARow(_ level: Level, _ next: String) {
        var settings = Settings()
        settings.autoCount = 5
        #expect(course(.notes, settings).say(level, of: "x3").next == next)
    }

    // MARK: The next step of difficulty, and the one before

    /// Nothing is known yet. What comes after "Too easy" is harder, what comes after "Too hard" easier, and not by more than a step.
    nonisolated static let steps: [(Subject, String, Level, String)] = [
        // The most frequent progression is not the easiest one.
        (.harmony, "ii7-V7-Imaj7*2:close", .easy, "iii7-VI7-ii7-V7:close"), (.harmony, "ii7-V7-Imaj7*2:close", .hard, "I-V-vi-IV:close"),
        (.harmony, "I*2-IV*2:close", .easy, "I-IV-I-V:close"), (.harmony, "I*2-IV*2:close", .hard, "I*2:close"),
        (.harmony, "I*2:close", .easy, "I*2-IV*2:close"), (.harmony, "I*2:close", .hard, "I*2:position"),
        (.solo, "I*2-IV*2:tones", .hard, "I*2:tones"),
        // A rhythm: the next way to play it; at the first way the rhythm before.
        (.rhythm, "offbeats:1", .easy, "offbeats:2"), (.rhythm, "offbeats:1", .hard, "dotted:1"), (.rhythm, "offbeats:4", .easy, "syncopes:1"),
        // Ties over the beat are as hard as eighths off the beat, and music has them more often.
        (.rhythm, "syncopes:1", .hard, "ties:1"), (.rhythm, "compound:1", .hard, "rests:1"),
        // The hardest of its group: first the other one that is as hard; then, as all that is harder has something easier before it that was never played, the easiest of these: on simple notes none was.
        (.rhythm, "syncopes16:4", .easy, "rests16:1"), (.rhythm, "accents32:3", .easy, "quarters:5"),
        // All plain ones up to it are easier, and accents go on from them.
        (.rhythm, "duplets:4", .easy, "accents32:1"),
        // On the path a seldom triad stands after the seventh chords; "|" is a triad over another bass note.
        (.chords, "7", .hard, "m"), (.chords, "m7", .easy, "maj7"), (.chords, "sus4", .hard, "|"), (.chords, "sus4", .easy, "sus2"), (.chords, "13", .hard, "9"),
        (.notes, "progression:ii7-V7-Imaj7*2", .hard, "progression:vi-IV-V-I"), (.notes, "bass:I*2-V*2", .easy, "bass:I-IV-V-I"),
        (.byEar, "melody:3", .easy, "melody:4"), (.byEar, "melody:3", .hard, "melody:2"), (.transposing, "five:2", .hard, "five:1"), (.leads, "roots", .easy, "left"), (.leads, "roots", .hard, "position"),
        // Passages and stages get harder one by one; of finding mistakes a whole step is one thing.
        (.fingers, "turn:1", .easy, "turn:2"), (.fingers, "turn:2", .hard, "turn:1"), (.others, "strict:1", .easy, "strict:2"), (.others, "goesOn:1", .hard, "strict:1"), (.others, "strict:3", .easy, "goesOn:1"),
        (.mistakes, "which", .easy, "place"), (.mistakes, "what", .hard, "place")]
    @Test(arguments: steps) func theNextStep(_ subject: Subject, _ thing: String, _ level: Level, _ next: String) throws {
        let own = course(subject), item = try #require(own.things[thing]?[0])
        let came = own.say(level, of: item).next.map(own.thing)
        #expect(came == next)
    }

    /// All else that is played in this way is known: the same progression comes in the next harder way, not a single chord again. Too hard there, the nearest easier one comes: four triads.
    @Test(arguments: [(Subject.harmony, "ii7-V7-Imaj7*2:position", "ii7-V7-Imaj7*2:close", "I-V-vi-IV:close"), (.solo, "ii7-V7-Imaj7*2:tones", "ii7-V7-Imaj7*2:scale", "vi-IV-V-I:scale")])
    func onToAHarderWay(_ subject: Subject, _ thing: String, _ next: String, _ back: String) throws {
        let own = course(subject), item = try #require(own.things[thing]?[0])
        for other in own.path where own.part(of: other) == own.part(of: item) && own.thing(other) != thing { put(other, .known, in: own) }
        let came = try #require(own.say(.easy, of: item).next)
        #expect(own.thing(came) == next)
        #expect(own.say(.hard, of: came).next.map(own.thing) == back)
    }

    /// At the end of a way to play, where so much is known of the next harder way: one there that is harder comes; where only easier ones are left there, the same progression in the way after that; and
    /// what is easier once nothing else is left.
    @Test func noEasierInAHarderWay() throws {
        func next(_ isKnown: (Course, String) -> Bool) throws -> (course: Course, item: String) {
            let own = course(.harmony), item = try #require(own.things["ii7-V7-Imaj7*2:position"]?[0])
            for other in own.path where own.thing(other) != own.thing(item) && (own.part(of: other) == own.part(of: item) || isKnown(own, other)) { put(other, .known, in: own) }
            return (own, try #require(own.say(.easy, of: item).next))
        }
        func isClose(_ item: String) -> Bool { item.contains(":close:") }
        let (own, harder) = try next { isClose($1) && self.size($0, $1) == self.size($0, "ii7-V7-Imaj7*2:close:7") }
        #expect(isClose(harder) && size(own, harder) > size(own, "ii7-V7-Imaj7*2:close:7"), "\(harder)")
        let same = try next { isClose($1) && self.size($0, $1) >= self.size($0, "ii7-V7-Imaj7*2:close:7") }.item
        #expect(!isClose(same) && same.hasPrefix("ii7-V7-Imaj7*2:"), "\(same)")
        let (last, left) = try next { $0.thing($1) != "I*2:close" }
        #expect(last.thing(left) == "I*2:close")
    }

    /// Of its own group only easier rhythms are left, played in another way: the harder ones of other groups come first.
    @Test func aHarderRhythmBeforeAnEasierWay() throws {
        func skill(_ item: String) -> (group: Skill.Group, level: Double)? { Rhythm.split(item)?.skill.map { ($0.group, $0.level) } }
        let own = course(.rhythm), item = "syncopes:1", (group, level) = try #require(skill(item))
        for other in own.path where other != item { if let it = skill(other), it.group == group, it.level >= level { put(other, .known, in: own) } }
        let next = try #require(own.say(.easy, of: item).next), came = try #require(skill(next))
        #expect(own["offbeats:2"].stage == .waiting && came.group != group && came.level > level, "\(next)")
    }

    /// From one in so many of everything there is, with nothing known.
    @Test(arguments: paths) func neverTheWrongWay(_ subject: Subject) {
        let own = course(subject)
        for at in stride(from: 0, to: own.ladder.count, by: max(1, own.ladder.count / 25)) {
            let item = own.things[own.ladder[at]]![0]
            for level in Level.allCases {
                let undo = own.wayBack()
                if let next = own.say(level, of: item).next, own.part(of: next) == own.part(of: item), own.ladder.contains(where: { own.part(of: own.things[$0]![0]) == own.part(of: item) && size(own, own.things[$0]![0]) > size(own, item) }) {
                    #expect(level == .easy ? size(own, next) >= size(own, item) : size(own, next) <= size(own, item), "\(level.rawValue): \(item), then \(next)")
                }
                undo()
            }
        }
    }

    /// What is easier is not learned any more: it is asked once more on a later day, as after a check-up, and the message says how many. What is not easier stays as it was.
    @Test func whatIsEasierCountsAsKnownToo() {
        let own = course(.byEar)
        put("melody:1", .begun, in: own)
        put("melody:2", .known, in: own)
        let said = own.say(.easy, of: "melody:4")
        #expect(said.easier == 2 && own.words(said).hasSuffix(", with 2 easier ones. Next: " + own.title("melody:5")), "\(own.words(said))")
        #expect(["melody:1", "melody:3"].allSatisfy { own[$0].stage == .learning && own[$0].isTaken == true && own[$0].due > 100 } && own["melody:2"].stage == .known && own["melody:12"].stage == .waiting)
        for _ in 0..<60 { #expect(!["melody:1", "melody:2", "melody:3", "melody:4"].contains(own.next())) }
    }

    /// Of Leaving notes out each step takes help away: with the whole tune the three before it count as known, and the chord comes.
    @Test func theStepsBeforeCountAsKnownToo() {
        let own = course(.spare), said = own.say(.easy, of: "tune")
        #expect(said.next == "chord" && said.easier == 3 && own.words(said) == "“The whole tune” counts as known, with 3 easier ones. Next: The chord")
    }

    /// Its first step is too hard: the same on easier pages, as long as there are any.
    @Test func easierPagesForTheFirstStep() {
        let own = course(.spare), level = own.pageLevel(.first)
        #expect(level == 2 && own.words(own.say(.hard, of: "first")) == "“The first beat”: easier music comes" && own.pageLevel(.first) == 1)
        #expect(own.words(own.say(.hard, of: "first")) == "“The first beat” begins anew: nothing is easier here")
    }

    /// Of Rhythm the easier ones of its group and the plain ones, played in no harder way; three to a beat is another matter than eighths off the beat.
    @Test func whichRhythmsAreEasier() {
        let own = course(.rhythm)
        _ = own.say(.easy, of: "offbeats:2")
        let known = Set(own.path.filter { isKnown(own, $0) })
        #expect(known == ["quarters:1", "quarters:2", "eighths:1", "eighths:2", "rests:1", "rests:2", "accents:1", "accents:2", "dotted:1", "dotted:2", "offbeats:1", "offbeats:2"], "\(known.sorted())")
    }

    /// What was itself too hard is no step back: down twice, up, and down again.
    @Test(arguments: paths) func notBackToWhatWasTooHard(_ subject: Subject) throws {
        let own = course(subject), first = own.things[own.ladder[own.ladder.count / 2]]![0]
        let second = try #require(own.say(.hard, of: first).next), third = try #require(own.say(.hard, of: second).next)
        guard let then = own.say(.hard, of: third).next else { return }
        #expect(!Set([first, second, third].map(own.thing)).contains(own.thing(then)), "\(first), \(second), \(third), then \(then)")
        #expect(own.held.keys.allSatisfy { own.thing(own.next()) != $0 })
    }

    // MARK: Sight reading

    /// Music at this level, for a reader at that level: a whole level up from the higher one of them, or down from the lower one.
    @Test(arguments: [(3.0, 3.0, Level.easy, 4.0), (3, 3, .hard, 2), (3, 4, .easy, 4.5), (3, 2, .easy, 4), (3, 2, .hard, 1.5), (3, 4, .hard, 2), (10, 10, .easy, 10), (0, 0, .hard, 0)])
    func levelsOfReading(_ reader: Double, _ music: Double, _ level: Level, _ new: Double) {
        let own = course(.keys)
        own.move(to: reader)
        let said = own.say(level, of: "", reading: music, .timed)
        #expect(abs(own.level("") - new) < 0.01, "\(own.level(""))")
        #expect(said.isAgain == (new != reader) && said.next == nil)
    }

    /// Reading in free tempo and transposing at sight have levels of their own.
    @Test func eachWayOfReadingHasItsLevel() {
        let own = course(.keys)
        own.move(to: 4)
        let free = own.freeLevel, shifted = own.shiftedLevel
        _ = own.say(.easy, of: "", reading: free, .free)
        #expect(abs(own.freeLevel - free - 1) < 0.01 && own.shiftedLevel == shifted && own.level("") == 4)
        _ = own.say(.easy, of: "", reading: shifted, .shifted)
        #expect(abs(own.shiftedLevel - shifted - 1) < 0.01 && own.level("") == 4)
    }

    // MARK: Technique

    /// One exercise in one key: known in it, the next one of its group comes in the same key. Too hard: the one before, and it comes back once that is known.
    @Test func technique() throws {
        let own = course(.technique), part = "Scales", all = own.exercises(in: part), key = all[2].keys[0]
        own.focus(on: part)
        let up = own.say(.easy, of: all[2], key), named = try #require(up.next)
        #expect(Speeds.shared.rests(all[2].id, key) && Speeds.shared.last["\(all[2].id):\(key)"]?.tempo ?? 0 >= all[2].goal)
        guard case .climb(let first, let climb) = own.nextTurn(own.settings.push) else { Issue.record("no exercise comes"); return }
        #expect("\(first.id):\(climb.key)" == named && first.id != all[2].id)
        let down = own.say(.hard, of: first, climb.key), back = try #require(down.next)
        #expect(back == "\(all[2].id):\(key)")
        #expect(own.isHeld(first, climb.key))
        guard case .climb(let second, let again) = own.nextTurn(own.settings.push) else { Issue.record("no exercise comes"); return }
        #expect("\(second.id):\(again.key)" == back)
        #expect(own.say(.easy, of: second, again.key).next == named && !own.isHeld(first, climb.key))
    }

    /// From every exercise: the next one is harder and the one before easier, where there is one. The most frequent ones come first on the path, whether they are harder or not.
    @Test func techniqueNeverGoesTheWrongWay() {
        let own = course(.technique)
        func hard(_ id: String) -> Double { Drill(id).map { $0.source.level + $0.level }! }
        for part in own.parts {
            let all = own.exercises(in: part), levels = all.map { hard($0.group) }
            for exercise in all {
                for level in Level.allCases {
                    let undo = own.wayBack(), here = hard(exercise.group)
                    guard let next = own.say(level, of: exercise, exercise.keys[0]).next else {
                        #expect(level == .hard ? !levels.contains { $0 < here - 0.01 } : all.last!.id == exercise.id, "\(level.rawValue): nothing after \(exercise.id)")
                        undo()
                        continue
                    }
                    let there = hard(next.split(separator: ":").dropLast().joined(separator: ":"))
                    if level == .hard || levels.contains(where: { $0 > here + 0.25 }) { #expect(level == .easy ? there > here : there < here, "\(level.rawValue): \(exercise.id) \(here), then \(next) \(there)") }
                    undo()
                }
            }
        }
    }

    /// A wider leap in the same scale, not a smaller one in a harder scale; a harder scale with the same movement.
    @Test(arguments: [("major:leap.1-1.7.t", Level.easy, "major:leap.1-1.12.t"), ("major:leap.1-1.7.t", .hard, "major:leap.1-1.4.t"), ("major:run", .easy, "harmonic:run"), ("harmonic:run", .hard, "major:run")])
    func theNextExercise(_ id: String, _ level: Level, _ next: String) throws {
        let own = course(.technique), exercise = try #require(own.parts.flatMap(own.exercises).first { $0.id == id })
        let came = own.say(level, of: exercise, exercise.keys[0]).next
        #expect(came?.hasPrefix(next + ":") == true, "\(came ?? "nothing")")
    }

    /// The same leap comes with one hand after the other and with both: their names tell them apart.
    @Test func leapsHaveNamesOfTheirOwn() {
        let own = course(.technique), all = own.exercises(in: "Leaps").map { own.title("\($0.id):\($0.keys[0])") }
        #expect(all.count > 10 && Set(all).count == all.count, "\(all)")
    }

    /// All is too hard: what is easier comes, and the easiest of all slower and slower, down to the slowest tempo that there is; there it rests until tomorrow.
    @Test func slowerAndSlower() throws {
        let own = course(.technique, .byGroups)
        var id = "", key = 0, tempos: [Int] = [], said = Said(level: .hard, item: "", isAgain: true), all: [String] = []
        while said.isAgain || said.next != nil, all.count < 60 {
            guard case .climb(let exercise, let climb) = own.nextTurn(own.settings.push) else { break }
            if exercise.id != id { (id, tempos) = (exercise.id, []) }
            key = climb.key; tempos.append(climb.tempo); all.append("\(id) \(key) at \(climb.tempo)")
            // As its page leaves it.
            _ = Speeds.shared.keep(climb, of: id, clean: nil)
            said = own.say(.hard, of: exercise, key)
        }
        #expect(tempos.count > 1 && zip(tempos, tempos.dropFirst()).allSatisfy { $0 > $1 }, "\(all)")
        #expect(tempos.first == 60 && tempos.last == 20, "\(all)")
        #expect(!said.isAgain && said.next == nil && Speeds.shared.rests(id, key), "\(all), then \(said)")
    }
}

/// The two buttons in whole sessions of Automatic practice: what is pressed gives its place at once.
@MainActor struct LevelSessionTests {
    init() { begin() }

    nonisolated static let trainings: [Subject] = [.notes, .byEar, .shift, .chords, .theory, .rhythm, .harmony, .leads, .transposing, .solo, .spare, .technique, .keys]
    enum Moment: CaseIterable { case before, during, after }

    private func there(_ subject: Subject) -> Bool { (subject != .leads || LeadBook.isThere) && (subject != .keys || Bank.isThere) && (subject != .spare || Library.isThere) }

    /// It begins, with a check-up long over.
    private func day(_ subject: Subject, _ settings: Settings = Settings(), started: Bool = true) -> Rounds {
        let day = Rounds([subject], settings)
        day.practice.start(); day.begin(started: started)
        return day
    }
    private func come(_ day: Rounds, _ moment: Moment) async throws {
        switch moment {
        case .before: await go(20) { day.isOpen || day.stands != nil }
        case .during:
            await go(20) { day.isOpen }
            if let hand = day.hand, let reader = day.engine as? SightReader { hand.go(Clock.now + 120) { reader.phase == .playing && !reader.passages[reader.playing].heard.isEmpty } } else { await go(1) }
        case .after:
            if let hand = day.hand, let reader = day.engine as? SightReader { hand.go(Clock.now + 300) { reader.answered > 0 } } else if day.engine is Soloist { await go(60) } else {
                await day.answer()
            }
        }
        try #require(day.stands != nil)
    }

    /// Before, during and after a round the other thing stands there after the press, the next one named above it, and the session goes on with it.
    @Test(arguments: trainings, Moment.allCases) func tooEasy(_ subject: Subject, _ moment: Moment) async throws {
        guard there(subject) else { return }
        // A question stands there only once it was begun.
        let isAsked = [.notes, .shift, .chords, .theory].contains(subject), day = day(subject, started: moment != .before || isAsked)
        try await come(day, moment)
        let old = try #require(day.stands), number = (day.engine as? SightReader)?.playing
        day.press(.easy)
        let words = try #require(Notices.shared.open?.text)
        #expect((subject == .keys ? ["Harder music"] : ["counts as known", ". Next: "]).allSatisfy(words.contains), "\(words)")
        await go(20) { day.stands != nil }
        let new = try #require(day.stands)
        #expect(new != old, "\(old) stays")
        if let number, let reader = day.engine as? SightReader { #expect(reader.playing > number && reader.passages[number].isSkipped) }
        await day.play(60) { day.practice.stage != .training }
        #expect(day.practice.stage != .training || day.stands != nil)
        day.engine.stop()
    }

    /// Of Technique what was too easy does not come back where an exercise lies between it and the one that is too hard: five notes of harmonic minor, its whole scale, then the whole scale of major.
    @Test(arguments: Moment.allCases) func tooHardInTechnique(_ moment: Moment) async throws {
        func level(_ stands: String) throws -> Double { let drill = try #require(Drill(String(stands.prefix { $0 != "~" }.split(separator: ":").prefix(2).joined(separator: ":")))); return drill.source.level + drill.level }
        let day = day(.technique, .byGroups)
        var row: [String] = []
        for _ in 0..<2 {
            await go(20) { day.stands != nil }
            row.append(try #require(day.stands))
            day.press(.easy)
        }
        try await come(day, moment)
        row.append(try #require(day.stands))
        day.press(.hard)
        #expect(Notices.shared.open?.text.contains("waits. Next: ") == true, "\(Notices.shared.open?.text ?? "nothing is said")")
        await go(20) { day.stands != nil }
        let new = try #require(day.stands)
        #expect(try level(row[1]) <= level(new) && level(new) < level(row[2]), "\(row), then \(new)")
        day.engine.stop()
    }

    /// In the key of the day the level before comes back, of the same exercise in the same key.
    @Test(arguments: Moment.allCases) func tooHardInTheKeyOfTheDay(_ moment: Moment) async throws {
        let day = day(.technique)
        var row: [String] = []
        for _ in 0..<2 {
            await go(20) { day.stands != nil }
            row.append(try #require(day.stands))
            day.press(.easy)
        }
        try await come(day, moment)
        row.append(try #require(day.stands))
        #expect(Set(row).count == 3 && row.allSatisfy { $0.contains(":7~") }, "\(row)")
        day.press(.hard)
        #expect(Notices.shared.open?.text.contains("waits. Next: ") == true, "\(Notices.shared.open?.text ?? "nothing is said")")
        await go(20) { day.stands != nil }
        #expect(day.stands == row[1], "\(row), then \(day.stands ?? "nothing")")
        day.engine.stop()
    }

    /// Two steps up and one down: the one before stands there again.
    @Test(arguments: trainings.filter { ![.keys, .technique].contains($0) }, Moment.allCases) func tooHard(_ subject: Subject, _ moment: Moment) async throws {
        guard there(subject) else { return }
        let day = day(subject), course = try #require(day.courses[subject])
        var row: [String] = []
        for _ in 0..<2 {
            await go(20) { day.stands != nil }
            row.append(try #require(day.stands))
            day.press(.easy)
        }
        try await come(day, moment)
        row.append(try #require(day.stands))
        day.press(.hard)
        #expect(Notices.shared.open?.text.contains("waits. Next: ") == true, "\(Notices.shared.open?.text ?? "nothing is said")")
        await go(20) { day.stands != nil }
        let new = try #require(day.stands)
        #expect(moment == .after || day.thing(new, course) == day.thing(row[1], course), "\(row), then \(new)")
        #expect(new != row[2])
        day.engine.stop()
    }

    /// "Undo" in the message: what was too easy by mistake stands there again, and counts as before.
    @Test(arguments: trainings.filter { $0 != .keys }, Level.allCases) func undone(_ subject: Subject, _ level: Level) async throws {
        guard there(subject) else { return }
        let day = day(subject), course = try #require(day.courses[subject])
        if level == .hard { await go(20) { day.stands != nil }; day.press(.easy) }
        await go(20) { day.stands != nil }
        let old = try #require(day.stands), state = course[old]
        day.press(level)
        await go(3)
        #expect(Notices.shared.open?.button == "Undo")
        Notices.shared.accept()
        await go(20) { day.stands != nil }
        #expect(day.stands == old)
        #expect(course[old].stage == state.stage && course[old].steps == state.steps, "\(course[old]), before \(state)")
        day.engine.stop()
    }

    /// After the five minutes nothing new begins, also where it is asked for by a press.
    @Test(arguments: Level.allCases) func afterTheTimeNothingNewComes(_ level: Level) async throws {
        let day = day(.rhythm)
        if level == .hard { await go(20) { day.stands != nil }; day.press(.easy) }
        await go(20) { day.stands != nil }
        try #require(day.stands != nil && day.practice.stage == .training)
        for _ in 0..<65 { Clock.now += 5; day.practice.practise() }
        try #require(day.practice.block!.seconds > 300)
        day.press(level)
        await go(3)
        #expect(day.practice.stage != .training)
        day.engine.stop()
    }

    /// What came after a press is skipped, too, and the app is closed: the next time something else begins.
    @Test(arguments: trainings, Level.allCases) func skippedAfterIt(_ subject: Subject, _ level: Level) async throws {
        guard there(subject) else { return }
        let home = scratch.appending(path: UUID().uuidString)
        for isFirst in [true, false] {
            let day = Rounds([subject], in: home)
            day.practice.start(); day.begin()
            await go(20) { day.isOpen }
            #expect(day.isOpen, "\(isFirst ? "the first time" : "after the restart") nothing begins: \(day.practice.stage), new today \(day.courses[subject]!.begunToday), at work \(day.courses[subject]!.areas(new: 1).map { "\($0.area.part) \($0.isNew)" }), had its turn \(day.courses[subject]!.trained)")
            if isFirst {
                day.press(level)
                await go(20) { day.isOpen }
                day.engine.skip(nil)
                day.hand?.skipped()
                await go(1)
            }
            day.engine.stop()
            day.courses.flush()
        }
    }

    /// A pause right after a press, while the next one is not begun: that one stands there again when it goes on, not the one that was left.
    @Test(arguments: trainings, Level.allCases) func pausedAfterIt(_ subject: Subject, _ level: Level) async throws {
        guard there(subject) else { return }
        let day = day(subject)
        if level == .hard { await go(20) { day.stands != nil }; day.press(.easy) }
        await go(20) { day.isOpen }
        let old = try #require(day.stands)
        day.press(level)
        await go(20) { day.stands != nil }
        let new = try #require(day.stands)
        #expect(new != old || subject == .keys, "\(old) stays")
        day.engine.hold()
        await go(5)
        day.goOn()
        await go(20) { day.stands != nil }
        #expect(day.stands == new)
        await day.play(60) { day.practice.stage != .training }
        #expect(day.practice.stage != .training || day.stands != nil)
        day.engine.stop()
    }

    /// Ten presses as fast as a finger can: ten times another one, and nothing stands still.
    @Test(arguments: trainings) func tenInARow(_ subject: Subject) async throws {
        guard there(subject) else { return }
        let day = day(subject)
        for number in 0..<10 {
            await go(20) { day.stands != nil }
            let old = day.stands
            day.press(number % 4 == 3 ? .hard : .easy)
            await go(0.1)
            #expect(day.stands != old || day.practice.stage != .training, "\(number): \(old ?? "nothing")")
            guard day.practice.stage == .training else { break }
        }
        await day.play(60) { day.practice.stage != .training }
        #expect(day.practice.stage != .training || day.stands != nil)
        day.engine.stop()
    }

    /// Once the hardest was too easy as well nothing of it is played again in that session: its block ends, and it does not come back after another one.
    @Test func everythingIsTooEasy() async throws {
        let day = day(.byEar)
        var stood: [String] = []
        while day.practice.stage == .training, stood.count < 30 {
            await go(20) { day.stands != nil || day.practice.stage != .training }
            guard day.practice.stage == .training, let item = day.stands else { break }
            stood.append(item)
            day.press(.easy)
            await go(1)
        }
        #expect(stood.count > 2 && Set(stood).count == stood.count, "\(stood)")
        #expect(day.practice.stage != .training)
        day.engine.stop()
    }

    /// In a check-up "Too easy" counts as right and "Too hard" as not known: all of the one leads far, all of the other ends it at the beginning.
    @Test(arguments: trainings.filter { $0 != .keys }) func inACheckUp(_ subject: Subject) async throws {
        guard there(subject) else { return }
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var found: [Level: Double] = [:]
        for level in Level.allCases {
            settle()
            let day = day(subject), course = try #require(day.courses[subject])
            var taps = 0
            while day.practice.stage == .training, day.isCheckUp || day.stands == nil, taps < 300 {
                await go(20) { day.stands != nil || day.practice.stage != .training }
                guard day.practice.stage == .training, day.isCheckUp else { break }
                day.press(level); taps += 1
                await go(0.5)
            }
            #expect(taps > 0 && taps < 300 && !course.awaitsPlacement, "\(level.rawValue): \(taps) taps")
            // Of Technique it finds the tempos at which each kind begins.
            found[level] = subject == .technique ? course.exercises(in: "Scales").reduce(0) { $0 + course.start($1) } : Double(course.path.filter { course[$0].stage == .known || course[$0].isTaken == true }.count)
            day.engine.stop()
        }
        #expect(found[.easy]! > found[.hard]!, "\(found)")
        #expect(found[.hard]! == 0 || subject == .technique, "\(found)")
    }

    // MARK: The player's own verdict

    /// It is asked how it went; the mistakes are pointed out; the app's verdict stands beside the player's.
    enum Asked: CaseIterable { case asked, marking, told }
    nonisolated static let presses = Asked.allCases.flatMap { stage in Level.allCases.map { (stage: stage, level: $0) } }

    /// A session with it, the exercises in time: in free tempo nobody is asked.
    private func asking(_ subject: Subject) throws -> Rounds {
        let day = Rounds([subject], try Settings(saved: Data(#"{"verdictEverywhere":true,"byEar":{"isFree":false},"harmony":{"isFree":false}}"#.utf8)))
        // The first melody of all goes by its notes alone, and there nobody is asked.
        day.courses[.byEar]?.phraseWasRight()
        day.practice.start(); day.begin()
        return day
    }
    /// Something is played or answered, until it is asked how it went.
    private func come(_ day: Rounds, to stage: Asked) async throws {
        let verdict = day.engine.verdict, end = Clock.now + 400
        while !verdict.isOpen, Clock.now < end, day.practice.stage == .training {
            if let hand = day.hand { hand.go(end) { verdict.isOpen || day.practice.stage != .training } } else if day.engine is Soloist {
                day.engine.key(60, true, at: Clock.now, velocity: 80)
                await go(0.3) { verdict.isOpen }
                day.engine.key(60, false, at: Clock.now, velocity: 0)
                await go(0.7) { verdict.isOpen }
            } else { await day.answer() }
            day.practice.practise()
            await go(0)
        }
        try #require(verdict.isOpen, "nobody asks")
        // A single note has no place to mark: there the app's verdict comes at once.
        if stage != .asked { verdict.act(.left) }
        if stage == .told, verdict.isAsking { verdict.act(.middle) }
    }

    /// Also there one press is enough: the question how it went is gone, what was played counts by the press, and the next one is asked or counted off by itself.
    @Test(arguments: trainings, presses) func whereItIsAskedHowItWent(_ subject: Subject, _ press: (stage: Asked, level: Level)) async throws {
        guard there(subject) else { return }
        let day = try asking(subject), course = try #require(day.courses[subject]), verdict = day.engine.verdict
        // At its slowest tempo the first rhythm would rest until tomorrow: a step higher something is easier.
        if subject == .rhythm, press.level == .hard { await go(20) { day.stands != nil }; day.press(.easy) }
        try await come(day, to: press.stage)
        let old = try #require(day.stands), number = (day.engine as? SightReader)?.playing
        day.press(press.level)
        #expect(!verdict.isOpen)
        let words = try #require(Notices.shared.open?.text)
        // An exercise of the book has a key and a grade, and the next one is named.
        if subject == .keys { #expect((press.level == .easy ? ["Harder music", "counts as known"] : ["asie", "waits. Next: "]).contains { words.contains($0) }, "\(words)") } else if press.level == .easy {
            #expect(words.contains("counts as known") && words.contains(". Next: "), "\(words)")
            if subject != .technique { #expect(course[old].stage == .known, "\(old): \(course[old])") }
        }
        await go(20) { day.isOpen }
        #expect(day.isOpen && (press.level == .hard || day.stands != old), "\(old), then \(day.stands ?? "nothing")")
        if let number, let reader = day.engine as? SightReader { #expect(reader.playing > number && reader.atVerdict == nil) }
        // It goes on, up to the next question how it went.
        try await come(day, to: .asked)
        day.engine.stop()
    }

    /// In a check-up it counts once: in place of a verdict as the button says, after the app's as the app has said.
    @Test(arguments: trainings.filter { $0 != .keys }, presses) func whereACheckUpAsksHowItWent(_ subject: Subject, _ press: (stage: Asked, level: Level)) async throws {
        guard there(subject) else { return }
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let day = try asking(subject), verdict = day.engine.verdict
        try await come(day, to: press.stage)
        try #require(day.isCheckUp)
        let number = (day.engine as? SightReader)?.playing
        day.press(press.level)
        #expect(!verdict.isOpen)
        await go(20) { day.isOpen || day.practice.stage != .training }
        #expect(day.isOpen || day.practice.stage != .training)
        if let number, let reader = day.engine as? SightReader, reader.phase == .playing { #expect(reader.playing > number && reader.atVerdict == nil) }
        day.engine.stop()
    }

    /// "Too hard" in place of the verdict is one miss, also where the page is left right after it: what was played does not count beside it.
    @Test(arguments: [Subject.notes, .chords, .theory]) func inPlaceOfAVerdictItIsOneMiss(_ subject: Subject) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let day = try asking(subject), own = try #require(day.engine as? any Asking)
        try await come(day, to: .asked)
        try #require(day.isCheckUp)
        let old = own.score
        day.press(.hard)
        own.stop()
        #expect((own.score.right, own.score.answers) == (old.right, old.answers + 1))
    }

    // MARK: Chosen by hand

    nonisolated static let byHand: [(Subject, String)] = [
        (.notes, #"{"autoNotes":false}"#), (.chords, #"{"autoChords":false}"#), (.theory, #"{"autoTheory":false}"#), (.byEar, #"{"autoByEar":false}"#), (.rhythm, #"{"autoRhythm":false}"#),
        (.harmony, #"{"autoHarmony":false}"#), (.leads, #"{"autoLeads":false}"#), (.transposing, #"{"autoTransposing":false}"#), (.solo, #"{"autoSolo":false}"#), (.technique, #"{"autoTechnique":false}"#),
        (.keys, #"{"autoKeys":false}"#), (.shift, #"{"autoShift":false}"#), (.spare, #"{"autoSpare":false}"#)]

    /// Opened by itself, with what is chosen: another thing comes, and what is chosen stays as it was set.
    @Test(arguments: byHand, Level.allCases) func openedByItself(_ own: (subject: Subject, saved: String), _ level: Level) async throws {
        guard there(own.subject) else { return }
        let settings = try Settings(saved: Data(own.saved.utf8)), day = Rounds([own.subject], settings)
        day.open(own.subject, settings)
        for _ in 0..<3 {
            await go(20) { day.stands != nil }
            let old = try #require(day.stands)
            day.press(level)
            await go(20) { day.stands != nil }
            #expect(day.stands != nil && (day.stands != old || level == .hard), "\(old) stays")
        }
        day.engine.stop()
        // The next session begins with what is chosen, as it was set.
        #expect(day.courses[own.subject]!.settings == settings)
        day.courses[own.subject]!.begin()
        #expect(day.courses[own.subject]!.swaps.places.isEmpty)
    }

    nonisolated static let music: [(saved: String, level: Level, next: Transposing.Kind)] = [
        // Between these two stand the player's own chords under a tune: there are none yet.
        (#""transposing":{"music":["tunes"]}"#, .easy, .leads), (#""transposing":{"music":["leads"]}"#, .hard, .tunes),
        // After lead sheets stand hymns, which need 29 keys.
        (#""keyCount":28,"transposing":{"music":["leads"]}"#, .easy, .songs)]

    /// One kind of music to transpose is chosen: the next one that can come takes its place, harder or easier, as another rhythm does where one is chosen.
    @Test(.enabled(if: LeadBook.isThere && Library.isThere, "this copy of the app has no music"), arguments: music) func anotherKindThanTheOneThatIsChosen(_ own: (saved: String, level: Level, next: Transposing.Kind)) throws {
        let sitting = try Sitting(.transposing, #"{"autoTransposing":false,\#(own.saved)}"#), reader = sitting.reader
        reader.skip(own.level); sitting.hand.skipped()
        #expect(reader.phase == .playing && reader.passages[reader.playing].item.flatMap(Transposing.kind) == own.next, "\(reader.passages[reader.playing].item ?? "nothing")")
        reader.stop()
    }

    nonisolated static let pages: [(step: String, listens: Bool, level: Level, then: String)] = [("stage", false, .hard, "choir"), ("stage", true, .hard, "choir"), ("tune", true, .easy, "chord")]

    /// A page of several lines, or one that the app plays first: what was still to come of it goes with it, also after "Undo".
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: pages) func thePageGoesWithItsLines(_ own: (step: String, listens: Bool, level: Level, then: String)) async throws {
        let day = try pages(#""step":"\#(own.step)","levelLow":10,"levelHigh":60,"listens":\#(own.listens)"#)
        #expect(day.stands == own.step)
        day.press(own.level)
        #expect(day.stands == own.then)
        Notices.shared.accept()
        #expect(day.stands == own.step)
        day.engine.stop()
    }
    private func pages(_ spare: String) throws -> Rounds {
        let settings = try Settings(saved: Data(#"{"autoSpare":false,"spare":{\#(spare)}}"#.utf8)), day = Rounds([.spare], settings)
        day.open(.spare, settings)
        return day
    }

    /// What the player chooses after a press holds: the first beats, then the whole tune again, which was too easy before.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func whatIsChosenAfterItHolds() throws {
        let day = try pages(#""step":"tune","levelLow":10,"levelHigh":60"#), reader = try #require(day.engine as? SightReader)
        day.press(.easy)
        #expect(day.stands == "chord")
        var settings = day.courses[.spare]!.settings
        for step in [SpareStep.first, .tune] {
            settings.spare.step = step
            reader.adopt(settings)
            #expect(day.stands == step.rawValue)
        }
        reader.stop()
    }

    /// Nothing is easier than the first beats: pages come that are a level easier than those that are chosen, and the message says so.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func easierPagesThanChosen() throws {
        let day = try pages(#""step":"first","levelLow":50,"levelHigh":50"#), reader = try #require(day.engine as? SightReader)
        func level() throws -> Double { try #require(reader.passages[reader.playing].level) }
        #expect(try abs(level() - 5) < 0.55)
        day.press(.hard)
        #expect(try day.stands == "first" && abs(level() - 4) < 0.55)
        #expect(Notices.shared.open?.text == "“The first beat”: easier music comes")
        reader.stop()
    }

    /// Of the book alone on four octaves the exercises two grades higher come, one after the other, and each lies on the keys.
    @Test(.enabled("this copy of the app has no exercises of the book") { await Bank.isThere }) func theBookOnFewKeys() throws {
        var settings = try Settings(saved: Data(#"{"autoKeys":false,"grade":2}"#.utf8))
        (settings.reading.chosen, settings.keyCount, settings.keyRange) = ([Reading.book], 49, 36...84)
        let own = Sitting(.keys, with: settings), reader = own.reader
        #expect(reader.passages[reader.playing].grade == 2)
        reader.skip(.easy); own.hand.skipped()
        for _ in 0..<20 {
            let passage = reader.passages[reader.playing]
            #expect(reader.phase == .playing && passage.grade == 4 && passage.piece.lies(on: settings.room, settings.options), "\(passage.id) of grade \(passage.grade ?? 0), \(reader.phase)")
            reader.skip(); own.hand.skipped()
        }
        reader.stop()
    }
}

/// A piece by itself, and the steps of "Learn it step by step".
@MainActor struct LevelPieceTests {
    init() { begin(); Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString)) }

    /// Sixteen bars for both hands, at 100 quarter notes a minute.
    private func piece(both: Bool = true, times: Int = 8) -> Work {
        let right = Array(repeating: "C4:4 D4:4 E4:4 F4:4 | G4:2 E4:2", count: times).joined(separator: " | "), left = Array(repeating: "C3:2 G3:2 | E3:2 C3:2", count: times).joined(separator: " | ")
        var sheet = sheet(both ? [(0, right), (1, left)] : [(0, right)], title: "Little tune")
        sheet.tempo = 100
        let own = Work(id: Pieces.newID(), sheet: sheet, source: .hand)
        Pieces.shared.save(own)
        return Pieces.shared[own.id]!
    }
    private func open(_ own: Work, _ tempo: Int = 100, with settings: Settings = Settings(), _ more: (inout SightReader.Part) -> Void = { _ in }) -> Sitting {
        var part = SightReader.Part(id: own.id, bars: own.sheet.bars.indices, tempo: tempo)
        more(&part)
        return Sitting(.passages, with: settings, part)
    }
    /// What the page says of the piece that stands there: "right hand alone · in free tempo", or its tempo.
    private func now(_ own: Sitting) -> String {
        let reader = own.reader
        guard reader.phase != .stopped else { return "over" }
        let passage = reader.passages[reader.playing], hand = passage.hand.map { $0 == 0 ? "right" : "left" }
        return [hand, reader.isFree ? "free" : "\(passage.tempo)"].compactMap { $0 }.joined(separator: " ")
    }
    private func press(_ level: Level, _ own: Sitting, _ times: Int = 1) -> [String] {
        (0..<times).map { _ in own.reader.skip(level); own.hand.skipped(); return now(own) }
    }

    /// Slower by a tenth of its tempo each time, then in free tempo, then the right hand alone; the same way up again, through the left hand. At its own tempo it is known, and it is over.
    @Test func downAndUp() {
        let own = open(piece())
        #expect(now(own) == "100")
        #expect(press(.hard, own, 7) == ["90", "80", "70", "60", "free", "right free", "right free"])
        #expect(press(.easy, own, 8) == ["left free", "free", "60", "70", "80", "90", "100", "over"])
    }

    /// Asked how it went, too: the same slower, or it is over.
    @Test(arguments: [(Level.hard, "90"), (.easy, "over")]) func whereItIsAskedHowItWent(_ level: Level, _ then: String) throws {
        let own = open(piece(), with: try Settings(saved: Data(#"{"verdictEverywhere":true}"#.utf8))), reader = own.reader
        own.hand.go(Clock.now + 200) { reader.verdict.isOpen }
        try #require(reader.verdict.isAsking)
        #expect(press(level, own) == [then] && !reader.verdict.isOpen && reader.phase == (level == .hard ? .playing : .stopped))
    }

    /// For one hand, chosen or written so, free tempo is the easiest.
    @Test(arguments: [false, true]) func oneHand(_ isChosen: Bool) {
        let own = open(piece(both: isChosen), 70) { $0.hand = 0 }
        #expect(press(.hard, own, 3) == ["right 60", "right free", "right free"])
    }

    /// Faster when it is clean: it goes on from the new tempo, and above it.
    @Test func thatGetsFaster() throws {
        let own = open(piece(), 60) { $0.pushes = true }
        #expect(press(.easy, own, 2) == ["70", "80"])
        try own.until { $0.reader.passages[$0.reader.playing].tempo > 80 }
        own.reader.stop()
    }

    /// Before, during and after a round, and paused: the next tempo stands there at once.
    @Test(arguments: ["ready", "playing", "paused"]) func atAnyTime(_ moment: String) throws {
        let own = open(piece()) { $0.repeats = true }, reader = own.reader
        if moment != "ready" { try own.until { _ in reader.phase == .playing && reader.passages[reader.playing].heard.count > 3 } }
        if moment == "paused" { reader.pause() }
        #expect(press(.hard, own) == ["90"])
        #expect(reader.phase == (moment == "paused" ? .ready : .playing))
        if moment == "paused" { own.hand.again(); reader.resume() }
        try own.until { _ in reader.answered > 1 }
        reader.stop()
    }

    /// "Undo" brings back the tempo that it had, and a piece that is over by it is not known.
    @Test func undone() {
        let piece = piece(), own = open(piece)
        #expect(press(.hard, own, 2) == ["90", "80"])
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "90")
        own.reader.stop()
    }

    private func twoMovements() throws -> Work {
        var own = piece(), sheet = own.sheet
        try #require(sheet.movements.count == 1 && sheet.bars.count == 16)
        // The bars are numbered anew there.
        sheet.bars[6].isFirst = true
        own = Work(id: Pieces.newID(), sheet: sheet, source: .hand)
        Pieces.shared.save(own)
        try #require(own.sheet.movements.count == 2)
        return own
    }

    /// Of a piece with two movements the second one comes after the first was too easy, and it waits for the player.
    @Test func theNextMovement() throws {
        let session = open(try twoMovements()), reader = session.reader
        // Where its bars begin, and where the last one ends.
        #expect(reader.passages[0].bars.count == 7)
        _ = press(.easy, session)
        #expect(reader.phase == .ready && reader.isBetween && reader.passages[1].bars.count == 11)
        #expect(press(.easy, session) == ["over"])
    }

    /// From the panel that asks how it went it begins at once, as after "Continue" there; the same at a slower tempo does so by itself.
    @Test(arguments: [(Level.easy, 1), (.hard, 0)]) func fromThePanelTheNextMovementBegins(_ level: Level, _ begins: Int) throws {
        let settings = try Settings(saved: Data(#"{"verdictEverywhere":true}"#.utf8)), session = open(try twoMovements(), with: settings), reader = session.reader, run = WorkRun(waiting: false)
        session.hand.go(Clock.now + 200) { reader.verdict.isOpen }
        try #require(reader.verdict.isAsking)
        var begun = 0
        run.leave(level, .init(engine: reader, settings: settings, home: .passages, statistics: Statistics(scratch.appending(path: UUID().uuidString))) { if !$0 { begun += 1 } })
        #expect(begun == begins)
        reader.stop()
    }

    // MARK: A passage in Automatic practice

    /// Both hands, the other keys, in the piece, by heart: one press each up, and each of them down again. Where hands apart are chosen the right and the left come before.
    @Test(arguments: [(false, ["~own"]), (true, ["~right", "~left", "~own"])]) func aPassage(_ isApart: Bool, _ begins: [String]) throws {
        let own = piece(), id = try #require(Pieces.shared.add(1..<5, of: own.id)).id
        var settings = Settings(); settings.pieces.apart = isApart
        func course() -> Course { let own = Course(.passages, settings, scratch.appending(path: UUID().uuidString)); (own.today, Speeds.shared.today) = ({ 100 }, { 100 }); own.begin(); own.focus(on: id); return own }
        func short(_ name: String?) -> String { name.map { String($0.dropFirst(id.count)) } ?? "-" }
        let all = course()
        guard case .climb(var exercise, var climb) = all.nextTurn(all.settings.push) else { Issue.record("nothing comes"); return }
        var row = [short("\(exercise.id):\(climb.key)")]
        while let next = all.say(.easy, of: exercise, climb.key).next, row.count < 40 {
            row.append(short(next))
            guard case .climb(let other, let own) = all.nextTurn(all.settings.push) else { Issue.record("nothing comes after \(row)"); return }
            #expect("\(other.id):\(own.key)" == next)
            (exercise, climb) = (other, own)
        }
        let first = row[0].split(separator: ":").last!
        #expect(Array(row.prefix(begins.count + 1)) == (begins + [""]).map { "\($0):\(first)" }, "\(row)")
        // Every key with the page, the bars in their place, every key by heart.
        let kinds = row.dropFirst(begins.count).map { String($0.prefix { $0 != ":" }) }
        #expect(kinds == Array(repeating: "", count: 15) + ["~in"] + Array(repeating: "~heart", count: 15) && Set(row).count == row.count, "\(row)")
        var back: [String] = []
        while let next = all.say(.hard, of: exercise, climb.key).next, back.count < 40 {
            back.append(short(next))
            guard case .climb(let other, let own) = all.nextTurn(all.settings.push) else { Issue.record("nothing comes after \(back)"); return }
            (exercise, climb) = (other, own)
        }
        #expect(back == row.dropLast().reversed(), "\(back)")
    }

    // MARK: Step by step

    private func learn(_ own: Work, _ kind: PieceTurns.Kind) throws -> Sitting {
        let turns = PieceTurns.shared
        return Sitting(.passages, with: Settings(), try #require(turns.part(of: turns.step(kind, of: own, Settings()), Settings())))
    }

    /// The whole in free tempo is too easy: the first section comes on the same page, then the next one, and so on to the end of the cycle. In the next cycle the run with the metronome comes after the whole, and the piece is put away.
    @Test func stepByStep() throws {
        let piece = piece(times: 20), turns = PieceTurns.shared, sections = piece.sections(of: 4)
        try #require(sections.count > 2)
        func all(_ first: PieceTurns.Kind) throws -> [PieceTurns.Kind?] {
            let own = try learn(piece, first)
            var kinds: [PieceTurns.Kind?] = []
            for _ in 0..<20 where own.reader.phase != .stopped { _ = press(.easy, own); kinds.append(Pieces.shared.stepped?.stage) }
            #expect(own.reader.phase == .stopped)
            return kinds
        }
        #expect(try all(.free) == sections.map(PieceTurns.Kind.section) + [nil])
        #expect(turns.turns[piece.id]?.cycle == 2 && turns.turns[piece.id]?.due == nil)
        #expect(try all(.free) == [.metronome, nil])
        #expect(turns.turns[piece.id]?.due == turns.today() + 7)
    }

    /// A section that is too hard: in free tempo, then one hand; up again it is the section once more, and the cycle still asks for it.
    @Test func aSectionThatIsTooHard() throws {
        let piece = piece(), section = piece.sections(of: 4)[1], own = try learn(piece, .section(section))
        #expect(now(own) == "60")
        #expect(press(.hard, own, 2) == ["free", "right free"])
        #expect(Pieces.shared.stepped?.stage == nil && Pieces.shared.stepped != nil)
        #expect(press(.easy, own, 3) == ["left free", "free", "60"])
        #expect(Pieces.shared.stepped?.stage == .section(section))
        #expect(PieceTurns.shared.turn(piece).left.contains(.section(section)))
        own.reader.stop()
    }

    /// The first reading of a piece that the app chose: the piece is put back and the page ends. Of one that the player chose the right hand comes by itself.
    @Test(arguments: [(false, "over"), (true, "right free")]) func aPieceThatIsTooHard(_ isOwn: Bool, _ then: String) throws {
        let piece = piece(), turns = PieceTurns.shared
        turns.offers = { [.init(id: piece.id, isOwn: isOwn, read: 1, play: 1, bars: piece.sheet.bars.count, work: { piece }, open: {})] }
        let step = try #require(turns.next(level: 5, Settings())), own = Sitting(.passages, with: Settings(), try #require(turns.part(of: step, Settings())))
        #expect(press(.hard, own) == [then])
        #expect(turns.turns[piece.id]?.isBack == !isOwn)
        if isOwn { own.reader.stop() }
    }

    /// "Undo" gives the cycle back what it had.
    @Test func aStepIsUndone() throws {
        let piece = piece(), own = try learn(piece, .free), before = PieceTurns.shared.turns[piece.id]
        _ = press(.easy, own)
        #expect(PieceTurns.shared.turn(piece).left.first != .free)
        Notices.shared.accept(); own.hand.skipped()
        #expect(PieceTurns.shared.turns[piece.id] == before && PieceTurns.shared.turn(piece).left.first == .free && now(own) == "free")
        own.reader.stop()
    }

    /// It is there after a restart.
    @Test func keptAsKnown() throws {
        PieceTurns.shared = PieceTurns()
        let piece = piece(), own = try learn(piece, .free)
        _ = press(.easy, own)
        own.reader.stop()
        #expect(PieceTurns().turn(piece).left.first == .section(piece.sections(of: 4)[0]))
    }
}

extension Rounds {
    /// What stands there, as the course names it.
    var stands: String? {
        switch engine {
        case let own as SightReader:
            guard own.phase != .stopped, own.passages.indices.contains(own.playing) else { return nil }
            // In the key of the day the same notes come on two levels, in another tempo.
            let level = own.passages[own.playing].caption.flatMap { text in Syllabus.Level.allCases.first { text.contains("\n\($0.name) ·") } }.map { "~\($0.name)" } ?? ""
            return own.item(of: own.playing).flatMap { $0.isEmpty ? nil : $0 + level } ?? open
        case let own as Soloist: return own.phase == .stopped ? nil : own.exercise.map { "\($0.progression.id):\($0.way.rawValue):\($0.key.rawValue)" }
        case let own as EarTrainer:
            switch own.part {
            case .notes: return own.notes.question.isEmpty ? nil : own.notes.question.count > 1 ? "x\(own.notes.question.count)" : "\(own.notes.question[0])"
            case .short: return own.short.question?.item
            case .rows: return own.rows.passages.indices.contains(own.rows.playing) ? own.rows.item(of: own.rows.playing) : nil
            }
        case let own as ChordTrainer: return own.chord?.id
        case let own as Asker: return own.question?.item
        default: return nil
        }
    }
    func thing(_ item: String, _ course: Course) -> String { course.climbs ? item : course.thing(item) }

    /// "Too easy" or "Too hard", as its page does it: what stands there goes on by itself where it did before. The panel for the player's own verdict only presses it.
    func press(_ level: Level) {
        let isAsked = engine.verdict.isOpen
        engine.skip(level)
        hand?.skipped()
        if !isAsked, (engine as? SightReader)?.phase == .ready || (engine as? Soloist)?.phase == .ready { goOn() }
        practice.practise()
    }
}
