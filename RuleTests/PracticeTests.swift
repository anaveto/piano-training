import Foundation
import Testing

/// Automatic practice: which training comes, how its block begins, pauses and ends, and what is left out.
@MainActor struct PracticeTests {
    init() { begin() }

    static let trainings: [Subject] = [.notes, .chords, .theory, .rhythm, .byEar, .keys, .technique, .harmony, .leads, .solo]

    /// The first block of each training is its check-up, with an explanation, and after a pause the same stands there.
    @Test(arguments: trainings) func aTrainingBeginsWithItsCheckUp(_ subject: Subject) async throws {
        guard subject != .leads || LeadBook.isThere, subject != .keys || Bank.isThere else { return }
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let day = Rounds([subject])
        day.practice.start()
        let block = try #require(day.practice.block)
        #expect((block.subject, block.kind, block.title) == (subject, .checkUp, subject.title))
        #expect(block.reason == "Check-up: finds where to begin")
        day.begin()
        await go(8) { day.isOpen }
        let open = try #require(day.open)
        #expect(day.engine.guide(day.practice.settings)?.isCheckUp == true)
        day.engine.hold()
        // A chord stays on the page while it pauses.
        #expect(!day.runs || subject == .chords)
        await go(3)
        day.goOn()
        await go(8) { day.isOpen }
        #expect(day.runs)
        #expect(day.open == open)
        day.engine.stop()
    }

