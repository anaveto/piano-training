import Foundation
import Testing

/// The check-ups: they begin with the easiest, end where practice begins, and take a few minutes.
@MainActor struct PlacingTests {
    init() {
        begin()
        UserDefaults.standard.register(defaults: ["checkUp": true])
    }

    private func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course { Course(subject, settings, scratch.appending(path: UUID().uuidString)) }

    /// Answers for the training: right, wrong, or "I don't know".
    private func answer(_ course: Course, _ item: String, _ isRight: Bool, passes: Bool = false) {
        if !isRight, passes { return course.pass(item) }
        switch course.subject {
        case .chords: course.answer(chord: item, right: isRight, seconds: 2)
        case .notes where Quiz.kind(item) == nil:
            let row = course.question(item, after: [])
            course.answer(row, isRight ? row.notes : row.notes.dropLast() + [row.notes.last! + 1], isRight: isRight, seconds: 0.5 * Double(row.notes.count))
        case .notes, .byEar, .theory: course.answer(heard: item, right: isRight, seconds: 2)
        case .rhythm: course.played(rhythm: item, share: isRight ? 0.95 : 0.4, staves: [1, 1], alone: false)
        default: course.played(harmony: item, share: isRight ? 0.95 : 0.4)
        }
    }
    private func firm(_ course: Course) -> Set<String> { Set(course.path.filter(course.isFirm).map(course.kind(of:))) }

    /// Wherever a player's knowledge ends, it is found in a few steps, from the easiest on, and the part that is done never goes back.
    @Test(arguments: [Subject.notes, .chords, .byEar, .theory, .rhythm, .harmony, .leads, .solo]) func whereKnowledgeEndsIsFound(_ subject: Subject) throws {
        guard Subject.there.contains(subject) else { return }
        for passes in [false, true] {
            var knows = 0, count = 1
            while knows <= count {
                let course = course(subject)
                course.begin()
                let plan = try #require(course.placement?.plan)
                count = plan.count
                // One that is not among the kinds of the plan lies before or behind that where the knowledge ends.
                let ends = knows < count ? course.path.firstIndex { course.kind(of: $0) == plan[knows] }! : course.path.count
                var asked: [String] = [], shares = [0.0]
                while course.isPlacing, asked.count < 100 {
                    let item = course.next(not: asked.last)
                    #expect(item != asked.last || course.path.filter { course.kind(of: $0) == course.kind(of: item) }.count == 1, "\(item) twice in a row")
                    asked.append(item)
                    answer(course, item, plan.firstIndex(of: course.kind(of: item)).map { $0 < knows } ?? (course.path.firstIndex(of: item)! < ends), passes: passes)
                    if let left = course.placingLeft?.share { shares.append(left) }
                }
                #expect(asked[0] == course.path.first { course.kind(of: $0) == plan[0] })
                #expect(asked.count <= (subject.isPlayed ? 8 : subject == .notes ? 24 : 18), "\(asked.count) with \(knows) of \(count) known")
                #expect(!zip(shares, shares.dropFirst()).contains { $1 < $0 } && shares.last! <= 0.95, "\(shares)")
                let firm = firm(course)
                #expect(firm.allSatisfy { kind in plan.firstIndex(of: kind).map { $0 < knows } ?? true } && plan.prefix(max(0, knows - 2)).allSatisfy(firm.contains), "\(knows) known, found \(firm.sorted())")
                knows += 1
            }
        }
    }

    /// Someone who reads as well as this level and has a fifth less right for each level above it begins there, not with music that is too hard.
    @Test(arguments: [0.1, 0.5, 1, 1.5, 2, 3, 4, 5, 6, 7, 7.5, 8, 8.5, 9, 9.5]) func aReaderBeginsAtTheirLevel(_ reads: Double) {
        let course = course(.keys)
        course.begin()
        var levels: [Double] = []
        while course.isPlacing, levels.count < 20 {
            let item = course.next(), first = course.firstStep(), level = first ?? max(1, course.level("Classical"))
            let share = min(1, max(0.1, 0.85 - (level < 1 && reads < 1 ? 0.5 : 0.2) * (level - reads)))
            levels.append(level)
            if first != nil { course.played(first: level, item, share: share) } else { course.played(extract: "\(levels.count)", style: "Classical", level: level, item, share: share, staves: [1, 1], alone: false) }
        }
        let found = course.level("Classical")
        #expect(abs(found - reads) <= 0.7 && levels.count <= 6, "begins at \(found) after \(levels)")
    }

