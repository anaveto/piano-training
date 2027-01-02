import Foundation
import Testing

/// "In C: the legato pentascale, staccato, broken chords, block chords; the next day the next key."
@MainActor struct KeyOfTheDayTests {
    init() { begin() }

    nonisolated static let first = ["major:pentascale-1-apart", "major:pentascale-staccato-1-apart", "major:brokenSteps-1-apart", "major:steps-1-apart"]
    nonisolated static let firstInMinor = first.map { $0.replacingOccurrences(of: "major", with: "minor") }

    @Test func aKeyADay() {
        let learner = Learner()
        for (key, ids) in [("C", Self.first), ("G", Self.first), ("D", Self.first), ("Am", Self.firstInMinor), ("A", Self.first)] {
            let day = learner.practise(upTo: 30)
            #expect(day.map(\.id) == ids && day.allSatisfy { $0.key == key && $0.level == "Preparatory A" }, "\(day)")
            #expect(learner.course.nextTurn(learner.settings.push) == nil && !learner.course.hasWork(Area.keys))
            learner.nextDay()
        }
    }

    /// Whatever a day has room for: what is left of a key comes first on the next one, no exercise comes in two keys on a day, and none again before it had its turn in all keys.
    @Test(arguments: 1...5) func whatIsLeftComesFirst(_ aDay: Int) {
        let learner = Learner(), order = Syllabus.keys.map(\.name)
        var all: [Learner.Done] = []
        while all.count < 96 {
            let day = learner.practise(upTo: 30, most: aDay)
            #expect(day.count == min(aDay, 4), "\(all.count): \(day)")
            guard !day.isEmpty else { return }
            #expect(Set(day.map { $0.id.drop { $0 != ":" } }).count == day.count, "twice on a day: \(day)")
            all += day
            learner.nextDay()
        }
        #expect(Set(all.prefix(96).map { "\($0.key) \($0.id)" }).count == 96)
        // One key after the other, in the order of the syllabus.
        #expect(all.prefix(96).map { order.firstIndex(of: $0.key)! } == (0..<96).map { $0 / 4 })
    }

    /// Where the target was reached the next level comes with the next visit of that key, and not in the other keys. Contrary motion opens with the scale. The scales themselves would go on from quarter to eighth notes:
    /// these wait for the other keys.
    @Test func theNextLevelOfAKey() {
        let learner = Learner()
        #expect(learner.practise(upTo: 120).map(\.clean) == [100, 100, 60, 72])
        for _ in 1..<24 { learner.nextDay(); _ = learner.practise(upTo: 30) }
        learner.nextDay()
        let day = learner.practise(upTo: 30)
        #expect(Set(day.map(\.key)) == ["C"])
        #expect(day.map(\.id) == ["major:contrary-1-both", "M:broken-1-apart", "M:solid-1-apart"], "\(day)")
        learner.nextDay()
        #expect(learner.practise(upTo: 30).map(\.id) == Self.first)
    }

    /// In a further key an exercise begins at four fifths of what was clean in the last one, and no faster than at 60. Failed at 60 it was put away with its first clean round, at 40.
    @Test(arguments: [(40, 32), (50, 32), (100, 60)]) func itBeginsWhereTheLastKeyWas(_ able: Int, _ first: Int) {
        let learner = Learner()
        let before = learner.practise(upTo: able)
        #expect(before[0].first == 60)
        learner.nextDay()
        let next = learner.practise(upTo: able)
        #expect(next[0].id == before[0].id && next[0].first == min(60, Int((0.8 * Double(before[0].clean)).rounded())) && abs(next[0].first - first) <= 4, "\(before[0]), \(next[0])")
    }

    /// The app is closed in the middle of an exercise: it goes on with the same one, in the same key and at the same tempo.
    @Test func closedInTheMiddle() throws {
        let home = scratch.appending(path: UUID().uuidString), learner = Learner(in: home)
        _ = learner.practise(upTo: 30)
        learner.nextDay()
        _ = learner.work(upTo: 30)
        let open = try #require(learner.work(upTo: 200, rounds: 3))
        #expect(open.key == "G" && open.id == Self.first[1])
        let stood = try #require(Speeds.shared.climbs["\(open.id):8"])
        #expect(stood.say(stood.tempo) > open.first && !stood.isOver, "\(stood.account)")
        learner.course.flush()
        let again = Learner(in: home, day: 2)
        #expect(again.course.isMidway(Area.keys))
        guard case .climb(let own, let climb)? = again.course.nextTurn(again.settings.push) else { Issue.record("nothing comes"); return }
        #expect(own.id == open.id && MusicKey(rawValue: climb.key).name == "G" && climb.tempo == stood.tempo, "\(own.id) \(climb.account)")
        #expect(again.practise(upTo: 30).count == 3)
    }