    /// The app is closed in the middle of a block: the block goes on, with its time.
    @Test func aBlockGoesOnAfterTheAppWasClosed() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let home = scratch.appending(path: UUID().uuidString), day = Rounds([.theory], in: home)
        day.practice.start(); day.begin()
        for _ in 0..<3 { await day.answer() }
        day.practice.rest()
        let seconds = try #require(day.practice.block).seconds
        #expect(seconds > 0)
        day.engine.stop(); day.courses.flush()
        let again = Rounds([.theory], in: home)
        again.practice.start()
        let block = try #require(again.practice.block)
        #expect((block.subject, block.kind, block.reason, block.seconds) == (.theory, .checkUp, "Goes on where it stopped", seconds))
    }

    /// Two or three kinds that are not known end a check-up, and with it its block.
    @Test(arguments: [Subject.notes, .byEar, .chords, .theory]) func notKnowingEndsACheckUp(_ subject: Subject) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let day = Rounds([subject])
        day.practice.start(); day.begin()
        var taps = 0
        while day.practice.stage == .training, taps < 60 {
            await go(20) { day.isOpen || day.practice.stage != .training }
            guard day.practice.stage == .training else { break }
            #expect(day.isCheckUp)
            day.pass(); taps += 1
            await day.wait(1)
        }
        #expect(taps > 1 && taps < 25)
        #expect(day.practice.stage == .card || day.practice.stage == .done)
        #expect(!day.courses[subject]!.awaitsPlacement)
        #expect(day.practice.blocks.first?.learned == [day.courses[subject]!.begins])
        #expect(day.practice.blocks.first?.share == 0)
    }

    /// Major scales in no major key: nothing to play. In a major key there is something.
    @Test(arguments: [([15, 16], true), ([7], false)]) func nothingGoesWithWhatIsChosen(_ keys: [Int], _ isEmpty: Bool) throws {
        let settings = try Settings(saved: Data(#"{"technique":{"chosen":true,"materials":["major"],"keys":\#(keys)}}"#.utf8))
        #expect(settings.technique.chosen && settings.technique.keys.map(\.rawValue).sorted() == keys)
        #expect(Course(.technique, settings, scratch.appending(path: UUID().uuidString)).isEmpty == isEmpty)
    }

    /// The only training there is, with no check-up open, is skipped each time: an area comes once more at most, then the session is over.
    @Test func afterTheOnlyTrainingItIsOver() async {
        UserDefaults.standard.register(defaults: ["checkUp": false])
        let day = Rounds([.theory])
        var times: [String: Int] = [:]
        day.practice.start()
        for _ in 0..<60 where day.practice.stage != .done {
            times[day.practice.block?.part ?? "", default: 0] += 1
            day.begin()
            await go(8) { day.isOpen }
            day.engine.stop()
            day.practice.finish(share: nil)
        }
        #expect(day.practice.stage == .done)
        #expect(!times.isEmpty && times.values.allSatisfy { $0 <= 2 }, "\(times)")
    }

    /// A check-up has a time of its own, whatever that of an area is: with a short one it ends there, and what was found until then counts; otherwise it is over before.
    @Test(arguments: [1, 5]) func aCheckUpHasItsOwnTime(_ most: Int) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock, settings.practiceCheckUp) = (1, 6 - most, most)
        let day = Rounds([.rhythm], settings), practice = day.practice
        practice.start()
        try #require(practice.block?.kind == .checkUp)
        day.begin()
        await day.play(900) { practice.blocks[0].share != nil }
        let block = practice.blocks[0], course = try #require(day.courses[.rhythm])
        #expect(most == 1 ? block.seconds >= 15 && block.seconds <= 60 : block.seconds > 60 && block.seconds < 300, "\(block.seconds) s")
        #expect(!course.awaitsPlacement && course.path.contains(where: course.isFirm))
    }

    /// In the middle of a check-up a smaller keyboard comes into use, while the session is open or before it is opened again: the check-up stops, keeps its answers, and goes on with the larger one.
    @Test(arguments: [false, true]) func aCheckUpWaitsForThePiano(_ closed: Bool) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let home = scratch.appending(path: UUID().uuidString), piano = Settings()
        var small = piano
        small.keyCount = 25
        var day = Rounds([.notes, .theory], piano, in: home)
        // Theory has its check-up as soon as Notes wait.
        day.practice.start()
        try #require(day.practice.block?.subject == .notes && day.practice.block?.kind == .checkUp)
        day.begin()
        await day.play(600) { day.courses[.notes]!.placement?.questions == 3 }
        let before = try #require(day.courses[.notes]!.placement)
        try #require(before.questions == 3)
        if closed {
            day.engine.stop(); day.courses.flush()
            day = Rounds([.notes, .theory], small, in: home)
            day.practice.start()
            #expect(!(day.practice.block?.subject == .notes && day.practice.block?.kind == .checkUp))
        } else {
            for course in day.courses.values { course.adopt(small) }
            day.practice.adopt(small)
            await day.play(60) { day.practice.blocks[0].share != nil }
            #expect(day.practice.blocks[0].share != nil && day.practice.blocks[0].learned.isEmpty)
        }
        let notes = day.courses[.notes]!
        #expect(!notes.isPlacing && notes.placement?.questions ?? 0 >= 3)
        notes.adopt(piano)
        #expect(notes.isPlacing && notes.awaitsPlacement)
    }

    /// One training after the other, each by itself: it waits for the pedal, ends when its time is over, and another one comes. What is left out for today does not come again.
    @Test func oneTrainingFollowsTheOther() async throws {
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock) = (1, 1)
        let home = scratch.appending(path: UUID().uuidString), day = Rounds(Self.trainings.filter { $0 != .leads || LeadBook.isThere }.filter { $0 != .keys || Bank.isThere }, settings, in: home), practice = day.practice
        practice.start()
        for number in 0..<3 {
            #expect((practice.stage, practice.blocks.count) == (.card, number + 1))
            day.begin(started: false)
            #expect(practice.stage == .training && practice.waits && !day.runs)
            await go(5)
            #expect(!day.runs && practice.block?.seconds == 0)
            day.goOn()
            #expect(day.runs)
            await day.play(600) { practice.blocks.count > number + 1 }
            let block = practice.blocks[number]
            #expect(block.seconds >= 40 && block.seconds < 180, "\(block.title): \(block.seconds) s")
            #expect(try #require(block.share) > 0.9, "\(block.title)")
        }
        let seen = practice.blocks.prefix(3).map(\.home)
        #expect(Set(seen).count == 3)
        day.begin()
        let last = try #require(practice.block?.home)
        practice.leaveOut(); practice.finish(share: nil)
        #expect(practice.block?.home != last)
        for _ in 0..<12 where practice.stage != .done {
            day.begin(); day.engine.stop()
            practice.finish(share: 1)
            #expect(practice.stage == .done || practice.block?.home != last)
        }
        day.begin()
        practice.end()
        #expect(practice.stage == .done)
        #expect(practice.total == practice.blocks.reduce(0) { $0 + $1.seconds } && practice.total >= 120)
        day.courses.flush()
        let next = Rounds(Self.trainings, settings, in: home)
        next.practice.start()
        #expect(next.practice.without.contains(last) && next.practice.block?.home != last)
    }

    /// An exercise has one key a day in Automatic practice, whatever was reached in it: first those that were never played, then the one that waited longest. Elsewhere the next one follows.
    @Test(arguments: [(1, [[7], [8], [6], [7], [8]]), (0, [[7, 8, 6], [7, 8, 6]])]) func theNextKeyComesOnTheNextDay(_ most: Int, _ wanted: [[Int]]) {
        let speeds = Speeds(isKept: false); var push = Push(), today = 0
        (push.keys, speeds.today) = (most, { today })
        for keys in wanted {
            today += 1
            var order: [Int] = [], rounds = 0
            while var climb = speeds.climb("x", [7, 8, 6], start: 60, most: 100, push), rounds < 200 {
                let tempo = climb.tempo; var turn = Climb.Turn.free
                // The second key never gets to the first tempo.
                if case .graded = climb.round { turn = climb.key == 8 && most > 0 || tempo > 80 ? .mistake : .clean }
                if order.last != climb.key { order.append(climb.key) }
                rounds += 1; climb.seconds += 5
                _ = climb.count(turn, push)
                _ = speeds.keep(climb, of: "x", clean: turn == .clean ? tempo : nil)
            }
            #expect(order == keys, "day \(today)")
        }
    }

    /// Scales are worked in one key, then another training comes. While it goes on the page says how long it takes about, and after that with what it ends.
    @Test func aScaleIsNotPlayedInKeyAfterKey() async throws {
        let day = Rounds([.technique, .theory]), practice = day.practice
        practice.start()
        if practice.block?.subject != .technique { day.begin(); day.engine.stop(); practice.finish(share: 1) }
        try #require(practice.block?.subject == .technique)
        day.begin()
        let number = practice.blocks.count
        #expect(practice.time(0)?.words.contains("about 5 min left") == true)
        // It begins with its round in free tempo, which counts as time; after a pause the same key goes on, with such a round before it.
        func begun() -> [String] { Speeds.shared.climbs.filter { !$0.value.isOver }.keys.sorted() }
        await day.play(90) { false }
        let open = begun()
        #expect(open.count == 1 && practice.blocks[number - 1].seconds > 60)
        day.engine.hold()
        await go(30)
        day.goOn()
        await day.play(20) { false }
        #expect(begun() == open && practice.blocks.count == number)
        await day.play(3000) { practice.blocks.count > number || practice.stage == .done }
        let played = Speeds.shared.climbs.filter { $0.value.isOver }.keys.map { $0.split(separator: ":").dropLast().joined(separator: ":") }
        #expect(!played.isEmpty && Set(played).count == played.count, "\(played)")
        let block = practice.blocks[number - 1]
        #expect(block.seconds >= 180 && block.seconds < 600, "\(block.seconds) s")
    }

    /// What never runs out has the time of any other area.
    @Test func whatNeverRunsOutTakesNoLonger() async throws {
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock) = (3, 3)
        let day = Rounds([.byEar], settings), practice = day.practice
        practice.start()
        for _ in 0..<20 where practice.block?.kind != .free { day.begin(); day.engine.stop(); practice.finish(share: 1) }
        try #require(practice.block?.kind == .free)
        day.begin()
        let number = practice.blocks.count
        await day.play(1200) { practice.blocks.count > number || practice.stage == .done }
        let block = practice.blocks[number - 1]
        #expect(block.seconds >= 120 && block.seconds < 270, "\(block.seconds) s")
    }

    /// Something new begins only if the area then ends nearer to its five minutes, whatever it is and however long it takes; what is begun is finished. The page says so
    /// from the moment on at which nothing new follows. `usual`: how long it took before; the first time that is not known.
    @Test(arguments: [Subject.notes, .byEar, .keys, .solo, .leads, .technique, .theory], [5.0, 20, 57, 110, 147, 180, 240, 330, 600]) func nothingNewBeginsNearTheEnd(_ subject: Subject, _ length: Double) throws {
        for usual in [length, nil] {
            let day = Rounds([subject], { var own = Settings(); own.practiceStall = 30; return own }()), practice = day.practice
            if let usual { UserDefaults.standard.set([subject.rawValue: usual, "\(subject.rawValue) free": usual, "\(subject.rawValue) Dynamics": usual], forKey: "usualLengths") }
            practice.start()
            practice.begin()
            practice.practise()
            let first = try #require(practice.block).seconds
            var things = 0, isLast = false
            repeat {
                #expect(!isLast, "one more after the last one, at \(practice.block!.seconds) s")
                things += 1
                for _ in 0..<Int(length) {
                    Clock.now += 1
                    practice.practise()
                    if practice.time(0)!.isEndless { isLast = true } else { #expect(!isLast) }
                }
            } while !practice.isOver() && things < 100
            let end = practice.block!.seconds - first
            #expect(isLast && end == Double(things) * length)
            #expect(things == 1 || abs(end - 300) < abs(end - length - 300), "\(things) of \(length) s")
            #expect(abs(end - 300) <= abs(end + length - 300), "\(things) of \(length) s")
            practice.finish(share: 1)
        }
    }

    /// Music at sight that goes wrong has all its tries, also when the time of the area is over long before; then the area ends. What goes well is followed by the next one until then.
    @Test(arguments: [false, true]) func whatIsBegunHasAllItsTries(_ isRight: Bool) async throws {
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock) = (1, 1)
        let day = Rounds([.keys], settings), practice = day.practice
        practice.start()
        day.begin()
        let reader = try #require(day.engine as? SightReader)
        // Right: a staccato note is left early.
        day.hand?.change = { number, tick, _, hit in isRight ? isShort(reader.passages[number], hit.key, tick) ? [Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2)] : [hit] : [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] }
        await day.play(1200) { practice.blocks.count > 1 || practice.stage == .done }
        let seconds = practice.blocks[0].seconds
        #expect(reader.readings.allSatisfy(\.isOver) && !reader.readings.isEmpty)
        if isRight { #expect(reader.readings.allSatisfy { $0.tries == 1 } && seconds < 120, "\(reader.readings.count) in \(seconds) s") } else {
            #expect(reader.readings.map(\.tries) == [settings.replayMost] && seconds > 60, "\(reader.readings.map(\.tries)) in \(seconds) s")
        }
    }

    /// The block's time is over between two keys of a progression: it is put away with those that had their turn, so that what was learned counts and another one can come.
    @Test func aProgressionIsPutAwayWithItsBlock() async throws {
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock, settings.harmony.isFree) = (1, 1, false)
        let day = Rounds([.harmony], settings), course = day.courses[.harmony]!, practice = day.practice
        practice.start(); day.begin()
        let part = try #require(practice.block?.part)
        #expect(course.strength(part) == 0)
        await day.play(1200) { practice.blocks.first?.share != nil }
        let group = Harmony.group(try #require(course.path.first { !Speeds.shared.climbs(today: Course.id(harmony: Harmony.group($0))).isEmpty })), record = try #require(Speeds.shared.records[Course.id(harmony: group)])
        #expect(Speeds.shared.climbs(today: Course.id(harmony: group)).count < course.path.count { Harmony.group($0) == group })
        #expect(record.count == 1 && record.due > course.today())
        #expect(course.strength(part) > 0)
    }

    /// In free tempo there is nothing to put away: what was right in the block counts for its skill, and the next block brings others.
    @Test func progressionsInFreeTempoFillTheirBlock() async throws {
        var settings = Settings(); (settings.practiceShort, settings.practiceBlock) = (1, 1)
        let day = Rounds([.harmony], settings), course = day.courses[.harmony]!, practice = day.practice
        practice.start(); day.begin()
        let part = try #require(practice.block?.part)
        #expect(course.strength(part) == 0)
        await day.play(1200) { practice.blocks.first?.share != nil }
        #expect(practice.blocks.first?.share == 1 && course.strength(part) > 0 && Speeds.shared.climbs.isEmpty)
        #expect((45...90).contains(practice.blocks[0].seconds), "\(practice.blocks[0].seconds) s")
    }

    /// Nothing was played: nothing to tell. All is right in a check-up of the ear: it ends by itself, and much is known at once. Asked for again, it comes first in Automatic practice.
    @Test func aCheckUpFillsTheSkillsAndCanBeAskedForAgain() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let home = scratch.appending(path: UUID().uuidString), day = Rounds([.notes], in: home), map = SkillMap(home), course = day.courses[.notes]!
        map.refreshNow()
        #expect(map.report.lines.isEmpty && map.report.gaps.isEmpty)
        day.practice.start(); day.begin()
        await day.play(3000) { !course.awaitsPlacement }
        #expect(!course.awaitsPlacement)
        #expect(course.path.filter(course.isFirm).count + course.learning.count > 10)
        day.engine.stop(); day.practice.leave(Settings()); day.statistics.notes.flush()
        map.refreshNow()
        #expect(!map.report.lines.isEmpty && map.report.lines.allSatisfy { $0.away == 0 })
        let courses = [Subject.notes: course, .theory: Course(.theory, Settings(), home.appending(path: "theory"))]
        courses[.theory]!.leaveCheckUp()
        #expect(!courses[.theory]!.awaitsPlacement)
        #expect(Practice.needed(courses)?.kind != .checkUp)
        course.startCheckUp()
        let first = try #require(Practice.needed(courses))
        #expect((first.subject, first.kind, first.reason) == (.notes, .checkUp, "Check-up: finds where to begin"))
    }

    /// Improvisation ends with its five minutes as the others do, after an exercise. A key each second, and the pedal where a round in free tempo waits for it.
    @Test func improvisationEndsWithItsTime() async {
        let day = Rounds([.solo])
        day.practice.start(); day.begin()
        #expect(day.practice.block?.subject == .solo && day.runs)
        var key = 60
        for _ in 0..<1200 where day.practice.stage == .training {
            if let own = day.engine as? Soloist { if own.asksDone { own.done() } else { own.key(key, true, at: Clock.now, velocity: 64); own.key(key, false, at: Clock.now) } }
            key = key == 60 ? 62 : 60
            day.practice.practise()
            await go(1)
        }
        #expect(day.practice.stage != .training && (150...450).contains(day.practice.blocks[0].seconds), "\(day.practice.blocks[0].seconds) s")
    }

    /// "Automatic practice stands still in Theory passages when a key has no piece of the level": a training that finds nothing in any key is over at once, and does not come again in the session.
    @Test(arguments: [Subject.theory, .shift, .solo, .mistakes]) func nothingCanBeAsked(_ subject: Subject) async {
        let day = Rounds([subject])
        day.lacks = [subject]
        day.practice.start(); day.begin()
        #expect(day.practice.block?.subject == subject)
        await go(30) { day.practice.stage != .training }
        #expect(day.practice.stage == .done && day.practice.blocks.count == 1, "\(day.practice.stage), \(day.open ?? "nothing stands there")")
    }
    /// The same with a partner and in Fingering.
    @Test(.enabled(if: Others.isThere && Fingering.isThere, "this copy of the app has no music for them"), arguments: [Subject.others, .fingers]) func nothingCanBePlayed(_ subject: Subject) async {
        let day = Rounds([subject])
        day.lacks = [subject]
        day.practice.start(); day.begin()
        #expect(day.practice.block?.subject == subject)
        await go(30) { day.practice.stage != .training }
        #expect(day.practice.stage == .done && day.practice.blocks.count == 1, "\(day.practice.stage), \(day.open ?? "nothing stands there")")
    }

    /// A training says that it has nothing, and is skipped in the same moment: the one after it stays.
    @Test func onlyItselfIsEnded() async throws {
        let day = Rounds([.solo, .shift])
        day.practice.start(); day.begin()
        let first = try #require(day.practice.block?.id), engine = day.engine
        let says = try #require((engine as? Soloist)?.onEmpty ?? (engine as? Asker)?.onEmpty)
        says()
        day.practice.finish(share: nil)
        engine.stop()
        day.begin()
        let next = try #require(day.practice.block?.id)
        await go(5)
        #expect(next != first && day.practice.block?.id == next && day.practice.stage == .training)
    }
}

