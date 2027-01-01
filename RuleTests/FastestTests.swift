import Foundation
import Testing

/// "unless something is a real piece of music with a real tempo over 120, things should stop after 120."
@MainActor struct FastestTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false) }

    /// The beats a minute of each clean round until it rests.
    private func climbed(_ first: Climb, seconds: Double = 0) -> [Int] {
        var climb = first, out: [Int] = []
        while !climb.isOver, out.count < 200 {
            if case .free = climb.round { _ = climb.count(.free, Push()); continue }
            out.append(climb.say(climb.tempo))
            _ = climb.count(.clean, Push())
        }
        return out
    }

    /// However fast it was on the day before, and however many notes a beat has: 120 is the last one, and it is done there.
    @Test(arguments: [(1.0, nil as Int?), (1, 100), (1, 118), (1, 119), (1, 120), (1, 170), (2, 200), (4, 300), (4, 480), (1.5, 100)]) func itStopsAt120(_ per: Double, _ before: Int?) {
        let climb = Climb(day: 1, start: Int(60 * per), before: before, per: per, reads: false, Push()), all = climbed(climb)
        #expect(all.last == 120 && all == all.sorted() && Set(all).count == all.count, "\(all)")
    }

    /// The goal is lower: it ends there. A real piece at 160, and a tempo of 200 that was set by hand, go on to these.
    @Test(arguments: [(90, Climb.fastest, 90), (160, Climb.fastest, 120), (160, Climb.unlimited, 160), (200, 200, 200)]) func theGoal(_ most: Int, _ limit: Int, _ last: Int) {
        #expect(climbed(Climb(day: 1, start: 60, most: most, limit: limit, reads: false, Push())).last == last)
    }

    /// One that the version before began today, without an end, ends at 120 as well.
    @Test func begunByTheVersionBefore() throws {
        let old = #"{"day":1,"key":0,"most":400,"first":60,"per":1,"tempo":114,"frees":0,"played":0,"ends":false,"clean":[98,106],"failures":0,"slips":[],"slipsMost":6,"seconds":60,"isOver":false}"#
        #expect(climbed(try JSONDecoder().decode(Climb.self, from: Data(old.utf8))) == [114, 120])
    }

    /// No pattern of Scales and exercises, in no way of playing it, at no speed on the way to its goal, has a beat faster than 120; and at 120 it can be done.
    @Test func eachPattern() {
        let course = Course(.technique, Settings(), scratch.appending(path: UUID().uuidString)), groups = Set(course.path.compactMap { Drill.split($0)?.group })
        #expect(groups.count > 50)
        var wrong: [String] = []
        for group in groups {
            let own = course.peer(group)!
            for value in own.values where course.end(own, value) > 120 * Drill(group, speed: 0, value: value, hand: nil, variation: nil).figure { wrong.append("\(group) with \(value) notes to a beat") }
            for variation in Drill.variations(group) {
                let goal = course.goal(group, variation)
                for speed in Array(stride(from: 20, to: goal, by: 10)) + [goal] where speed > 120 * Drill(group, speed: Double(speed), hand: nil, variation: variation).figure { wrong.append("\(group) \(variation) at \(speed) of \(goal)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(5))")
    }

    /// Day after day without a mistake: a scale goes from eighths to sixteenths, never faster than 120, and is done.
    @Test func aScaleOverTheDays() throws {
        let course = Course(.technique, Settings(), scratch.appending(path: UUID().uuidString)), goal = course.goal("major:run")
        var fastest = 0, last = 0
        for day in 1...12 {
            Speeds.shared.today = { day }; course.today = { day }
            guard var climb = Speeds.shared.climb("major:run", [7], start: 60, most: goal, per: Double(Drill("major:run", speed: Double(max(last, 60)), hand: nil, variation: nil).figure), reads: false, course.settings.push) else { break }
            climb.per = Double(course.drill(.init(id: "major:run", group: "major:run", keys: [7], goal: goal), climb).figure)
            while !climb.isOver { fastest = max(fastest, climb.say(climb.tempo)); _ = climb.count(climb.round == .graded(climb.tempo) ? .clean : .free, course.settings.push) }
            last = climb.fastest ?? 0
            _ = Speeds.shared.keep(climb, of: "major:run", clean: last)
        }
        #expect(fastest == 120 && last == goal && goal == 480, "\(fastest) beats, \(last) of \(goal) notes")
    }

    /// What gets faster by itself ("Accelerando" and the like): the fastest beat in it counts, not the one with which it begins. In real pieces it is as fast as the piece.
    /// As they come at first, and with "An accelerando" set to twice the tempo.
    @Test(arguments: [(140, 160), (200, 200)]) func rhythmsThatGetFaster(_ short: Int, _ long: Int) throws {
        var settings = Settings()
        (settings.rhythm.bending.fastShort, settings.rhythm.bending.fastLong) = (short, long)
        let course = Course(.rhythm, settings, scratch.appending(path: UUID().uuidString))
        var faster: Set<String> = [], wrong: [String] = []
        for item in course.path {
            guard let own = Rhythm.split(item), let skill = own.skill, own.way != Rhythm.piece else { continue }
            // Right a hundred times, in a check-up too, where no climb ends it.
            for _ in 0..<100 { course.played(rhythm: item, share: 1, staves: [1, 1], alone: false, climb: nil) }
            for tempo in [Double(course.goal(rhythm: item)), course.tempo(rhythm: item)] {
                for seed in 0..<60 {
                    let bends = Rhythm.exercise(skill, with: [], in: skill.metres, bars: 4, .right, on: .tap, key: MusicKey(rawValue: 7), tempo: tempo, seed: seed, bending: settings.rhythm.bending).bends, top = bends.map { max($0.from, $0.to) }.max() ?? 1
                    if top > 1 { faster.insert(skill.id) }
                    if tempo * top > 120 { wrong.append("\(item) at \(tempo), up to \((tempo * top).rounded())") }
                }
            }
        }
        #expect(faster == ["faster", "waves", "alone"])
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(5))")
    }

    /// A piece by itself that gets faster: up to 120, a faster one up to its own tempo, and one that was begun faster by hand no further than that.
    @Test(arguments: [(80, 80, 120), (150, 100, 150), (80, 140, 140)]) func aPieceByItself(_ real: Int, _ start: Int, _ last: Int) throws {
        var music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4")])
        music.tempo = real
        let work = Work(id: Pieces.newID(), sheet: music, source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<2, tempo: start, pushes: true))
        own.hand.go(Clock.now + 900) { own.reader.phase == .stopped }
        let all = own.reader.passages.filter { !$0.isPractice }.map(\.tempo)
        #expect(all.first == start && all.max() == last && own.reader.accuracy == 1, "\(all)")
    }

    /// In Automatic practice a passage ends at the tempo of its piece, however fast; an exercise that was made is no piece.
    @Test(arguments: [(160, false, 160), (90, false, 90), (160, true, 120)]) func aPassage(_ tempo: Int, _ isExercise: Bool, _ goal: Int) throws {
        var music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")])
        music.tempo = tempo
        var work = Work(id: Pieces.newID(), sheet: music, source: .hand, isExercise: isExercise)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
        Pieces.shared.save(work)
        let course = Course(.passages, Settings(), scratch.appending(path: UUID().uuidString)), exercise = try #require(course.exercises(in: work.id + "/1").first)
        #expect(exercise.goal == goal)
        let climb = try #require(Speeds.shared.climb(exercise.id, exercise.keys, start: 60, most: exercise.goal, limit: isExercise ? Climb.fastest : Climb.unlimited, reads: false, course.settings.push))
        #expect(climbed(climb).last == goal)
    }

    /// An exercise that was made and gets faster within itself, from 100 to twice that: its fastest place counts. A piece goes on as it is written.
    @Test(arguments: [(true, 60), (false, 100)]) func anExerciseThatGetsFaster(_ isExercise: Bool, _ goal: Int) throws {
        var music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")])
        music.tempo = 100
        music.bars[1].signs = [.init(name: "tempo", number: 200, staff: 0, tick: 0, text: "Faster")]
        try #require(music.speed(at: 1) == 200)
        var work = Work(id: Pieces.newID(), sheet: music, source: .hand, isExercise: isExercise)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
        Pieces.shared.save(work)
        let course = Course(.passages, Settings(), scratch.appending(path: UUID().uuidString))
        #expect(try #require(course.exercises(in: work.id + "/1").first).goal == goal)
    }

    /// Lead sheets, Improvisation and Transposition, whose tempo follows what is right: after a hundred right ones it is 120.
    @Test(arguments: [Subject.leads, .solo, .transposing]) func whatFollowsTheResult(_ subject: Subject) {
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), item = course.path[0]
        for day in 1...100 { course.today = { day }; course.played(harmony: item, share: 1) }
        let name = subject == .leads ? Leads.group(item) : subject == .solo ? Harmony.group(item) : item
        #expect(course.tempo(harmony: name) <= 120 && course.tempo(harmony: name) > 100, "\(course.tempo(harmony: name))")
    }
}