    /// A chord with a rest after it has two beats: 60 beats are 30 chords, and the page counts as the metronome does.
    @Test func aRestAfterEachChord() async throws {
        let home = scratch.appending(path: UUID().uuidString), today = Date.days(since: 2026), learner = Learner(in: home.appending(path: "course"), day: today)
        for id in Self.first.prefix(3) { #expect(learner.work(upTo: 120)?.id == id) }
        learner.course.flush()
        let (reader, _, _, hand) = session(.technique, Settings(), in: home)
        reader.start(Settings(), waiting: false)
        hand.go(Clock.now + 300) { reader.passages.contains { !$0.isPractice } }
        let graded = try #require(reader.passages.first { !$0.isPractice })
        #expect(graded.item == "major:steps-1-apart:7" && graded.tempo == 60, "\(graded.item ?? "") at \(graded.tempo)")
        reader.stop()
    }

    // MARK: Real pieces

    /// "The end goal is always real pieces": once an exercise was clean at the tempo of its level some bars with its pattern come right after it, in this key where there are such. Each pattern has them once a day, and none
    /// comes while the exercise is slower.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [30, 120]) func realPieces(_ able: Int) {
        let learner = Learner()
        for key in ["C", "G"] {
            let before = learner.pieces.count, day = learner.practise(upTo: able), came = learner.pieces.dropFirst(before), patterns = came.compactMap { Figures.name($0) }
            #expect(Set(patterns) == (able < 60 ? [] : Set(day.compactMap { Figures.name($0.id) })) && Set(patterns).count == patterns.count, "\(key): \(came)")
            for id in came { #expect(learner.course.fast(id).map(\.name) == [key]) }
            learner.nextDay()
        }
        #expect(able < 60 || learner.pieces.first == Self.first[0])
    }

    /// With the key of the day switched off they come after an exercise that had its time for the day, from the share of its goal on that is set, 40 % at first: at 20 % none, at 60 % right after the first one.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [(0.2, false), (0.6, true)]) func realPiecesWithoutTheKeyOfTheDay(_ share: Double, _ come: Bool) {
        let course = Course(.technique, .byGroups, scratch.appending(path: UUID().uuidString)), push = course.settings.push
        var played: [String] = [], piece: String?
        while played.count < 6, piece == nil, let turn = course.nextTurn(push) {
            switch turn {
            case .loudness: Shades.shared.played(Shades.shared.next { _ in true }!, right: 8, of: 8)
            case .piece(let group): piece = group
            case .climb(let own, var climb):
                climb.seconds = 600
                while !climb.isOver {
                    let tempo = climb.tempo, isClean = Double(tempo) <= share * Double(course.goal(own.group))
                    _ = climb.count(isClean ? .clean : .mistake, push)
                    _ = Speeds.shared.keep(climb, of: own.id, clean: isClean ? tempo : nil)
                }
                course.climbed(own, climb)
                played.append(own.group)
            }
        }
        #expect(piece == (come ? played.last : nil) && (!come || played.count == 1), "\(played), then \(piece ?? "none")")
    }

    /// Where it was clean at that tempo when it was played last: in C on the first day, nowhere after a slower one in G, in D on the third.
    @Test func whereItWasReached() {
        let learner = Learner(), id = Self.first[0]
        var all: [[String]] = []
        for (able, count) in [(100, 1), (30, 50), (120, 50)] {
            _ = learner.practise(upTo: able, most: count)
            all.append(learner.course.fast(id).map(\.name))
            learner.nextDay()
        }
        #expect(all == [["C"], [], ["D"]])
        #expect(learner.course.reached(inKeys: id).speed == 100)
    }

    // MARK: Where somebody stands