    /// Whoever knows the path up to somewhere is taken to know about as much: the beginning of a kind that goes on through all of it says nothing of its end.
    @Test(arguments: [Subject.notes, .chords, .theory, .rhythm], [0.1, 0.4, 0.8]) func asMuchIsTakenAsKnownAsIs(_ subject: Subject, _ knows: Double) {
        for _ in 0..<10 {
            let course = course(subject), known = Set(course.path.prefix(Int(knows * Double(course.path.count))))
            course.begin()
            var asked = 0, last: String?
            while course.isPlacing, asked < 100 {
                let item = course.next(not: last)
                answer(course, item, known.contains(item))
                (asked, last) = (asked + 1, item)
            }
            let share = Double(course.path.filter(course.isFirm).count) / Double(course.path.count)
            #expect(share <= knows + 0.2 && share >= 0.5 * knows && asked <= (subject.isPlayed ? 8 : 24), "\(share) in \(asked)")
        }
    }

    /// One slip of somebody who knows all, and one lucky guess of somebody who knows nothing.
    @Test(arguments: [Subject.notes, .chords, .byEar, .theory]) func oneSlipDoesNotDecide(_ subject: Subject) {
        for number in 0..<8 { for knows in [true, false] {
            let course = course(subject)
            course.begin()
            var asked = 0, last: String?
            while course.isPlacing, asked < 100 {
                let item = course.next(not: last)
                answer(course, item, knows != (asked == number))
                (asked, last) = (asked + 1, item)
            }
            // A whole tune is taken for known by nobody who has not played it.
            let path = course.path.filter { !Quiz.isWhole($0) }, share = Double(path.filter(course.isFirm).count) / Double(path.count)
            #expect(knows ? share > 0.8 : share < 0.12, "\(share) with question \(number + 1) \(knows ? "wrong" : "right")")
        } }
    }

    /// Lead sheets come in keys with few signs first.
    @Test func leadSheetsBeginInEasyKeys() {
        guard Subject.there.contains(.leads) else { return }
        for _ in 0..<20 {
            let course = course(.leads)
            course.begin()
            var signs: [Int] = []
            while course.isPlacing, signs.count < 20 { let item = course.next(); signs.append(abs(Leads.split(item)!.sharps)); answer(course, item, true) }
            #expect(zip(signs, [0, 2, 3, 4]).allSatisfy { $0 <= $1 }, "\(signs)")
        }
    }

    /// Improvisation begins with what its check-up asks.
    @Test func improvisationBeginsWithItsQuestion() throws {
        let (reader, player, statistics, _) = session(.solo, Settings()), trainer = Soloist(player, statistics, reader.course)
        trainer.start(Settings(), waiting: true)
        defer { trainer.stop() }
        let own = try #require(trainer.exercise.map { "\($0.progression.id):\($0.way.rawValue):\($0.key.rawValue)" })
        #expect(reader.course.isPlacing && own == reader.course.path.first && reader.course.placement?.asked == [own])
    }

