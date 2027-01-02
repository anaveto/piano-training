import Foundation
import Testing

/// "the too hard and too easy buttons were for the category of exercise, not the tempo. if i am an experienced jazz musician and get shown the most basic of chord progressions, that's too easy. i press the too easy button. the app
/// stops showing me that level of chord progressions and goes on to a more advanced level. or if i have never trained my ear before and the app asks me to play a full chord sequence, i press the too hard button and it goes back to the
/// previous level, then if that's still too hard i press it again etc until i end up identifying individual notes." What a press means in each training that has a path, without a page.
@MainActor struct LevelsTests {
    init() throws {
        begin()
        Speeds.shared = Speeds(isKept: false)
        // Performing has its steps once there is a piece to perform.
        Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString))
        Pieces.shared.save(Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:2 E4:2"), (1, "C3:2 G3:2 | E3:2 C3:2")], title: "Little tune"), source: .hand))
    }

    nonisolated static let paths: [Subject] = [.notes, .rapid, .byEar, .shift, .chords, .theory, .rhythm, .harmony, .leads, .transposing, .solo, .spare, .mistakes, .fingers, .others, .performing]
    enum Place: CaseIterable { case first, middle, last }
    enum Before: CaseIterable { case new, begun, almost, known }
    nonisolated static let cases = Place.allCases.flatMap { place in Before.allCases.map { (place: place, before: $0) } }

    private func course(_ subject: Subject, _ settings: Settings = Settings(), in folder: URL = scratch.appending(path: UUID().uuidString)) -> Course {
        let own = Course(subject, settings, folder)
        own.isThere = { _, _ in true }
        day(100, own)
        return own
    }
    /// The app is opened on this day.
    private func day(_ day: Int, _ own: Course) {
        (own.today, Speeds.shared.today) = ({ day }, { day })
        own.begin()
    }
    private func isKnown(_ course: Course, _ item: String) -> Bool { course[item].stage == .known || course[item].isTaken == true }
    /// What has no level fails the test by its name and does not end the program.
    private func level(_ course: Course, _ item: String) -> Int { course.levelOf[course.thing(item)] ?? unknown(item) }
    private func unknown(_ item: String) -> Int { Issue.record("no level is known of \(item)"); return -99 }
    private func items(_ course: Course, _ fits: (Int) -> Bool) -> Set<String> { Set(course.ladder.filter { fits(course.levelOf[$0]!) }.flatMap { course.things[$0]! }) }
    /// One of the easiest, one of the hardest, or one between.
    private func item(_ course: Course, _ place: Place) -> String {
        let all = course.ladder.enumerated().sorted { (course.levelOf[$0.element]!, $0.offset) < (course.levelOf[$1.element]!, $1.offset) }.map(\.element)
        return course.things[all[place == .first ? 0 : place == .middle ? all.count / 2 : all.count - 1]]![0]
    }
    private func put(_ item: String, _ before: Before, in course: Course) {
        guard before != .new else { return }
        course.work(on: item)
        var state = course[item]
        state.steps = before == .begun ? 1 : course.needed(item) - 1
        if before == .known { (state.stage, state.steps, state.due) = (.known, course.needed(item), 90) }
        course.set(item, state)
    }

    // MARK: The examples of the words above

    /// Who never trained the ear gets a chord sequence: each press brings something easier, and the last one a single note.
    @Test(arguments: ["progression:ii7-V7-Imaj7*2", "progression:I-V-vi-IV", "bass:I-IV-V-I"]) func fromAChordSequenceToSingleNotes(_ thing: String) throws {
        let own = course(.notes)
        var item = try #require(own.things[thing]?[0]), row = [item]
        while Int(item) == nil, row.count < 20 {
            item = try #require(own.say(.hard, of: item).next, "nothing is easier after \(row)")
            #expect(own.next() == item, "\(row)")
            row.append(item)
        }
        #expect(Int(item) != nil && row.count - 1 <= Course.topLevel, "\(row)")
        // None of what was too hard is asked, nor what is as hard as the easiest of it.
        let asked = Set((0..<200).map { _ in own.next() })
        #expect(asked.allSatisfy { Int($0) != nil || level(own, $0) < level(own, row[row.count - 2]) }, "\(asked.sorted())")
    }

    /// Where the training itself has no single notes, its easiest step names the one that has them.
    @Test func whereTheSingleNotesAre() {
        let own = course(.byEar), said = own.say(.hard, of: item(own, .first))
        #expect(said.next == nil && said.beside == .notes && own.words(said).hasSuffix(". Easier: " + Subject.notes.title), "\(own.words(said))")
    }

    /// Who plays jazz gets the most basic progression: that level does not come any more, on no later day either, and a harder one does; in few presses it is two chords and more with sevenths.
    @Test func aJazzMusicianAtTheMostBasicProgressions() throws {
        let own = course(.harmony)
        var item = item(own, .first), gone: Set<String> = [], presses = 0
        #expect(Harmony.group(item).hasPrefix("I*2:"), "\(item)")
        while !item.hasPrefix("ii7-V7-Imaj7*2:"), presses < 20 {
            gone.formUnion(items(own) { $0 <= level(own, item) })
            guard let next = own.say(.easy, of: item).next else { break }
            (item, presses) = (next, presses + 1)
            #expect(own.next() == item && !gone.contains(item))
            if Progression.named[String(item.prefix { $0 != ":" })]?.isTriads == false { break }
        }
        #expect(presses <= Course.topLevel, "\(item)")
        for later in [100, 101, 107, 130, 500, 2000] {
            day(later, own)
            let asked = Set((0..<40).map { _ in own.next() })
            #expect(asked.isDisjoint(with: gone), "day \(later): \(asked.intersection(gone).sorted())")
        }
    }

    // MARK: Too easy

    /// All of this level and below counts as known and does not come, whatever was known of it. Something harder comes at once; at the highest level harder music, or the message names the harder training.
    @Test(arguments: paths, cases) func tooEasy(_ subject: Subject, _ own: (place: Place, before: Before)) {
        let before = own.before, place = own.place, own = course(subject), item = item(own, place), at = level(own, item)
        put(item, before, in: own)
        let said = own.say(.easy, of: item), gone = items(own) { $0 <= at }.subtracting(said.isAgain ? own.things[own.thing(item)]! : [])
        #expect(gone.allSatisfy { own[$0].stage == .known })
        if let next = said.next { #expect(level(own, next) > at && own.next() == next, "\(next), then \(own.next())") } else {
            #expect(!own.levelOf.values.contains { $0 > at }, "nothing comes after level \(at)")
            #expect(said.isAgain || said.beside == subject.beside(.easy), "\(said)")
        }
        guard !own.isPassed else { return }
        for _ in 0..<60 { #expect(!gone.contains(own.next())) }
    }

    /// "the app stops showing me that level": not on the days after, when what is known is asked again, and not after the app was closed.
    @Test(arguments: paths) func itsLevelNeverComesAgain(_ subject: Subject) {
        let folder = scratch.appending(path: UUID().uuidString), first = course(subject, in: folder), item = item(first, .middle), at = level(first, item)
        _ = first.say(.easy, of: item)
        first.flush()
        let own = course(subject, in: folder), gone = items(own) { $0 <= at }
        #expect(!gone.isEmpty && gone.allSatisfy(own.isPast))
        for later in [100, 101, 102, 130, 500, 3000] {
            day(later, own)
            guard own.levelOf.values.contains(where: { $0 > at }) else { return }
            let asked = Set((0..<30).map { _ in own.next() })
            #expect(asked.isDisjoint(with: gone), "day \(later): \(asked.intersection(gone).sorted().prefix(5))")
        }
    }

    /// How many others count as known with it stands in the message.
    @Test func whatCountsAsKnownWithIt() {
        let own = course(.spare), said = own.say(.easy, of: "tune")
        #expect(said.next == "chord" && own.words(said) == "“The whole tune” counts as known, with all of its level: \(said.easier) more. Next: The chord" && said.easier == own.ladder.filter { own.levelOf[$0]! <= level(own, "tune") }.count - 1)
    }

    /// A kind of chord is one thing, with each of its chords; a progression with all its keys.
    @Test(arguments: [Subject.chords, .harmony]) func withAllOfItsKeys(_ subject: Subject) throws {
        let own = course(subject), item = own.path[0], next = try #require(own.say(.easy, of: item).next), all = own.path.filter { own.thing($0) == own.thing(item) }
        #expect(own.thing(next) != own.thing(item) && all.count > 5 && all.allSatisfy { own[$0].stage == .known })
    }

    // MARK: Too hard

    /// The level before comes at once, to be worked on. What was too hard does not come until that is known, nor what is as hard as it; then it does.
    @Test(arguments: paths, cases.filter { $0.place != .first }) func tooHard(_ subject: Subject, _ own: (place: Place, before: Before)) throws {
        let before = own.before, place = own.place, own = course(subject), item = item(own, place), at = level(own, item)
        put(item, before, in: own)
        let said = own.say(.hard, of: item), named = try #require(said.next), there = level(own, named)
        // The nearest level below; in its own kind it may be one more.
        #expect(there < at && there >= own.levelOf.values.filter { $0 < at }.max()! - 1, "from level \(at) to \(there)")
        #expect(own[named].stage == .learning && own[item].stage == .waiting, "\(named) \(own[named].stage)")
        #expect(own.next() == named)
        for _ in 0..<60 { let next = own.next(); #expect(level(own, next) < at, "\(next)") }
        put(named, .known, in: own)
        day(101, own)
        #expect(!own.isHeld(item))
    }

    /// The lowest level has its easiest thing: one chord before two in turn. What was too hard is next after that, and does not count as known with it.
    @Test(arguments: [(Subject.harmony, "I*2-V*2:root", "I*2:"), (.solo, "I*2-V*2:few", "I*2:"), (.rhythm, "quarters:2", "quarters:1")]) func withinTheLowestLevel(_ subject: Subject, _ thing: String, _ easiest: String) throws {
        let own = course(subject), item = try #require(own.things[thing]?[0]), down = try #require(own.say(.hard, of: item).next)
        #expect(own.thing(down).hasPrefix(easiest) && own.next() == down && own.isHeld(item), "\(down)")
        #expect((0..<60).allSatisfy { _ in own.thing(own.next()) != thing })
        let up = own.say(.easy, of: down)
        #expect(up.next.map(own.thing) == thing && own.next() == up.next && own[item].stage != .known && own.isPast(down), "\(up)")
    }

    /// Nothing is easier than the first level: it comes again in easier music, or begins anew, and nothing waits for good. The message names the training that is easier.
    @Test(arguments: paths) func nothingIsEasier(_ subject: Subject) {
        let own = course(subject), item = item(own, .first)
        put(item, .almost, in: own)
        let said = own.say(.hard, of: item), words = own.words(said)
        #expect(said.next == nil && own[item].stage == .learning && own[item].steps == 0, "\(said), \(own[item])")
        #expect(own.held.isEmpty && !own.isHeld(item))
        let easier = subject.beside(.hard).map { ". Easier: \($0.title)" } ?? ""
        #expect(words.hasSuffix(said.isAgain ? ": easier music comes" : "begins anew: nothing is easier here" + easier), "\(words)")
        #expect((0..<60).contains { _ in own.thing(own.next()) == own.thing(item) })
    }

    /// Of Leaving notes out the pages get easier first, as long as there are any.
    @Test func easierPagesForTheFirstStep() {
        let own = course(.spare), level = own.pageLevel(.first)
        #expect(level == 2 && own.words(own.say(.hard, of: "first")) == "“The first beat”: easier music comes" && own.pageLevel(.first) == 1)
        #expect(own.words(own.say(.hard, of: "first")).hasPrefix("“The first beat” begins anew: nothing is easier here"))
    }

    /// Too easy further up and then too hard: what comes back is no longer put away, and is asked again on later days.
    @Test(arguments: paths) func whatWasTooEasyComesBack(_ subject: Subject) throws {
        let own = course(subject), item = item(own, .middle), next = try #require(own.say(.easy, of: item).next), back = try #require(own.say(.hard, of: next).next), from = level(own, back)
        #expect(from < level(own, next) && !own.isPast(back))
        #expect(items(own) { $0 >= from && $0 <= level(own, item) }.allSatisfy { !own.isPast($0) && own[$0].due < 1000 })
        #expect(items(own) { $0 < from }.allSatisfy(own.isPast))
    }

    // MARK: A beginner and an expert

    /// From one end of each training to the other, press by press, each time another level: to the right one it is never more than a few presses.
    @Test(arguments: paths, Level.allCases) func toTheEnd(_ subject: Subject, _ level: Level) {
        let own = course(subject)
        var item = item(own, level == .easy ? .first : .last), row = [self.level(own, item)]
        while let next = own.say(level, of: item).next, row.count < 40 {
            #expect(own.next() == next, "\(next) was named")
            item = next
            row.append(self.level(own, item))
        }
        // The last press of all may lead to the easiest thing within the lowest level.
        let steps = level == .hard && row.count > 1 && row[row.count - 2] == row.last ? row.dropLast() : row
        #expect(zip(steps, steps.dropFirst()).allSatisfy { level == .easy ? $0 < $1 : $0 > $1 }, "\(row)")
        #expect(row.count > 1 && row.count - 1 <= Course.topLevel + 2, "\(row)")
        #expect(level == .easy ? row.last == own.levelOf.values.max() : own.thing(item) == own.thing(self.item(own, .first)), "\(row), at last \(item)")
        #expect(level == .hard || own.path.allSatisfy { isKnown(own, $0) || $0 == Finding.own || [.leads, .transposing, .others, .spare].contains(subject) }, "something was left out")
    }

    /// Up, up and down: the level between. Up from there: what was too hard.
    @Test(arguments: paths) func upAndDown(_ subject: Subject) throws {
        let own = course(subject)
        var row = [item(own, .first)]
        for _ in 0..<2 { row.append(try #require(own.say(.easy, of: row.last!).next)) }
        let back = try #require(own.say(.hard, of: row[2]).next)
        // Never below what was too easy just now, whatever kind has the step between.
        #expect(level(own, back) < level(own, row[2]) && level(own, back) >= level(own, row[1]), "\(row), then \(back)")
        #expect(own.next() == back)
        let again = try #require(own.say(.easy, of: back).next)
        #expect(own.thing(again) == own.thing(row[2]), "\(row), \(back), then \(again)")
    }

    /// What was itself too hard is no step back: down twice, up, and down again.
    @Test(arguments: paths) func notBackToWhatWasTooHard(_ subject: Subject) throws {
        let own = course(subject), first = item(own, .last), second = try #require(own.say(.hard, of: first).next)
        guard let third = own.say(.hard, of: second).next, let fourth = own.say(.easy, of: third).next, let then = own.say(.hard, of: fourth).next else { return }
        #expect(level(own, then) < level(own, fourth) && own.thing(then) != own.thing(first) && own.thing(then) != own.thing(fourth), "\(first), \(second), \(third), \(fourth), then \(then)")
        #expect(own.held.keys.allSatisfy { own.thing(own.next()) != $0 })
    }

    /// After the app was closed the same comes, and the same waits.
    @Test(arguments: paths, Level.allCases) func staysAfterARestart(_ subject: Subject, _ level: Level) throws {
        let folder = scratch.appending(path: UUID().uuidString), own = course(subject, in: folder), item = item(own, .middle), said = own.say(level, of: item)
        own.flush()
        let again = course(subject, in: folder)
        #expect(again[item] == own[item] && again.held == own.held && again.passed == own.passed && again.wall == own.wall)
        if let next = said.next { #expect(again.next() == next) }
    }

    /// A press by mistake: all of it is as it was, the speeds and the kinds of loudness, too.
    @Test(arguments: paths + [.keys, .technique], Level.allCases) func undone(_ subject: Subject, _ level: Level) throws {
        let own = course(subject), before = own.wayBack
        func all() -> String { "\(own.path.map { "\($0) \(own[$0])" }) \(own.held) \(own.passed.sorted()) \(own.wall ?? -9) \(own.wanted ?? "") \(own.levels) \(own.reader ?? 0) \(own.tuneLevel) \(Speeds.shared.last) \(Speeds.shared.records) \(Speeds.shared.climbs)" }
        let old = all(), back = before()
        // Below the easiest one there is nothing.
        if subject == .technique { let hardest = own.exercises(in: "Scales").max { own.height(ofGroup: $0.group) < own.height(ofGroup: $1.group) }!; _ = own.say(level, of: hardest, hardest.keys[0]) } else if subject == .keys { _ = own.say(level, of: "", reading: 3, .timed) } else { _ = own.say(level, of: item(own, .middle)) }
        #expect(all() != old)
        back()
        #expect(all() == old)
    }

    // MARK: How hard things are

    /// Measures that the app does not use for it: so many different chords, and sevenths; so many notes in a chord or a row.
    nonisolated static let order: [(Subject, [String])] = [
        // From one note to rows of chords.
        (.notes, ["60", "61", "x2", "x4"]), (.notes, ["60", "progression:I-IV-I-V", "progression:ii7-V7-Imaj7*2"]),
        (.byEar, ["melody:1", "melody:3", "melody:5"]),
        // Three notes before four, and those before five.
        (.chords, ["", "7", "9"]), (.chords, ["m", "maj7", "13"]),
        // One chord, two, four, then sevenths; each of them in close position before open ones.
        (.harmony, ["I*2:close", "I*2-IV*2:close", "I-V-vi-IV:close"]), (.harmony, ["I*2:position", "I-V-vi-IV:close", "iii7-VI7-ii7-V7:close"]),
        (.solo, ["I*2:tones", "I-V-vi-IV:tones", "iii7-VI7-ii7-V7:tones"]),
        (.rhythm, ["quarters:1", "eighths:1", "offbeats:1", "syncopes:1", "syncopes16:1"]), (.rhythm, ["dotted:1", "triplets:1", "duplets:1"]),
        (.theory, ["scale:major", "scale:dorian", "scale:altered"]), (.theory, ["scale:major", "scale:sixthDiminished"]), (.transposing, ["five:1", "line:5", "chords:9"]), (.leads, ["roots", "shell", "rootless"]), (.fingers, ["five:1", "turn:1"]), (.others, ["strict:1", "strict:2", "strict:3"]), (.mistakes, ["which", "place", "what"])]
    @Test(arguments: order) func fromEasyToHard(_ subject: Subject, _ things: [String]) {
        let own = course(subject), row = things.map { own.levelOf[$0] ?? unknown($0) }
        #expect(zip(row, row.dropFirst()).allSatisfy { $0 <= $1 } && row.first! < row.last!, "\(zip(things, row).map { "\($0) \($1)" })")
    }

    /// In the message a name stands in quotation marks, and a song, which has its own, not in two.
    @Test(arguments: [Subject.byEar, .shift]) func quotationMarksOnce(_ subject: Subject) {
        let own = course(subject), all = own.ladder.map { own.words(Said(level: .easy, item: own.things[$0]![0])) }
        #expect(!all.isEmpty && all.allSatisfy { $0.contains("“") && !$0.contains("““") && !$0.contains("””") }, "\(all.first { $0.contains("““") || $0.contains("””") } ?? "")")
        #expect(own.ladder.contains { own.title(own.things[$0]![0]).contains("“") })
    }

    /// Three notes in a row were too hard: two; too easy: four.
    @Test(arguments: [(Level.hard, "x2"), (.easy, "x4")]) func notesInARow(_ level: Level, _ next: String) {
        var settings = Settings()
        settings.autoCount = 5
        #expect(course(.notes, settings).say(level, of: "x3").next == next)
    }

    /// The next step of the same kind goes before another kind.
    nonisolated static let steps: [(Subject, String, Level, String)] = [
        (.byEar, "melody:3", .easy, "melody:4"), (.byEar, "melody:3", .hard, "melody:2"), (.transposing, "five:2", .hard, "five:1"), (.others, "strict:1", .easy, "strict:2"), (.mistakes, "which", .easy, "place"), (.mistakes, "what", .hard, "place")]
    @Test(arguments: steps) func theNextStep(_ subject: Subject, _ thing: String, _ level: Level, _ next: String) throws {
        let own = course(subject), item = try #require(own.things[thing]?[0])
        #expect(own.say(level, of: item).next.map(own.thing) == next)
    }

    /// From one in so many of everything there is, with nothing known: always to another level, in the way that was asked for.
    @Test(arguments: paths) func neverTheWrongWay(_ subject: Subject) {
        let own = course(subject)
        for at in stride(from: 0, to: own.ladder.count, by: max(1, own.ladder.count / 25)) {
            let item = own.things[own.ladder[at]]![0], here = level(own, item), easier = own.ladder[..<at].filter { own.levelOf[$0] == here }
            for level in Level.allCases {
                let undo = own.wayBack(), next = own.say(level, of: item).next
                let isLast = !own.levelOf.values.contains { level == .easy ? $0 > here : $0 < here }
                if let next { #expect(level == .easy ? self.level(own, next) > here : isLast ? own.thing(next) == easier.first : self.level(own, next) < here, "\(level.rawValue): \(item), then \(next)") } else {
                    #expect(isLast && (level == .easy || easier.isEmpty), "\(level.rawValue): nothing after \(item)")
                }
                undo()
            }
        }
    }

    /// Of thousands of tunes as of ten steps: the middle of a training is not its hardest level, and no level holds most of what there is.
    @Test(arguments: paths) func noLevelHoldsMostOfIt(_ subject: Subject) {
        let own = course(subject), sizes = Dictionary(grouping: own.ladder) { own.levelOf[$0]! }.mapValues(\.count), most = sizes.max { $0.value < $1.value }!
        guard own.ladder.count > 24 else { return }
        #expect(Double(most.value) < 0.4 * Double(own.ladder.count), "level \(most.key) has \(most.value) of \(own.ladder.count): \(sizes.sorted { $0.key < $1.key })")
    }

    /// Single notes that are chosen by hand: where none is harder alone two of them follow each other, then three; "Too hard" takes one away again. The message names what comes. Without that no note was left to ask, and the third press ended the app.
    @Test func chosenNotesGoOnInARow() throws {
        var settings = Settings()
        settings.autoNotes = false
        let own = course(.notes, settings)
        var item = "60", counts: [Int] = []
        for level in [Level.easy, .easy, .easy, .easy, .easy, .hard, .hard, .hard, .hard] {
            var said = own.say(level, of: item)
            if let next = own.swaps.put(said, own) { said.next = next }
            let row = own.row(after: []).notes, named = try #require(said.next)
            #expect(row.count == (Int(named) == nil ? Int(named.dropFirst()) : 1) && (row.count == 1 || row.allSatisfy(settings.notes.contains)), "\(item) \(level), then \(named): \(row)")
            item = row.count == 1 ? "\(row[0])" : "x\(row.count)"
            counts.append(row.count)
        }
        let top = counts.max()!
        #expect(counts.first == 1 && top > 2 && counts.last! < top && zip(counts, counts.dropFirst()).allSatisfy { abs($0 - $1) < 2 }, "\(counts)")
    }

    /// The same where several at once are chosen, and bars of a piece, up to as many as can be set.
    @Test(arguments: [("x3", 1, ["x4", "x5"], ["x2"]), ("p:third:2", 1, ["p:third:3", "p:third:4"], ["p:third:1"]), ("r:7", 7, ["r:8", nil], ["r:6", "r:5"])] as [(String, Int, [String?], [String])])
    func severalAtOnce(_ item: String, _ bars: Int, _ easy: [String?], _ hard: [String]) throws {
        for (level, names) in [(Level.easy, easy), (.hard, hard.map { $0 })] {
            var settings = Settings()
            (settings.autoNotes, settings.count, settings.rowBars, settings.rowKinds) = (false, item == "x3" ? 3 : 2, bars, [String(item.prefix(1))])
            let own = course(.notes, settings)
            var at = item
            for name in names {
                let next = own.swaps.put(Said(level: level, item: at), own)
                // The last number of all is the one that is left: nothing has a name any more.
                #expect(next == (name?.hasSuffix(":1") == true ? nil : name), "\(level) \(at)")
                at = next ?? at
            }
        }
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

    /// An exercise that is too easy is so in every key, with all of its level and below: a harder one comes in the same key, or one in the other mode with the same signature. Too hard: one of the level before, and it comes back once that is known. No tempo changes.
    @Test func technique() throws {
        let own = course(.technique), part = "Scales", all = own.exercises(in: part), key = all[2].keys[0], speeds = "\(Speeds.shared.last) \(Speeds.shared.best)"
        own.focus(on: part)
        let up = own.say(.easy, of: all[2], key), named = try #require(up.next), gone = all.filter { own.level(ofGroup: $0.group) <= own.level(ofGroup: all[2].group) }
        #expect(gone.count > 1 && gone.allSatisfy { own.isPast($0) && !own.isOpen($0) })
        guard case .climb(let first, let climb) = own.nextTurn(own.settings.push) else { Issue.record("no exercise comes"); return }
        #expect("\(first.id):\(climb.key)" == named && [key, MusicKey(rawValue: key).relative.rawValue].contains(climb.key), "\(named), then \(first.id):\(climb.key)")
        #expect(own.level(ofGroup: first.group) > own.level(ofGroup: all[2].group))
        let down = own.say(.hard, of: first, climb.key), back = try #require(down.next)
        #expect(own.level(ofGroup: back.split(separator: ":").dropLast().joined(separator: ":")) < own.level(ofGroup: first.group))
        #expect(own.isHeld(first, climb.key))
        guard case .climb(let second, let again) = own.nextTurn(own.settings.push) else { Issue.record("no exercise comes"); return }
        #expect("\(second.id):\(again.key)" == back)
        #expect(own.say(.easy, of: second, again.key).next == named && !own.isHeld(first, climb.key))
        #expect("\(Speeds.shared.last) \(Speeds.shared.best)" == speeds)
    }

    /// From every exercise: always to another level, in the way that was asked for. The most frequent ones come first on the path, whether they are harder or not.
    @Test func techniqueNeverGoesTheWrongWay() {
        let own = course(.technique), all = own.parts.flatMap(own.exercises), levels = Set(all.map { own.level(ofGroup: $0.group) }), lowest = all.map { own.height(ofGroup: $0.group) }.min()!
        func at(_ name: String) -> Int { own.level(ofGroup: name.split(separator: ":").dropLast().joined(separator: ":")) }
        for exercise in all {
            let here = own.level(ofGroup: exercise.group)
            for level in Level.allCases {
                let undo = own.wayBack()
                if let next = own.say(level, of: exercise, exercise.keys[0]).next { #expect(level == .easy ? at(next) > here : at(next) < here || here == levels.min() && own.height(ofGroup: String(next[..<next.lastIndex(of: ":")!])) == lowest, "\(level.rawValue): \(exercise.id) \(here), then \(next) \(at(next))") } else {
                    #expect(!levels.contains { level == .easy ? $0 > here : $0 < here } && (level == .easy || own.height(ofGroup: exercise.group) == lowest), "\(level.rawValue): nothing after \(exercise.id)")
                }
                undo()
            }
        }
    }

    /// From the easiest exercise to the hardest and back, in few presses, from one kind to the other; what was too easy does not come on later days.
    @Test(arguments: Level.allCases) func techniqueToTheEnd(_ level: Level) throws {
        let own = course(.technique), all = own.parts.flatMap(own.exercises).filter { $0.variation == nil }.sorted { own.level(ofGroup: $0.group) < own.level(ofGroup: $1.group) }
        var exercise = try #require(level == .easy ? all.first : all.last), key = exercise.keys[0], row = [own.level(ofGroup: exercise.group)]
        while let next = own.say(level, of: exercise, key).next, row.count < 40 {
            guard case .climb(let other, let climb) = own.nextTurn(own.settings.push) else { Issue.record("nothing comes after \(row)"); return }
            #expect("\(other.id):\(climb.key)" == next)
            (exercise, key) = (other, climb.key)
            row.append(own.level(ofGroup: exercise.group))
        }
        #expect(row.count > 2 && row.count - 1 <= Course.topLevel + 1 && row.last == own.level(ofGroup: (level == .easy ? all.last! : all.first!).group), "\(row)")
        guard level == .easy else { return }
        day(130, own)
        #expect(all.allSatisfy { !own.isOpen($0) })
    }

    /// The same leap comes with one hand after the other and with both: their names tell them apart.
    @Test func leapsHaveNamesOfTheirOwn() {
        let own = course(.technique), all = own.exercises(in: "Leaps").map { own.title("\($0.id):\($0.keys[0])") }
        #expect(all.count > 10 && Set(all).count == all.count, "\(all)")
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

    /// Of Technique the level before comes: not below the one that was too easy just now.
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
        #expect(try Int(level(row[1])) <= Int(level(new)) && Int(level(new)) < Int(level(row[2])), "\(row), then \(new)")
        day.engine.stop()
    }

    /// In the key of the day the level of the syllabus before comes back, in the same key.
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
        let new = try #require(day.stands)
        #expect(new.contains(":7~") && new.split(separator: "~").last == row[1].split(separator: "~").last && Set(row.compactMap { $0.split(separator: "~").last }).count == 3, "\(row), then \(new)")
        day.engine.stop()
    }

    /// Two levels up and one down: one of the level between stands there.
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
        let levels = try (row + [new]).map { try #require(course.levelOf[day.thing($0, course)], "\($0)") }
        #expect(levels[0] < levels[1] && levels[1] <= levels[3] && levels[3] < levels[2], "\(row), then \(new): \(levels)")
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

    /// At its easiest or hardest level a training has nothing more: the session goes on in the one that has it, and the message names it. "Undo": what was left comes again. One that is left out today is not named.
    @Test(arguments: [(Subject.byEar, Subject.notes, Level.hard), (.notes, .byEar, .easy)], [true, false]) func onInAnotherTraining(_ pair: (from: Subject, to: Subject, level: Level), _ isThere: Bool) throws {
        var settings = Settings()
        if !isThere { settings.practiceWithout = [pair.to.rawValue] }
        let day = Rounds([pair.from, pair.to], settings), practice = day.practice, other = day.courses[pair.to]!, own = day.courses[pair.from]!
        // It had its turn: the one that is left comes first.
        other.parts.forEach(other.train)
        practice.start()
        practice.begin()
        try #require(practice.block?.subject == pair.from)
        let levels = own.levelOf.values, last = try #require(own.ladder.last { own.levelOf[$0] == (pair.level == .hard ? levels.min() : levels.max()) }), item = own.things[last]![0], undo = own.wayBack()
        own.tell(own.say(pair.level, of: item), undo)
        let text = try #require(Notices.shared.open?.text)
        guard isThere else {
            #expect(!text.contains(pair.to.title) && !text.contains("Next: "), "\(text)")
            return
        }
        #expect(text.hasSuffix(" here. Next: " + pair.to.title), "\(text)")
        #expect(practice.isOver())
        practice.finish(share: nil)
        #expect(practice.block?.subject == pair.to)
        // What was too hard goes on one level below, not in whichever area waited longest.
        if pair.level == .hard { #expect(other.ladder.filter { other.part(of: other.things[$0]![0]) == practice.block?.part }.map { other.levelOf[$0]! }.min() == levels.min()! - 1, "\(practice.block?.part ?? "no area")") }
        practice.begin()
        Notices.shared.accept()
        #expect(practice.block?.subject == pair.from && own.wanted == item)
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
        let number = (day.engine as? SightReader)?.playing, score = { (day.engine as? any Asking)?.score.answers ?? 0 }, answers = score()
        day.press(press.level)
        #expect(!verdict.isOpen)
        await go(20) { day.isOpen || day.practice.stage != .training }
        #expect(day.isOpen || day.practice.stage != .training)
        // Either the press counts, or what the app had told of the answer: never both.
        #expect(score() - answers <= 1, "\(score() - answers) answers count")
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

    /// Too hard: the right hand alone. Too easy: the left one, then both, and with both it is known, and over. Its tempo stays.
    @Test func downAndUp() {
        let own = open(piece())
        #expect(now(own) == "100")
        #expect(press(.hard, own, 2) == ["right 100", "right 100"])
        #expect(press(.easy, own, 3) == ["left 100", "100", "over"])
    }

    /// Asked how it went, too: one hand alone, or it is over.
    @Test(arguments: [(Level.hard, "right 100"), (.easy, "over")]) func whereItIsAskedHowItWent(_ level: Level, _ then: String) throws {
        let own = open(piece(), with: try Settings(saved: Data(#"{"verdictEverywhere":true}"#.utf8))), reader = own.reader
        own.hand.go(Clock.now + 200) { reader.verdict.isOpen }
        try #require(reader.verdict.isAsking)
        #expect(press(level, own) == [then] && !reader.verdict.isOpen && reader.phase == (level == .hard ? .playing : .stopped))
    }

    /// For one hand, chosen or written so, nothing is easier: it begins anew.
    @Test(arguments: [false, true]) func oneHand(_ isChosen: Bool) {
        let own = open(piece(both: isChosen), 70) { $0.hand = 0 }
        #expect(press(.hard, own, 2) == ["right 70", "right 70"])
    }

    /// Faster when it is clean: one hand alone does so, too, from the tempo that it had.
    @Test func thatGetsFaster() throws {
        let own = open(piece(), 60) { $0.pushes = true }
        #expect(press(.hard, own) == ["right 60"])
        try own.until { $0.reader.passages[$0.reader.playing].tempo > 60 }
        own.reader.stop()
    }

    /// Before, during and after a round, and paused: one hand alone stands there at once.
    @Test(arguments: ["ready", "playing", "paused"]) func atAnyTime(_ moment: String) throws {
        let own = open(piece()) { $0.repeats = true }, reader = own.reader
        if moment != "ready" { try own.until { _ in reader.phase == .playing && reader.passages[reader.playing].heard.count > 3 } }
        if moment == "paused" { reader.pause() }
        #expect(press(.hard, own) == ["right 100"])
        #expect(reader.phase == (moment == "paused" ? .ready : .playing))
        if moment == "paused" { own.hand.again(); reader.resume() }
        try own.until { _ in reader.answered > 1 }
        reader.stop()
    }

    /// "Undo" brings back both hands.
    @Test func undone() {
        let piece = piece(), own = open(piece)
        #expect(press(.hard, own) == ["right 100"])
        Notices.shared.accept(); own.hand.skipped()
        #expect(now(own) == "100")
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

    /// From the panel that asks how it went it begins at once, as after "Continue" there; one hand alone does so by itself.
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

    /// Both hands, the other keys, in the piece, by heart: one press each up, and each of them down again. Another key is no harder step. Where hands apart are chosen the right and the left come before.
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
        func kind(_ name: String) -> String { String(name.prefix { $0 != ":" }) }
        #expect(row.map(kind) == begins + ["", "~in", "~heart"], "\(row)")
        var back: [String] = []
        while let next = all.say(.hard, of: exercise, climb.key).next, back.count < 40 {
            back.append(short(next))
            guard case .climb(let other, let own) = all.nextTurn(all.settings.push) else { Issue.record("nothing comes after \(back)"); return }
            (exercise, climb) = (other, own)
        }
        #expect(back.map(kind) == row.dropLast().reversed().map(kind), "\(back)")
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

    /// A section that is too hard: one hand; up again it is the section once more, and the cycle still asks for it.
    @Test func aSectionThatIsTooHard() throws {
        let piece = piece(), section = piece.sections(of: 4)[1], own = try learn(piece, .section(section))
        #expect(now(own) == "60")
        #expect(press(.hard, own, 2) == ["right 60", "right 60"])
        #expect(Pieces.shared.stepped?.stage == nil && Pieces.shared.stepped != nil)
        #expect(press(.easy, own, 2) == ["left 60", "60"])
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