    private func learner(scale: Double, clean: [String: Int] = [:]) throws -> Learner {
        let home = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["version": 2, "items": [String: Any](), "asked": 1, "times": [Double](), "seen": [String](), "isPlaced": true, "levels": ["major:run": scale]]).write(to: home.appending(path: "technique.json"))
        Kept.set(clean.mapValues { Speeds.Last(tempo: $0, day: 1, isOver: true) }, "lastSpeeds")
        Speeds.shared = Speeds()
        return Learner(in: home, day: 9)
    }

    /// Who plays the scales of a level in the check-up begins at that level in every key; who plays slower than the first one at the first.
    @Test(arguments: [(82.0, "Preparatory A"), (130, "Preparatory B"), (250, "Level 6"), (480, "Level 10")]) func theCheckUpGivesTheLevel(_ scale: Double, _ level: String) throws {
        let learner = try learner(scale: scale)
        for _ in 0..<2 {
            let day = learner.practise(upTo: 30)
            #expect(day.contains { $0.id.contains(":pentascale-1") || $0.id.contains(":scale-") } && day.first { $0.id.contains(":pentascale-1") || $0.id.contains(":scale-") && !$0.id.contains("chromatic") }?.level == level, "\(day)")
            learner.nextDay()
        }
    }

    /// A scale from before this was there counts in its key, where one octave is asked for; its key had its turn.
    @Test func whatWasPlayedBefore() throws {
        let learner = try learner(scale: 82, clean: ["major:run:8": 130, "major:run:7": 90])
        let day = learner.practise(upTo: 30)
        #expect(day.map(\.key) == Array(repeating: "D", count: 4) && day.map(\.id) == Self.first, "\(day)")
        #expect(learner.course.step(.legato, Syllabus.keys[1]) == 3 && learner.course.step(.legato, Syllabus.keys[0]) == 0)
    }

    // MARK: On fewer keys

    /// What comes lies on the keys that there are, in each key that has something for them, as the levels go up.
    @Test(arguments: [25, 49, 61]) func whatComesLiesOnTheKeys(_ keys: Int) throws {
        var settings = Settings()
        (settings.keyCount, settings.mostKeys) = (keys, 88)
        let learner = Learner(settings)
        var levels: Set<String> = []
        for day in 1...60 {
            let own = learner.practise(upTo: 120)
            // Nothing more lies there: scales come by themselves again.
            if own.isEmpty { #expect(!learner.course.isInKeys("Scales") || Syllabus.keys.allSatisfy { learner.course.lines(in: $0).allSatisfy { $0 == .chromatic } }, "nothing on day \(day)") }
            for one in own {
                let key = try #require(Syllabus.keys.first { $0.name == one.key }), drill = try #require(Drill(one.id)), all = drill.hands(in: key).joined().joined().map(\.key)
                #expect(settings.room.fits(all), "\(one.id) in \(one.key) on \(keys) keys")
                #expect(drill.fitted(in: key, settings.room).octaves == drill.octaves)
                levels.insert(one.level)
            }
            learner.nextDay()
        }
        #expect(levels.count > 1, "\(levels)")
    }

    // MARK: Beside the other groups

    // MARK: Where the tempo stops

    /// Day after day up to the one on which the scale in major stands at a limit: each key has its turn once, all stop at 70 at the same note.
    private func atAWall() throws -> (learner: Learner, id: String, wall: Wall) {
        let learner = Learner(), id = Self.first[0]
        learner.breaks = (id, 4)
        while Speeds.shared.stops[id] == nil {
            try #require(learner.day < 24)
            #expect(learner.course.wallTurn == nil)
            _ = learner.practise(upTo: 70)
            learner.nextDay()
        }
        return (learner, id, try #require(Speeds.shared.stops[id]))
    }

    /// "if there's a wall that can't be breached when trying to push tempo, it means the technique is at fault": found in the key of the day, too, where no key comes twice before all had their turn.
    @Test func aLimitInEveryKey() throws {
        let (learner, id, wall) = try atAWall()
        // Eight that got no faster; those before them still did.
        let count = Speeds.shared.turns(inKeys: id).count
        #expect((8...12).contains(count) && Set(Speeds.shared.turns.keys.filter { $0.hasPrefix(id + ":") }).count == count, "\(count)")
        #expect(wall.tempo == 70 && wall.place == 4 && wall.hand == 0 && wall.step == .trial)
        // On the next day the trial comes, in the key in which it stopped last.
        #expect(learner.course.wallTurn?.id == id && learner.course.hasWork(Area.keys))
        #expect(Speeds.shared.turns["\(id):\(wall.key)"]?.last?.day == learner.day - 1)
        #expect(learner.course.walled(id, wall) != nil)
    }

    /// The place has its turn on one day, the whole exercise on another, no faster than it is clean: never both on a day, or it would come in two keys.
    @Test func thePlaceAndTheWholeTakeTurns() throws {
        let (learner, id, found) = try atAWall()
        var wall = found, places: [Int] = [], wholes: [Int] = []
        wall.table = [.init(kind: .grouped)]
        wall.compared(isBetter: true, words: "in groups", learner.day)
        Speeds.shared.stop(wall, id)
        for _ in 0..<12 {
            if let due = learner.course.wallTurn, due.id == id {
                places.append(learner.day)
                var own = due.wall
                own.played(60, learner.settings.wall, learner.day)
                Speeds.shared.stop(own, id)
                #expect(learner.course.wallTurn?.id != id)
                #expect(!learner.practise(upTo: 70).contains { $0.id == id })
            } else {
                let whole = learner.practise(upTo: 70).filter { $0.id == id }
                #expect(whole.allSatisfy { $0.clean <= 59 }, "\(whole)")
                wholes += whole.map { _ in learner.day }
            }
            learner.nextDay()
        }
        #expect(places.count == 5 && zip(places.dropFirst(), places).allSatisfy { $0 - $1 == 2 }, "\(places)")
        #expect(!wholes.isEmpty && Set(wholes).isDisjoint(with: places), "\(wholes)")
    }

    /// The place was clean on two days: the whole goes on past the limit, in whichever key, and then the wall is over.
    @Test func pastTheLimit() throws {
        let (learner, id, found) = try atAWall()
        var wall = found
        wall.step = .groups
        for day in [learner.day - 3, learner.day - 1] { wall.played(81, learner.settings.wall, day) }
        #expect(wall.step == .whole)
        Speeds.shared.stop(wall, id)
        while Speeds.shared.stops[id]?.step != .past, learner.day < 40 {
            #expect(learner.practise(upTo: 100).filter { $0.id == id }.allSatisfy { $0.clean == 100 })
            learner.nextDay()
        }
        #expect(Speeds.shared.stops[id]?.step == .past)
    }

    /// Every change was tried and it still stops there: it rests. The keys go on without it, one a day.
    @Test func aRestInEveryKey() throws {
        let (learner, id, found) = try atAWall()
        var wall = found
        (wall.step, wall.since, wall.table, wall.change) = (.whole, learner.day - 1, [.init(kind: .grouped), .init(kind: .fingers)], 1)
        Speeds.shared.stop(wall, id)
        while !learner.course.rests(atWall: id) {
            try #require(learner.day < 60)
            _ = learner.practise(upTo: 70)
            learner.nextDay()
        }
        let until = try #require(Speeds.shared.records[id]?.due)
        #expect(until - learner.day > learner.settings.wall.rest - 2)
        var keys: [String] = []
        for _ in 0..<10 {
            let day = learner.practise(upTo: 70)
            #expect(!day.isEmpty && !day.contains { $0.id == id }, "\(day)")
            keys += Set(day.map(\.key))
            learner.nextDay()
        }
        #expect(Set(keys).count >= 9, "\(keys)")
        #expect(!learner.course.visits.contains { $0.day < learner.day - 2 && $0.left.contains(Syllabus.Line.legato.rawValue) })
    }

    /// Eight keys that ended at 60 because their level asks for no more say nothing of 120; eight that broke on the way there do.
    @Test(arguments: [(60, false), (120, true)]) func anEasierLevelIsNoLimit(_ goal: Int, _ isOne: Bool) {
        let speeds = Speeds.shared, id = Self.first[0]
        for day in 1...9 {
            speeds.today = { day }
            speeds.tried(id, day, at: 50, true, [], goal: goal)
            speeds.tried(id, day, at: 59, false, [(4, 0)], goal: goal)
            speeds.tried(id, day, at: 60, true, [], goal: goal)
        }
        speeds.tried(id, 9, at: 61, false, [(4, 0)], goal: 120)
        #expect((speeds.wall(inKeys: id, 9, goal: 120, Settings().wall) != nil) == isOne)
    }

    /// A trial begins where the exercise broke: each note of each hand is found again at its own time, where the left hand comes after the right one, too; in the notes of the level, with the fingers that books have for it.
    @Test(arguments: ["C", "Am"]) func theMusicOfEachLimit(_ name: String) throws {
        let learner = Learner(), key = try #require(Syllabus.keys.first { $0.name == name })
        for target in try #require(Syllabus.steps[key.rawValue]).values.joined().map(\.target) {
            for hand in 0...1 {
                let drill = target.drill, own = target.key(key)
                let music = try #require(learner.course.walled(target.id, Wall(key: own.rawValue, tempo: target.notes, place: 0, hand: hand, day: 1)), "\(target.id)")
                #expect(music.per == drill.perBeat && !music.groups.isEmpty, "\(target.id)")
                guard !music.line.moments[hand].isEmpty, !(drill.exam?.isApart == false && hand == 1) else { continue }
                let found = music.line.moments[hand].map { moment in drill.origin(at: moment.tick, hand, in: own).map { music.tick($0) } ?? -1 }
                #expect(found == music.line.moments[hand].map(\.tick), "\(target.id), hand \(hand)")
                // Books have no fingers for the inversions of seventh chords.
                let isBare = ["V7:arpeggio-inverted", "vii7:arpeggio-inverted"].contains { target.id.hasPrefix($0) }
                #expect(music.fingers[hand].contains { $0.contains(0) } == isBare, "\(target.id), hand \(hand)")
            }
        }
    }

    private func areas(_ learner: Learner) -> Set<String> { Set(learner.course.areas(new: 1).map(\.area.part)) }

    /// While the key has something left it comes alone; then the groups that the syllabus does not have. Scales, chords and arpeggios come no more by themselves.
    @Test func whatTheKeyLeavesRoomFor() {
        let learner = Learner()
        #expect(areas(learner) == [Area.keys])
        _ = learner.practise(upTo: 30, most: 3)
        #expect(areas(learner) == [Area.keys])
        _ = learner.practise(upTo: 30)
        let others = areas(learner)
        #expect(!others.isEmpty && others.isDisjoint(with: [Area.keys, "Scales", "Chords", "Arpeggios"]), "\(others)")
    }

    /// The key never runs out on short days: each of the other groups has its turn all the same, after so many days of practice, and one a day.
    @Test(arguments: [24, 5]) func theOtherGroupsComeBesideIt(_ after: Int) throws {
        var settings = Settings(); settings.plan.others = after
        let learner = Learner(settings, focus: nil)
        for day in 1...after {
            #expect(areas(learner) == [Area.keys], "day \(day)")
            _ = learner.practise(upTo: 30, most: 2)
            learner.nextDay()
        }
        let own = areas(learner)
        #expect(own.contains(Area.keys) && own.count > 1 && own.isDisjoint(with: ["Scales", "Chords", "Arpeggios"]), "\(own)")
        let other = try #require(own.subtracting([Area.keys]).sorted().first)
        learner.course.train(other)
        #expect(areas(learner) == [Area.keys])
        learner.nextDay()
        #expect(areas(learner).count > 1 && !areas(learner).contains(other), "the same again: \(areas(learner))")
    }

    // MARK: Too easy, too hard

    private func now(_ learner: Learner, _ name: String? = nil) -> (exercise: Course.Exercise, climb: Climb)? {
        guard case .climb(let own, let climb)? = name.map({ learner.course.turn(inKeys: $0, learner.settings.push) }) ?? learner.course.nextTurn(learner.settings.push) else { return nil }
        return (own, climb)
    }

    /// "If something is too easy, treat it as known and go on to the next difficulty increment; if something is too hard, fall back to the previous difficulty increment": in the same key, at once, and the harder one is back once the easier one was clean.
    @Test func upAndDownInTheKey() throws {
        let learner = Learner(), course = learner.course, first = try #require(now(learner))
        let up = course.say(.easy, of: first.exercise, first.climb.key), second = try #require(now(learner))
        #expect(second.exercise.level == "Preparatory B" && second.climb.key == first.climb.key && Syllabus.lines[second.exercise.id] == .legato)
        #expect(up.next.map(course.title)?.hasSuffix(", Preparatory B") == true && course.words(up).contains("counts as known. Next: "), "\(course.words(up))")
        let down = course.say(.hard, of: second.exercise, second.climb.key), third = try #require(now(learner))
        #expect(third.exercise.level == "Preparatory A" && third.exercise.id == first.exercise.id && third.climb.key == first.climb.key)
        #expect(course.words(down).contains("waits. Next: "), "\(course.words(down))")
        #expect(learner.play(third.exercise, third.climb, upTo: 200).clean == 100, "no faster than the easier level asks")
        #expect(course.step(.legato, Syllabus.keys[0]) == 1)
        let rest = learner.practise(upTo: 30)
        #expect(rest.map(\.id) == Array(Self.first.dropFirst()), "\(rest)")
    }

    /// From the first level of the syllabus to the last and back, press by press, none left out: each brings another exercise, never the same one faster or slower, and no tempo changes.
    @Test(arguments: ["C", "Am"]) func pressByPress(_ name: String) throws {
        let learner = Learner(), course = learner.course, speeds = "\(Speeds.shared.last) \(Speeds.shared.best)", key = try #require(Syllabus.keys.first { $0.name == name })
        // The first exercise of the key, whatever key the day has; then what stands on the page.
        let first = try #require(Syllabus.steps[key.rawValue]?[.legato]?.first)
        var own = try #require(now(learner, first.name))
        func press(_ level: Level) throws -> (from: String, to: String)? {
            guard let next = course.say(level, of: own.exercise, own.climb.key).next else { return nil }
            let came = try #require(now(learner), "\(next) does not come")
            defer { own = came }
            #expect(came.exercise.id != own.exercise.id, "\(own.exercise.id) again")
            return (own.exercise.level ?? "", came.exercise.level ?? "")
        }
        var up = [Syllabus.Level.preparatoryA.name], down: [String] = []
        while up.count < 40, let next = try press(.easy) { #expect(next.from == up.last); up.append(next.to) }
        #expect(up == Syllabus.Level.allCases.map(\.name))
        while down.count < 40, let next = try press(.hard) { down.append(next.to) }
        #expect(down == up.dropLast().reversed())
        #expect("\(Speeds.shared.last) \(Speeds.shared.best)" == speeds)
    }

    /// What was too easy is so in every key, and does not come on the days after. What was too hard waits in every key.
    @Test func inEveryKey() throws {
        let learner = Learner(), course = learner.course
        for _ in 0..<3 { let own = try #require(now(learner)); _ = course.say(.easy, of: own.exercise, own.climb.key) }
        func levels() -> Set<String> {
            var all: Set<String> = []
            for _ in 0..<8 { learner.nextDay(); all.formUnion(learner.practise(upTo: 30).filter { Syllabus.lines[$0.id] != nil }.map(\.level)) }
            return all
        }
        let easy = levels()
        #expect(!easy.isEmpty && easy.isDisjoint(with: ["Preparatory A", "Preparatory B", "Level 1"]), "\(easy.sorted())")
        learner.nextDay()
        let own = try #require(now(learner)), hard = try #require(own.exercise.level)
        _ = course.say(.hard, of: own.exercise, own.climb.key)
        let waits = try #require(Syllabus.Level.allCases.first { $0.name == hard })
        for key in Syllabus.keys { for line in Syllabus.Line.allCases where line.suits(key) {
            guard let next = now(learner, Syllabus.steps[key.rawValue]?[line]?.first?.name)?.exercise.level else { continue }
            #expect(Syllabus.Level.allCases.first { $0.name == next }! < waits, "\(line) in \(key.name): \(next)")
        } }
    }

    /// Nothing is easier than the first level: it stays at its tempo, and the message says so.
    @Test func tooHardAtTheFirstLevel() throws {
        let learner = Learner(), course = learner.course
        for _ in 0..<4 {
            let own = try #require(now(learner)), said = course.say(.hard, of: own.exercise, own.climb.key)
            #expect(own.exercise.level == "Preparatory A" && own.exercise.id == Self.first[0] && own.climb.tempo == own.climb.say(60), "\(own)")
            #expect(said.next == nil && course.words(said).contains("begins anew: nothing is easier here"), "\(course.words(said))")
        }
    }

    /// A press by mistake: the key stands as it stood.
    @Test(arguments: Level.allCases) func undone(_ level: Level) throws {
        let learner = Learner(), course = learner.course
        // From the second level there is something easier.
        if level == .hard { let first = try #require(now(learner)); _ = course.say(.easy, of: first.exercise, first.climb.key) }
        func all() -> String { "\(course.visits) \(course.held) \(course.wanted ?? "") \(Syllabus.Line.allCases.map { course.step($0, Syllabus.keys[0]) }) \(Speeds.shared.last.sorted { $0.key < $1.key })" }
        let own = try #require(now(learner)), old = all(), back = course.wayBack()
        let said = course.say(level, of: own.exercise, own.climb.key)
        #expect(all() != old)
        back()
        #expect(all() == old)
        // The app asks for what was left: that exercise stands there again, not another one of its level.
        course.wanted = said.item
        #expect(now(learner)?.exercise.id == own.exercise.id)
    }

    /// Switched off, or with exercises that are chosen by hand, Technique is as it was.
    @Test func withoutIt() {
        var off = Settings(), chosen = Settings()
        (off.leavesAreas, off.practiceWithoutAreas) = (true, ["technique.\(Area.keys)"])
        chosen.technique.chosen = true
        for (settings, name) in [(off, "off"), (chosen, "chosen")] {
            let course = Learner(settings, focus: nil).course
            #expect(!course.hasWork(Area.keys) && !course.areas(new: 9).contains { $0.area.part == Area.keys }, "\(name)")
            guard case .climb(let own, _)? = course.nextTurn(settings.push) else { Issue.record("nothing comes: \(name)"); continue }
            #expect(Syllabus.lines[own.id] == nil, "\(own.id)")
        }
        #expect(!Learner(chosen).course.parts.contains(Area.keys) && Learner(off).course.parts.contains(Area.keys))
    }

    /// In a day of Automatic practice technique is every third session while the key has something left, and not more often.
    @Test func everyThirdSession() throws {
        let learner = Learner(focus: nil), settings = learner.settings, turns = Turns(isKept: false)
        var courses = Dictionary(uniqueKeysWithValues: [Subject.theory, .rhythm, .byEar].map { ($0, Course($0, settings, scratch.appending(path: UUID().uuidString))) })
        // All of it was begun on another day: there is always something else to do.
        for course in courses.values {
            course.today = { 0 }
            course.parts.forEach(course.train)
            course.today = { 1 }
        }
        courses[.technique] = learner.course
        var fields: [Field] = [], parts: [String?] = []
        for _ in 0..<12 {
            let next = try #require(Rota(courses: courses, all: courses, turns: turns, settings: settings, without: []).next())
            fields.append(Field(next.area)); parts.append(next.subject == .technique ? next.part : nil)
            turns.begin(fields.last!, Rota.line(next), next.area.id, isNew: true, 1)
            turns.spend(300, fields.last!, 1)
            if next.subject == .technique, next.part == Area.keys { learner.course.focus(on: Area.keys); _ = learner.work(upTo: 30); learner.course.focus(on: nil) } else { courses[next.subject]!.train(next.part ?? "") }
        }
        #expect(fields.indices.filter { fields[$0] == .technique }.prefix(4) == [0, 3, 6, 9], "\(fields)")
        #expect(parts.compactMap { $0 }.prefix(4) == [Area.keys, Area.keys, Area.keys, Area.keys], "\(parts)")
    }

    // MARK: What the pages say

    @Test func itsWords() {
        let learner = Learner()
        #expect(learner.course.keyWords == "C major: 4 exercises")
        #expect(learner.course.newest == "C major legato pentascale")
        #expect(learner.course.atWork.isEmpty)
        _ = learner.practise(upTo: 50, most: 3)
        #expect(learner.course.keyWords == "C major: 1 exercise left")
        #expect(learner.course.atWork.map(\.name).prefix(2) == ["C major legato pentascale", "C major staccato pentascale"] && learner.course.atWork[0].share == 0.4, "\(learner.course.atWork)")
        _ = learner.practise(upTo: 50)
        #expect(learner.course.keyWords == nil)
    }

    /// Each name belongs to one line, or a turn would be put away in another one.
    @Test func eachNameHasItsLine() {
        for (key, lines) in Syllabus.steps { for (line, steps) in lines { for step in steps { #expect(Syllabus.lines[step.target.id] == line, "\(step.item) in \(key)") } } }
    }
}