    /// By the clock, with the count-offs and the rounds in free tempo: from a beginner to one who knows all.
    @Test(arguments: [Subject.rhythm, .technique, .harmony, .leads, .keys], [0, 0.25, 0.5, 0.75, 1]) func itIsOverInFiveMinutes(_ subject: Subject, _ knows: Double) {
        guard Subject.there.contains(subject) else { return }
        Clock.now = 2000
        var settings = Settings(), known: [Int: Bool] = [:], wrongs = 0
        settings.options.dynamics = .no
        let own = Sitting(subject, with: settings), reader = own.reader, course = reader.course
        // Seconds between two chords as the user took them in free tempo; else two notes a second.
        own.hand.ease = subject == .harmony ? 3.5 : 0.5
        func isRight(_ number: Int) -> Bool {
            if subject == .keys { return (reader.passages[number].level ?? 0) <= 9 * knows }
            guard let item = reader.questions[number]?.item else { return true }
            if subject == .technique {
                let group = Drill.split(item)!.group
                return Drill(group)!.form == .reach ? Double(course.leaps.firstIndex(of: group)!) < knows * Double(course.leaps.count) : knows > 0 && reader.questions[number]!.speed <= max(150, 480 * knows) * Course.ease(group)
            }
            let plan = course.placement?.plan ?? []
            return plan.firstIndex(of: course.kind(of: item)).map { Double($0) < knows * Double(plan.count) } ?? true
        }
        own.hand.change = { number, _, _, hit in
            let right = known[number] ?? isRight(number)
            known[number] = right
            // Of one that cannot be played every other note is left out, and the rest comes much too late.
            wrongs += right ? 0 : 1
            return right ? [hit] : wrongs % 2 == 0 ? [Hit(key: hit.key + 1, on: hit.on + 0.3, off: hit.off + 0.3)] : []
        }
        // In free tempo another key is tried before each chord.
        own.hand.tries = { [hand = own.hand] number, _ in
            known[number] = known[number] ?? isRight(number)
            return known[number]! ? [] : [hand.stranger(number)]
        }
        #expect(reader.isCheckUp)
        own.hand.go(Clock.now + 900) { !reader.isCheckUp || reader.phase == .stopped }
        #expect(!reader.isCheckUp && Clock.now - 2000 <= 300, "\(Int(Clock.now - 2000)) s, \(reader.course.placement?.questions ?? 0) answered")
    }

    /// Each exercise heard, read and played: so it takes twice as long, and one in four goes wrong anywhere. It ends in time, with what was found until then.
    @Test(arguments: [Subject.rhythm, .harmony, .leads], 0..<8) func itIsOverInFiveMinutesWhenHeardFirst(_ subject: Subject, _ number: Int) {
        guard Subject.there.contains(subject) else { return }
        Clock.now = 2000
        var settings = Settings()
        settings.options.dynamics = .no
        settings.listens = true
        /// Of eleven rounds three go wrong, for each number other ones; the first player knows all.
        func isRight(_ place: Int) -> Bool { number == 0 || (37 * place + 5 * number) % 11 > 2 }
        let own = Sitting(subject, with: settings), reader = own.reader
        own.hand.ease = subject == .harmony ? 3.5 : 0.5
        own.hand.change = { place, _, _, hit in
            isRight(place) ? [hit] : [Hit(key: hit.key + 1, on: hit.on, off: hit.off)]
        }
        own.hand.tries = { [hand = own.hand] place, _ in isRight(place) ? [] : [hand.stranger(place)] }
        #expect(reader.isCheckUp && reader.passages[0].tapping?.isHeard == true)
        // Nobody waits, so all of it counts, what the app plays, too.
        var spent = 0.0, lost = 0.0
        own.hand.go(Clock.now + 1200) {
            if let seconds = reader.course.placement?.seconds, seconds != spent { (spent, lost) = (seconds, max(lost, Clock.now - 2000 - seconds)) }
            return !reader.isCheckUp || reader.phase == .stopped
        }
        #expect(!reader.isCheckUp && Clock.now - 2000 <= 300, "\(Int(Clock.now - 2000)) s")
        #expect(lost < 5, "\(Int(lost)) s of it were not counted")
        #expect(number > 0 || reader.course.path.contains(where: reader.course.isFirm))
    }

    /// The time in which nobody played, a pause or somebody at the door, is none of the check-up's.
    @Test(arguments: [false, true]) func waitingIsNoTimeOfIt(_ isPaused: Bool) {
        Clock.now = 2000
        var settings = Settings(); settings.options.dynamics = .no
        let own = Sitting(.harmony, with: settings), reader = own.reader
        own.hand.go(Clock.now + 60) { reader.passages[0].isScheduled }
        if isPaused { reader.pause() }
        Clock.now += 1000
        if isPaused { reader.resume() }
        // The very first one is a single stroke.
        own.hand.go(Clock.now + 300) { reader.course.placement?.questions ?? 9 > 1 }
        #expect(reader.isCheckUp && (1..<200).contains(reader.course.placement?.seconds ?? 0), "\(reader.course.placement?.seconds ?? 0) s")
    }

