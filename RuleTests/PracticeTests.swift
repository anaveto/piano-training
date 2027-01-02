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
        // Each of its areas may come twice.
        for _ in 0...2 * day.courses[.theory]!.parts.count where day.practice.stage != .done {
            times[day.practice.block?.part ?? "", default: 0] += 1
            day.begin()
            await go(8) { day.isOpen }
            day.engine.stop()
            day.practice.finish(share: nil)
        }
        #expect(day.practice.stage == .done)
        #expect(!times.isEmpty && times.values.allSatisfy { $0 <= 2 }, "\(times)")
    }

    /// A check-up has a time of its own, whatever that of a session is: with a short one it ends there, and what was found until then counts; otherwise it is over before.
    @Test(arguments: [1, 5]) func aCheckUpHasItsOwnTime(_ most: Int) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var settings = Settings(); (settings.practiceBlock, settings.practiceCheckUp) = (6 - most, most)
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
        var settings = Settings(); settings.practiceBlock = 1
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
            #expect(block.seconds >= 30 && block.seconds < 600, "\(block.title): \(block.seconds) s")
            #expect(try #require(block.share) > 0.9, "\(block.title)")
        }
        let seen = practice.blocks.filter { !$0.goesOn }.prefix(3).map(\.field)
        #expect(Set(seen).count == seen.count)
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
        let day = Rounds([.technique, .theory], .byGroups), practice = day.practice
        practice.start()
        try #require(practice.block?.subject == .technique)
        day.begin()
        let number = practice.blocks.count
        #expect(practice.time(0)?.words.contains("about 5 min left") == true)
        // It begins with its round in free tempo, which counts as time; after a pause the same key goes on, with such a round before it.
        func begun() -> [String] { Speeds.shared.climbs.filter { !$0.value.isOver }.keys.sorted() }
        await day.play(20) { false }
        let open = begun()
        #expect(open.count == 1 && practice.blocks[number - 1].seconds > 10)
        day.engine.hold()
        await go(30)
        day.goOn()
        await day.play(20) { false }
        #expect(begun() == open && practice.blocks.count == number)
        await day.play(3000) { practice.blocks.count > number || practice.stage == .done }
        while practice.block?.goesOn == true, practice.stage == .card {
            let number = practice.blocks.count
            day.begin()
            await day.play(3000) { practice.blocks.count > number || practice.stage == .done }
        }
        let played = Speeds.shared.climbs.filter { $0.value.isOver }.keys.map { $0.split(separator: ":").dropLast().joined(separator: ":") }
        #expect(!played.isEmpty && Set(played).count == played.count, "\(played)")
        // One exercise after the other in this session, no longer than the last one takes.
        let seconds = practice.blocks.enumerated().filter { $0.offset == number - 1 || $0.offset >= number && $0.element.goesOn }.reduce(0) { $0 + $1.element.seconds }
        #expect(seconds >= 180 && seconds < 600, "\(practice.blocks.map { "\($0.title) \($0.seconds) s" })")
    }

    /// What never runs out has the time of any other session.
    @Test func whatNeverRunsOutTakesNoLonger() async throws {
        var settings = Settings(); settings.practiceBlock = 3
        let day = Rounds([.byEar], settings), practice = day.practice
        practice.start()
        for _ in 0..<20 where practice.block?.kind != .free { day.work(5) }
        try #require(practice.block?.kind == .free)
        day.begin()
        let number = practice.blocks.count
        await day.play(1200) { practice.blocks.count > number || practice.stage == .done }
        while practice.block?.goesOn == true, practice.stage == .card {
            let number = practice.blocks.count
            day.begin()
            await day.play(1200) { practice.blocks.count > number || practice.stage == .done }
        }
        // Melodies in a row and what follows them are one session.
        let blocks = practice.blocks.enumerated().filter { $0.offset == number - 1 || $0.offset >= number && $0.element.goesOn }.map(\.element), seconds = blocks.reduce(0) { $0 + $1.seconds }
        #expect(seconds >= 120 && seconds < 270, "\(blocks.map { "\($0.title) \($0.seconds) s" })")
    }

    /// Something new begins only if the session then ends nearer to its five minutes, whatever it is and however long it takes, of the same kind or of another one of its field; what is
    /// begun is finished. The page says so from the moment on at which nothing new follows. `usual`: how long it took before; else as the app has it at first.
    @Test(arguments: [Subject.notes, .byEar, .shift, .keys, .spare, .solo, .leads, .theory], [5.0, 20, 57, 110, 147, 180, 230, 240, 330, 600]) func nothingNewBeginsNearTheEnd(_ subject: Subject, _ length: Double) throws {
        for usual in [length, nil] {
            // Each question is a thing of its own here.
            let day = Rounds([subject], { var own = Settings(); own.plan.round = 1; return own }()), practice = day.practice
            if let usual { UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: ["", " free"].flatMap { end in ["", "round "].map { ($0 + subject.rawValue + end, usual) } }), forKey: "playedLengths") }
            practice.start()
            var things = 0, isLast = false, spent = 0.0
            repeat {
                practice.begin()
                practice.practise()
                let first = try #require(practice.block).seconds
                #expect(!practice.isOver(), "one of it comes, whatever it is")
                repeat {
                    #expect(!isLast, "one more after the last one, at \(spent) s")
                    #expect(spent < 300)
                    things += 1
                    for _ in 0..<Int(length) {
                        Clock.now += 1
                        practice.practise()
                        if practice.time(0)!.isEndless { isLast = true } else { #expect(!isLast) }
                    }
                    spent += length
                } while !practice.isOver() && things < 100
                #expect(practice.block!.seconds - first <= spent)
                practice.finish(share: 1)
            } while practice.stage == .card && practice.block?.goesOn == true && things < 100
            #expect(isLast && things < 100)
            // Of what goes on with more of the same the first one says how long the next one takes.
            guard usual != nil || [.solo, .leads].contains(subject) else { continue }
            #expect(things == 1 || abs(spent - 300) < abs(spent - length - 300), "\(things) of \(length) s")
            #expect(abs(spent - 300) <= abs(spent + length - 300), "\(things) of \(length) s")
        }
    }

    /// What is short is followed by other things of its field in the same session, and then comes another field.
    @Test func aShortThingIsFollowedByOthersOfItsField() throws {
        let day = Rounds([.chords, .theory, .byEar, .keys]), practice = day.practice
        practice.start()
        var sessions: [[Practice.Block]] = []
        while sessions.count < 6, practice.stage == .card, let block = practice.block {
            if block.goesOn { sessions[sessions.count - 1].append(block) } else { sessions.append([block]) }
            practice.begin()
            // A passage at sight takes a minute, a question five seconds.
            while !practice.isOver() { for _ in 0..<(block.subject == .keys ? 12 : 1) { Clock.now += 5; practice.practise() } }
            practice.finish(share: 1)
        }
        let whole = sessions.dropLast()
        #expect(whole.allSatisfy { Set($0.map(\.field)).count == 1 })
        #expect(zip(whole, whole.dropFirst()).allSatisfy { $0[0].field != $1[0].field })
        // Chord symbols and questions of theory take turns in one session.
        #expect(whole.contains { Set($0.map(\.subject)).isSuperset(of: [.chords, .theory]) }, "\(whole.map { $0.map(\.title) })")
    }

    /// The bars of a real piece come right after the exercise that has their pattern, before anything else of the field; after the five minutes nothing new begins.
    @Test(.enabled(if: hasFigures && Fingering.isThere, "this copy of the app has no pieces for the exercises"), arguments: [(60.0, false), (400, true)]) func aRealPieceComesRightAfter(_ seconds: Double, _ isOver: Bool) throws {
        let day = Rounds([.technique, .fingers]), practice = day.practice, course = try #require(day.courses[.technique])
        practice.start()
        try #require(practice.block?.part == Area.keys)
        practice.begin()
        #expect(!practice.isOver())
        guard case .climb(let own, var climb)? = course.nextTurn(practice.settings.push) else { Issue.record("nothing comes"); return }
        while !climb.isOver {
            let tempo = climb.tempo, isGraded = if case .graded = climb.round { true } else { false }
            _ = climb.count(isGraded ? .clean : .free, practice.settings.push)
            _ = Speeds.shared.keep(climb, of: own.id, clean: isGraded ? tempo : nil)
        }
        course.climbed(own, climb)
        for _ in 0..<Int(seconds / 5) { Clock.now += 5; practice.practise() }
        #expect(course.owedPiece(in: Area.keys) == own.id && practice.isOver() == isOver)
        #expect(course.takePiece() == own.id && course.owedPiece(in: Area.keys) == nil)
        #expect(practice.isOver(), "Fingering is the next thing of the field")
    }

    /// So many melodies in free tempo are one thing, as questions are, before something else of the field follows; in time each is one. In another key they never have a beat.
    @Test(arguments: [(Subject.byEar, true), (.byEar, false), (.shift, true)]) func melodiesComeInARow(_ subject: Subject, _ isFree: Bool) throws {
        var settings = Settings()
        settings.byEar.isFree = isFree
        let practice = Rounds([subject, .notes], settings).practice
        practice.start()
        for _ in 0..<3 where practice.block?.subject != subject {
            practice.begin()
            while !practice.isOver() { Clock.now += 5; practice.practise() }
            practice.finish(share: 1)
        }
        try #require(practice.block?.subject == subject)
        practice.begin()
        var count = 0
        while !practice.isOver(), count < 100 { count += 1; Clock.now += 5; practice.practise() }
        #expect(count == (isFree ? settings.plan.round : 1))
        practice.finish(share: 1)
        #expect(practice.block?.subject == .notes && practice.block?.goesOn == true)
    }

    /// Of Leaving notes out the step at work has its turn, and after it there are always other pages, of no step that was not reached.
    @Test func leavingNotesOutNeverRunsOut() throws {
        let course = Course(.spare, Settings(), scratch.appending(path: UUID().uuidString))
        func next() -> Practice.Need? { Rota(courses: [.spare: course], all: [.spare: course], turns: Turns(isKept: false), settings: Settings(), without: []).start(.reading, strict: 0) }
        let first = try #require(next())
        #expect(first.part == "first" && first.kind == .area)
        course.train("first")
        let then = try #require(next())
        #expect(then.part == nil && then.kind == .free)
    }

    /// A whole tune by ear waits until phrases go well: until then no session is opened for one.
    @Test func wholeTunesWaitForThePhrases() {
        let course = Course(.byEar, Settings(), scratch.appending(path: UUID().uuidString))
        func areas() -> Set<String?> { Set(Rota(courses: [.byEar: course], all: [.byEar: course], turns: Turns(isKept: false), settings: Settings(), without: []).waiting.map(\.part)) }
        #expect(areas() == ["melody"])
        for level in 1...12 { course.work(on: "melody:\(level)"); course.set("melody:\(level)", { var own = course["melody:\(level)"]; (own.stage, own.steps, own.due) = (.known, course.needed("melody:\(level)"), course.today() + 9); return own }()) }
        #expect(areas().contains("whole"))
    }

    /// Of Playing by ear and Transposing by ear no tune is reached before a phrase went well, and then none whose phrases are more than four levels harder.
    @Test(arguments: [(Subject.byEar, "melody"), (.shift, "phrase")]) func noTuneBeforeTheFirstPhrase(_ subject: Subject, _ phrase: String) {
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), tunes = course.path.filter { Quiz.kind($0)?.isWhole == true }
        #expect(!tunes.isEmpty && !tunes.contains(where: course.isReached), "\(tunes.filter(course.isReached).prefix(5))")
        let first = "\(phrase):1"
        course.work(on: first)
        course.set(first, { var own = course[first]; (own.stage, own.steps, own.due) = (.known, course.needed(first), course.today() + 9); return own }())
        let open = tunes.filter(course.isReached)
        #expect(!open.isEmpty && open.count < tunes.count)
        #expect(open.allSatisfy { WholeTunes.phrases[String(Quiz.rest($0).prefix { $0 != "/" })] ?? 99 <= 5 }, "\(open.prefix(5))")
    }

    /// A rhythm was played for minutes and then left off, and the app is closed: that was the turn of its field. One that was left off at once had none.
    @Test(arguments: [(200.0, false), (60, true)]) func leftOffAfterMinutesItHadItsTurn(_ seconds: Double, _ comesAgain: Bool) throws {
        let home = scratch.appending(path: UUID().uuidString), first = Rounds([.rhythm, .theory], in: home)
        first.practice.start()
        while let block = first.practice.block, block.field != .rhythm { first.work(60); try #require(first.practice.stage == .card, "no rhythm comes") }
        first.work(seconds, isSkipped: true)
        first.practice.end(); first.courses.flush()
        Turns.shared = Turns()
        let next = Rounds([.rhythm, .theory], in: home)
        next.practice.start()
        #expect((next.practice.block?.field == .rhythm) == comesAgain, "\(next.practice.block?.title ?? "nothing")")
    }

    /// Two other fields come between two sessions of one, also when the app was closed in between; with less than three there are as many as can be, as long as the others have something left.
    @Test(arguments: [true, false]) func twoOthersComeBetween(_ isClosed: Bool) throws {
        let all = Self.trainings.filter { $0 != .leads || LeadBook.isThere }.filter { $0 != .keys || Bank.isThere }
        for (off, gap) in [([], 2), ([.technique, .reading, .improvising, .ear, .rhythm, .pieces], 0), ([.technique, .reading, .improvising, .theory, .rhythm, .pieces], 0), ([.reading, .improvising, .ear, .rhythm, .pieces], 1)] as [([Field], Int)] {
            var settings = Settings()
            for field in off { settings.plan[field] = 0 }
            begin()
            Turns.shared = Turns()
            let home = scratch.appending(path: UUID().uuidString)
            var day = Rounds(all, settings, in: home), fields: [Field] = []
            day.practice.start()
            var blocks = 0
            while fields.count < 12, day.practice.stage == .card, let block = day.practice.block {
                blocks += 1
                try #require(blocks < 200, "\(fields), \(day.practice.blocks.suffix(5).map { "\($0.title) \($0.kind) \($0.goesOn) \($0.seconds)" })")
                let choice = Rota(courses: day.courses, all: day.courses, turns: .shared, settings: settings, without: []), near = fields.suffix(gap)
                if block.goesOn { day.work(60); continue }
                #expect(!near.contains(block.field) || !Field.allCases.contains { !near.contains($0) && !off.contains($0) && choice.start($0, strict: 0) != nil }, "\(block.field) after \(fields)")
                fields.append(block.field)
                day.work(60)
                guard isClosed else { continue }
                day.practice.end(); day.courses.flush()
                Turns.shared = Turns()
                day = Rounds(all, settings, in: home)
                day.practice.start()
            }
            #expect(fields.count >= 6 && fields.allSatisfy { !off.contains($0) }, "\(fields)")
        }
    }

    /// On a small keyboard only what lies on it comes, in five fields and more; a check-up that needs more keys waits for them.
    @Test(arguments: [25, 49]) func aSmallKeyboardHasItsOwnDay(_ keys: Int) throws {
        begin()
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var settings = Settings(), fields: [Field] = []
        (settings.keyCount, settings.mostKeys) = (keys, 88)
        let day = Rounds(Self.trainings.filter { $0 != .leads || LeadBook.isThere }.filter { $0 != .keys || Bank.isThere }, settings), practice = day.practice
        practice.start()
        while fields.count < 14, practice.stage == .card, let block = practice.block {
            let course = try #require(day.courses[block.subject])
            #expect(!course.isEmpty && block.part.map(course.parts.contains) != false, "\(block.title)")
            #expect(block.kind != .checkUp || !course.waitsForKeys, "\(block.title)")
            if !block.goesOn { fields.append(block.field) }
            day.work(60)
        }
        #expect(fields.count == 14 && Set(fields).count >= 5, "\(fields)")
    }

    /// The minutes go where the plan has them: what had less than its share comes first once each field had its turn.
    @Test func theFieldBehindItsShareComes() {
        begin()
        let turns = Turns(isKept: false), settings = Settings(), courses = Dictionary(uniqueKeysWithValues: [Subject.theory, .rhythm, .byEar, .technique].map { ($0, Course($0, settings, scratch.appending(path: UUID().uuidString))) }), today = courses[.theory]!.today()
        for (field, seconds) in [(Field.technique, 300.0), (.ear, 300), (.rhythm, 20), (.theory, 300), (.technique, 300), (.ear, 300)] {
            turns.begin(field, field.rawValue, field.rawValue, isNew: true, today)
            turns.spend(seconds, field, today)
        }
        let choice = Rota(courses: courses, all: courses, turns: turns, settings: settings, without: [])
        #expect(turns.part(.rhythm) < 2)
        #expect(choice.next().map { Field($0.area) } == .rhythm)
        turns.spend(3000, .rhythm, today)
        #expect(choice.next().map { Field($0.area) } == .theory)
        // A week later nothing of it counts.
        turns.spend(1, .ear, today + Turns.days)
        #expect(turns.part(.rhythm) == 0)
    }

    /// Sight reading with its extracts in free tempo alone.
    private func freeReading() throws -> Rounds {
        var settings = Settings(); (settings.leavesAreas, settings.practiceWithoutAreas) = (true, ["keys", "keys.pieces", "keys.free pieces"])
        let day = Rounds([.keys], settings)
        day.practice.start()
        day.practice.begin()
        try #require(day.practice.block?.part == Area.free)
        return day
    }
    /// Music stands on the page before its turn, and is asked for with the time that it would take by its beats. How long one of it takes is what was played, by how many there were; what was left does not count, nor what was only planned.
    @Test(arguments: [(2, 100, 0, 50), (1, 40, 0, 40), (3, 30, 1, nil), (2, 0, 0, nil)] as [(Int, Int, Int, Double?)]) func aLengthIsWhatWasPlayed(_ things: Int, _ seconds: Int, _ left: Int, _ length: Double?) throws {
        let day = try freeReading(), practice = day.practice
        for number in 1..<things { #expect(!practice.isOver(after: 11 * Double(number), isFollowing: true)) }
        practice.practise()
        for _ in 0..<seconds { Clock.now += 1; practice.practise() }
        for _ in 0..<left { day.statistics.notes.add(NoteLog.Left(training: Subject.keys.rawValue, how: "skipped", automatic: true)) }
        #expect(!practice.isOver(after: 0, isFollowing: true))
        let kept = UserDefaults.standard.dictionary(forKey: "playedLengths") as? [String: Double] ?? [:]
        #expect(kept == length.map { ["keys free": $0] } ?? [:])
    }
    /// Four bars take longer in free tempo than their beats say: no more of them stand there at once than five minutes have room for.
    @Test func freeTempoIsNotCountedByItsBeats() throws {
        let practice = try freeReading().practice
        var things = 1
        while things < 40, !practice.isOver(after: 11 * Double(things), isFollowing: true) { things += 1 }
        #expect(things == 6)
    }

    /// "Too hard" where a training has nothing easier, or "Too easy" where it has nothing harder: with the next question the training comes that has it, in the same session where it is of the same field, and "Undo" leads
    /// back, before it came, from its card and out of it. One that is left out today does not come.
    @Test(arguments: [([.notes, .byEar], true), ([.keys, .theory], false)] as [([Subject], Bool)], Level.allCases) func anotherTrainingHasWhatIsEasier(_ own: ([Subject], Bool), _ level: Level) throws {
        let (both, isOneField) = own
        let day = Rounds(both), practice = day.practice
        practice.start()
        practice.begin()
        let from = try #require(practice.block), to = try #require(both.first { $0 != from.subject }), pass = try #require(day.courses[from.subject]?.passTo)
        let undo = try #require(pass(to, level))
        undo()
        #expect(!practice.isOver(), "taken back before it came")
        func goOn() throws -> () -> Void {
            let back = try #require(day.courses[from.subject]?.passTo?(to, level))
            #expect(practice.isOver())
            practice.finish(share: 1)
            #expect(practice.stage == .card && practice.block?.subject == to && practice.block?.goesOn == isOneField)
            #expect(practice.block?.reason == "\(level == .hard ? "Easier" : "Harder") than \(from.subject.title)")
            return back
        }
        try goOn()()
        #expect(practice.stage == .card && practice.block?.subject == from.subject && practice.block?.part == from.part && practice.blocks.count == 2)
        practice.begin()
        let back = try goOn()
        practice.begin()
        #expect(!practice.isOver(), "one of it comes")
        back()
        #expect(practice.stage == .card && practice.block?.subject == from.subject && practice.block?.part == from.part)
        practice.begin()
        practice.end()
        #expect(day.courses.values.allSatisfy { $0.passTo == nil })
        back()
        #expect(practice.stage == .done)
    }
    @Test func aTrainingLeftOutIsNoWayDown() throws {
        var settings = Settings(); settings.practiceWithout = [Subject.notes.rawValue]
        let day = Rounds([.notes, .byEar], settings), practice = day.practice
        practice.start()
        practice.begin()
        #expect(practice.block?.subject == .byEar)
        #expect(day.courses[.byEar]?.passTo?(.notes, .hard) == nil && !practice.isOver())
    }

    /// After three minutes of something else: what waited for three days comes when it brings the session nearer to five minutes. Is it too long for that, the session is over, and what was worked yesterday does not
    /// take its place; that comes only where nothing else waits.
    @Test(arguments: [(200.0, Subject.harmony), (300, nil), (nil, .theory)] as [(Double?, Subject?)]) func nothingOfYesterdayFillsASession(_ length: Double?, _ wanted: Subject?) {
        begin()
        var day = 7, settings = Settings(); settings.practiceNew = 0
        settings.harmony.isFree = false
        let turns = Turns(isKept: false), courses = Dictionary(uniqueKeysWithValues: (length == nil ? [Subject.theory] : [.theory, .harmony]).map { ($0, Course($0, settings, scratch.appending(path: UUID().uuidString))) })
        courses.values.forEach { $0.today = { day } }
        if let own = courses[.harmony] { own.train(own.parts[0]) }
        day = 9; courses[.theory]!.train(courses[.theory]!.parts[0])
        day = 10
        func time(_ need: Practice.Need) -> Double { need.subject == .harmony ? length! : 192 }
        let choice = Rota(courses: courses, all: courses, turns: turns, settings: settings, without: []), next = choice.follow(Turns.Session(field: .theory), 180, most: 300, but: nil, length: time)
        #expect(next?.subject == wanted)
        // The page counts on what can follow, not on what does not come.
        let own = Practice.Need(subject: .theory, part: courses[.theory]!.parts[1], kind: .area, strength: 0, reason: "", last: 0)
        #expect(choice.shortest(.theory, after: own, but: nil, length: time) == length ?? 192)
    }

    /// A saved limit of ten minutes was that of all; one that the user chose stays.
    @Test(arguments: [("{\"push\":{\"minutes\":10}}", 0), ("{\"push\":{\"minutes\":7}}", 7), ("{\"push\":{\"minutes\":10},\"plan\":{\"round\":12}}", 10), ("{}", 0)]) func anExerciseTakesAsLongAsItTakes(_ saved: String, _ minutes: Int) throws {
        #expect(try Settings(saved: Data(saved.utf8)).push.minutes == minutes)
    }

    /// Music at sight that goes wrong has all its tries, also when the time of the area is over long before; then the area ends. What goes well is followed by the next one until then.
    @Test(arguments: [false, true]) func whatIsBegunHasAllItsTries(_ isRight: Bool) async throws {
        var settings = Settings(); settings.practiceBlock = 1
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
        var settings = Settings(); (settings.practiceBlock, settings.harmony.isFree) = (1, false)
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

    /// Where the progressions before went below the first tempo, a new one begins below what was clean there: failed at 60 they were put away clean at 20 or at 40. 20 is the slowest that there is. None has its turn in two keys on a day.
    @Test(arguments: [(30, 20), (50, 32), (100, 60)]) func aNewProgressionBeginsWhereOthersWereClean(_ clean: Int, _ wanted: Int) throws {
        begin()
        var settings = Settings(); settings.harmony.isFree = false
        let course = Course(.harmony, settings, scratch.appending(path: UUID().uuidString)), push = settings.push
        course.hasOneKey = true
        let groups = course.path.map(Harmony.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.filter { Harmony.pace($0) == 1 }
        #expect(course.tempo(harmony: groups[1]) == 60)
        var climb = try #require(course.climb(harmony: groups[0])), rounds = 0
        while !climb.isOver, rounds < 100 {
            var turn = Climb.Turn.free
            if case .graded(let tempo) = climb.round { turn = tempo <= clean ? .clean : .mistake }
            rounds += 1
            _ = climb.count(turn, push)
            _ = Speeds.shared.keep(climb, of: Course.id(harmony: groups[0]), clean: turn == .clean ? climb.clean.last : nil)
        }
        course.climbed(harmony: groups[0], climb)
        #expect(course.climb(harmony: groups[0]) == nil)
        let reached = Double(try #require(climb.fastest))
        #expect(abs(course.tempo(harmony: groups[1]) - max(20, min(60, 0.8 * reached))) < 0.01 && abs(course.tempo(harmony: groups[1]) - Double(wanted)) < 5, "\(reached)")
    }

    /// In free tempo there is nothing to put away: so many progressions come in a row as are set, as questions do. What was right counts for their skill, and then the session is over.
    @Test func progressionsInFreeTempoComeInARow() async throws {
        var settings = Settings(); (settings.practiceBlock, settings.plan.round) = (1, 3)
        let day = Rounds([.harmony], settings), course = day.courses[.harmony]!, practice = day.practice
        practice.start(); day.begin()
        // Two seconds for each chord: what is over within one second counts as not played.
        day.hand?.ease = 2
        let part = try #require(practice.block?.part), reader = try #require(day.engine as? SightReader)
        #expect(course.strength(part) == 0)
        await day.play(1200) { practice.blocks.first?.share != nil }
        #expect(practice.blocks.first?.share == 1 && course.strength(part) > 0 && Speeds.shared.climbs.isEmpty)
        #expect(reader.passages.count(where: \.isPlayed) == 3, "\(practice.blocks[0].seconds) s")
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
        #expect(day.practice.stage != .training && (150...450).contains(day.practice.blocks[0].seconds), "\(day.practice.blocks[0].seconds) s, one takes \(UserDefaults.standard.dictionary(forKey: "playedLengths") ?? [:])")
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
    /// One training opened by itself, with what is chosen by hand.
    private var alone: Settings?
    private(set) var engine: any Engine
    private(set) var hand: Hand?
    /// For nothing of these there is any music.
    var lacks: Set<Subject> = []
    /// What stands there waits for the pedal.
    private var waits = false

    init(_ subjects: [Subject], _ settings: Settings = Settings(), in home: URL = scratch.appending(path: UUID().uuidString)) {
        statistics = Statistics(home.appending(path: "statistics"))
        courses = Dictionary(uniqueKeysWithValues: subjects.map { ($0, Course($0, settings, home.appending(path: "course \($0.rawValue)"))) })
        practice = Practice(courses, statistics, settings)
        engine = Trainer(player, statistics, courses[subjects[0]]!)
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        UserDefaults.standard.removeObject(forKey: "playedLengths")
    }

    /// The card is over, and the page of the training stands there. `started`: the pedal is pressed at once; else it waits for it.
    func begin(started: Bool = true) {
        practice.begin()
        guard practice.stage == .training, let subject = practice.block?.subject, let course = courses[subject] else { return }
        run(subject, course, isStarted: started)
    }

    /// From its own page instead of Automatic practice.
    func open(_ subject: Subject, _ settings: Settings) {
        alone = settings
        run(subject, courses[subject]!)
    }

    private func run(_ subject: Subject, _ course: Course, isStarted: Bool = true) {
        let settings = alone ?? practice.settings
        waits = !isStarted && practice.waits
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
            if alone == nil { practice.attend(own) }
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.start(settings, waiting: waits)
        case .others:
            let own = Duettist(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.enter()
            round(own) { own.start(settings, waiting: $0) }
        case .fingers:
            let own = Fingerer(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            own.enter()
            round(own) { own.start(settings, waiting: $0) }
        case .rapid: ask(RapidTrainer(player, statistics, course))
        case .mistakes:
            let own = MistakeFinder(player, statistics, course)
            if lacks.contains(subject) { own.lacks = { _ in true } }
            ask(own)
        default:
            let own = SightReader(player, statistics, course)
            engine = own
            hand = Hand(own, statistics)
            if alone == nil { practice.lead(own) }
            own.start(settings, waiting: waits)
        }
    }

    private func round(_ own: some Engine & Graded, _ start: (Bool) -> Void) {
        engine = own
        if alone == nil { practice.attend(own) }
        start(waits)
    }

    /// The block is worked to its end with nobody at the piano, each thing of it in so many seconds. There is a sign every 20 seconds, for a longer gap than `idle` counts as a pause.
    /// `isSkipped`: each was left off before its end.
    func work(_ seconds: Double, isSkipped: Bool = false) {
        practice.begin()
        var count = 0
        while !practice.isOver(), count < 1000 {
            count += 1
            let end = Clock.now + seconds
            while Clock.now < end { Clock.now = min(end, Clock.now + 20); practice.practise() }
            if !isSkipped, let block = practice.block, let course = courses[block.subject], course.worksOneByOne { course.turnsDone += 1 }
        }
        #expect(count < 1000, "\(practice.block?.title ?? "-") does not end, \(practice.block?.seconds ?? 0) s")
        practice.finish(share: 1)
    }

    private func ask(_ own: any Asking) {
        engine = own
        if alone == nil { practice.attend(own) }
        own.enter()
        if !waits { own.start(alone ?? practice.settings) }
    }

    /// The pedal, after a pause or at the beginning.
    func goOn() {
        practice.practise()
        switch engine {
        case let own as any Asking: own.start(alone ?? practice.settings)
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
        case let own as Soloist: own.isCheckUp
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
        case let own as RapidTrainer: own.phase == .stopped ? nil : "\(own.question.map(\.key))"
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
        case let own as Asker where own.question?.fifths?.ask == .find:
            // A place is tapped; another one is wrong.
            let place = own.question!.fifths!.asked[0].place
            own.choose(right ? place : (place + 1) % 12)
            isMet = isRight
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