extension [Subject: Course] { @MainActor func flush() { values.forEach { $0.flush() } } }

/// A session of Automatic practice whose trainings are opened, paused and ended as by their pages (AutomaticView, SightReadingView, WorkPage).
@MainActor final class Rounds {
    let practice: Practice, statistics: Statistics, courses: [Subject: Course], player = Player()
    private(set) var engine: any Engine
    private(set) var hand: Hand?
    /// For nothing of these there is any music.
    var lacks: Set<Subject> = []

    init(_ subjects: [Subject], _ settings: Settings = Settings(), in home: URL = scratch.appending(path: UUID().uuidString)) {
        statistics = Statistics(home.appending(path: "statistics"))
        courses = Dictionary(uniqueKeysWithValues: subjects.map { ($0, Course($0, settings, home.appending(path: "course \($0.rawValue)"))) })
        practice = Practice(courses, statistics, settings)
        engine = Trainer(player, statistics, courses[subjects[0]]!)
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        UserDefaults.standard.removeObject(forKey: "usualLengths")
    }

    /// The card is over, and the page of the training stands there: it begins at once, or waits for the pedal.
    func begin(started: Bool = true) {
        practice.begin(started: started)
        guard practice.stage == .training, let subject = practice.block?.subject, let course = courses[subject] else { return }
        hand = nil
        switch subject {
        case .notes: ask(EarTrainer(player, statistics, course))
        case .chords: ask(ChordTrainer(player, statistics, course))
        // Melodies follow each other on the page; with whole tunes the questions take turns.
        case .byEar where practice.block?.part != Quiz.Kind.melody.rawValue: ask(EarTrainer(player, statistics, course))
        case .theory, .shift:
            let own = Asker(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _, _ in true } }
            ask(own)
        case .solo:
            let own = Soloist(player, statistics, course)
            engine = own
            own.enter()
            practice.attend(own)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.start(practice.settings, waiting: practice.waits)
        case .others:
            let own = Duettist(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.enter()
            round(own) { own.start(practice.settings, waiting: $0) }
        case .fingers:
            let own = Fingerer(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.enter()
            round(own) { own.start(practice.settings, waiting: $0) }
        case .mistakes:
            let own = MistakeFinder(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            ask(own)
        default:
            let own = SightReader(player, statistics, course)
            engine = own
            hand = Hand(own, statistics)
            practice.lead(own)
            own.start(practice.settings, waiting: practice.waits)
        }
    }

    private func round(_ own: some Engine & Graded, _ start: (Bool) -> Void) {
        engine = own
        practice.attend(own)
        start(practice.waits)
    }
    private func ask(_ own: any Asking) {
        engine = own
        practice.attend(own)
        own.enter()
        if !practice.waits { own.start(practice.settings) }
    }

    /// The pedal, after a pause or at the beginning.
    func goOn() {
        practice.practise()
        switch engine {
        case let own as any Asking: own.start(practice.settings)
        case let own as SightReader: own.resume()
        case let own as Soloist: own.toggle()
        default: break
        }
    }

    var runs: Bool {
        switch engine {
        case let own as SightReader: own.phase == .playing
        case let own as Soloist: own.phase == .playing
        case let own as any Asking: own.stands != nil
        default: false
        }
    }

    /// Something stands there to be answered or played.
    var isOpen: Bool { (engine as? any Asking)?.takesAnswer ?? runs }

    /// What it is.
    var open: String? {
        switch engine {
        case let own as SightReader: own.passages.indices.contains(own.playing) ? "\(ObjectIdentifier(own.passages[own.playing]))" : nil
        case let own as Soloist: own.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" }
        case let own as any Asking: own.stands
        default: nil
        }
    }

    var isCheckUp: Bool {
        switch engine {
        case let own as SightReader: own.isCheckUp
        case let own as EarTrainer: own.course.isPlacing
        case let own as ChordTrainer: own.isCheckUp
        case let own as Asker: own.isCheckUp
        default: false
        }
    }

    /// "I don't know", as the button under the question.
    func pass() {
        switch engine {
        case let own as SightReader: own.pass()
        case let own as EarTrainer: own.part == .notes ? own.notes.pass() : own.part == .short ? own.short.pass() : own.rows.pass()
        case let own as ChordTrainer: own.pass()
        case let own as Asker: own.pass()
        default: break
        }
        practice.practise()
    }

    /// Time goes by without a key.
    func wait(_ seconds: Double) async {
        if let hand {
            hand.change = { _, _, _, _ in [] }
            hand.go(Clock.now + seconds) { practice.stage != .training }
        } else { await go(seconds) { practice.stage != .training } }
    }

    /// What stands there is answered right.
    func answer() async {
        guard let own = engine as? any Asking else { return }
        await own.answer(statistics)
        practice.practise()
    }

    /// Plays all that comes, right, up to `seconds` or until something is so.
    func play(_ seconds: Double, until isDone: () -> Bool) async {
        let end = Clock.now + seconds
        while !isDone(), Clock.now < end {
            if let hand {
                var second = 0.0
                hand.go(end) {
                    if Clock.now >= second + 1 { second = Clock.now; practice.practise() }
                    return isDone()
                }
            } else if engine is any Asking { await answer() } else {
                practice.practise()
                await go(1)
            }
            await go(0)
        }
    }
}

extension Asking {
    /// What is asked now, also while it sounds; nothing while it does not run.
    var stands: String? {
        switch self {
        case let own as Trainer: own.phase == .stopped ? nil : "\(own.question)"
        case let own as Asker: own.phase == .stopped ? nil : own.question.map { "\($0.item) \($0.key) \($0.notes)" } ?? ""
        case let own as ChordTrainer: own.chord.map { "\($0.id) \(own.symbol)" }
        case let own as EarTrainer: own.part == .notes ? own.notes.stands : own.part == .short ? own.short.stands : own.rows.phase == .playing ? "\(own.rows.passages.first.map(ObjectIdentifier.init) as Any)" : nil
        default: nil
        }
    }

    /// An answer is waited for: the app's own `isOpen` is true while the question sounds, too.
    var takesAnswer: Bool {
        switch self {
        case let own as Trainer: own.phase == .answering
        case let own as Asker: own.phase == .answering
        case let own as ChordTrainer: own.chord != nil && own.answer.isEmpty && own.correct != true
        case let own as EarTrainer: own.part == .notes ? own.notes.takesAnswer : own.part == .short ? own.short.takesAnswer : own.rows.phase == .playing
        default: false
        }
    }

    /// The app has taken the answer as right. A new item says so, too, and is not counted.
    var isRight: Bool {
        switch self {
        case let own as Trainer: own.phase == .shown && !own.incorrect
        case let own as Asker: own.phase == .shown && !own.incorrect
        case let own as ChordTrainer: own.correct == true
        case let own as EarTrainer: own.part == .notes ? own.notes.isRight : own.part == .short ? own.short.isRight : own.rows.accuracy == 1
        default: false
        }
    }

    /// Waits until something is asked, and answers it: right, or wrong with the last key of the first moment one too high. What has a beat is played in time, or looked for.
    /// `room`: on a keyboard with few keys in the octave in which it lies there, all of it or else each moment by itself.
    /// Whether the app took it as right.
    @discardableResult func answer(_ statistics: Statistics, right: Bool = true, on room: Room = .whole) async -> Bool {
        await go(60) { takesAnswer }
        guard takesAnswer else { return false }
        var isMet = false
        func press(_ moments: [[Int]], side: Int? = nil) async {
            let moments = right ? moments : [moments[0].dropLast() + [moments[0].last! + (side.map { $0 == 0 ? 1 : -2 * $0 } ?? 1)]]
            for moment in side == nil ? room.lying(moments) : moments {
                moment.forEach { key($0, true) }
                await go(0.4)
                isMet = isRight
                moment.forEach { key($0, false) }
                isMet = isMet || isRight
            }
        }
        switch self {
        case let own as Trainer: await press(own.row.moments.map { $0.map(\.key) })
        case let own as Asker: if let question = own.question { await press(question.moments, side: question.side) }
        case let own as ChordTrainer: if let chord = own.chord { await press([chord.notes.map(\.key)]) }
        case let own as EarTrainer:
            switch own.part {
            case .notes: await press(own.notes.row.moments.map { $0.map(\.key) })
            case .short: if let question = own.short.question { await press(question.moments, side: question.side) }
            case .rows:
                let hand = Hand(own.rows, statistics)
                if !right { hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] }; hand.tries = { [unowned hand] number, _ in [hand.stranger(number)] } }
                hand.go(Clock.now + 400) { own.part != .rows || own.rows.phase == .stopped }
                isMet = own.rows.accuracy == 1
                await go(0)
            }
        default: break
        }
        return isMet
    }
}

extension Room {
    @MainActor func lying(_ moments: [[Int]]) -> [[Int]] {
        func moved(_ keys: [Int]) -> Int? { [0, -12, 12, -24, 24, -36, 36].first { by in keys.allSatisfy { range.contains($0 + by) } } }
        if isWhole { return moments }
        if let by = moved(moments.flatMap { $0 }) { return moments.map { $0.map { $0 + by } } }
        return moments.map { keys in moved(keys).map { by in keys.map { $0 + by } } ?? keys.map(near) }
    }
}

extension Question {
    /// The keys of its answer, one moment after the other.
    var moments: [[Int]] {
        if let side { return [[(given.first?.first?.key ?? notes[0]) + side]] }
        if let tune { return tune.fits.map { fit in fit[0].classes.sorted().map { 48 + $0 } } }
        return answer.map { $0.map(\.key) }
    }
}