    /// A progression that the check-up took as learned and that never gets clean casts doubt on its kind: another one of it comes before all others, and when that fails, too, the
    /// kind is to be learned. One that gets clean is no more than that.
    @Test(arguments: [true, false]) func aTurnThatNeverGetsCleanCastsDoubt(_ isClean: Bool) throws {
        Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); settings.harmony.isFree = false
        let course = course(.harmony, settings), kind = "open"
        course.begin()
        while course.isPlacing { answer(course, course.next(), true) }
        #expect(firm(course).contains(kind))
        var item = try #require(course.path.first { course.kind(of: $0) == kind && course[$0].isTaken == true })
        for turn in 1...2 {
            let group = Harmony.group(item), id = Course.id(harmony: group)
            var climb = try #require(course.climb(harmony: group)), rounds = 0
            while !climb.isOver, rounds < 200 {
                let result: Climb.Turn = if case .free = climb.round { .free } else { isClean ? .clean : .mistake }
                climb.seconds += 20
                _ = climb.count(result, course.settings.push, isLate: climb.seconds >= 600)
                _ = Speeds.shared.keep(climb, of: id, clean: result == .clean ? climb.tempo : nil)
                rounds += 1
            }
            // It had all of its time in this key.
            course.played(harmony: "\(group):\(climb.key)", share: 1, climb: climb)
            course.putAwayLeft(until: Date.days(since: 2026))
            #expect(course["\(group):\(climb.key)"].isTaken != true, "\(group) is still taken as learned")
            if isClean { break }
            if turn == 1 {
                item = try #require(course.path.first { course[$0].isTaken == true && course[$0].due == 0 })
                #expect(course.kind(of: item) == kind && Harmony.group(item) != group && (0..<20).contains { _ in course.next() == item }, "\(item) comes next")
            }
        }
        #expect(firm(course).contains(kind) == isClean)
    }

    /// One that version 35.11 began goes on with its answers; only chords close to one another, which lay in any octave then, are asked again.
    @Test func oneThatWasBegunGoesOn() throws {
        let folder = scratch.appending(path: UUID().uuidString), size = course(.harmony).path.count, new = course(.harmony)
        new.startCheckUp()
        let plan = try #require(new.placement?.plan), good = ["I-IV-V7/7-I/3:close:7", "I*2-V*2:left:7", "IV-V-iii-vi:position:7", "I*2:root:7", "I*2:open:7"]
        func list(_ all: [String]) -> String { "[" + all.map { "\"\($0)\"" }.joined(separator: ",") + "]" }
        let kinds = #"{"root":{"easy":1,"easyRight":1,"hard":1,"hardRight":1,"verdict":2},"position":{"easy":0,"easyRight":0,"hard":1,"hardRight":1,"verdict":2},"close":{"easy":0,"easyRight":0,"hard":1,"hardRight":1,"verdict":2},"left":{"easy":1,"easyRight":1,"hard":1,"hardRight":0,"verdict":1},"open":{"easy":0,"easyRight":0,"hard":1,"hardRight":1,"verdict":2},"shell":{"easy":0,"easyRight":0,"hard":1,"hardRight":0},"guide":{"easy":0,"easyRight":0,"hard":1,"hardRight":0}}"#
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":2,"asked":1,"isPlaced":true,"items":{},"seen":[],"times":[],"levels":{},"placement":{"questions":9,"kinds":\#(kinds),"levels":[],"missed":[],"plan":\#(list(plan)),"asked":\#(list(good)),"low":0,"high":0,"size":\#(size),"good":\#(list(good))}}"#.utf8).write(to: folder.appending(path: "harmony.json"))
        let course = Course(.harmony, Settings(), folder)
        #expect(course.placement?.questions == 9)
        course.begin()
        var asked: [String] = []
        while course.isPlacing, asked.count < 30 {
            let item = course.next()
            guard course.isPlacing else { break }
            asked.append(course.kind(of: item))
            answer(course, item, true)
        }
        #expect(asked == ["close", "left"], "\(plan)")
        // A style between them, which version 35.11 did not ask, goes with those beside it.
        #expect(Set(firm(course).filter { !$0.hasPrefix("style-") }) == ["root", "position", "close", "left", "open"])
    }
}
