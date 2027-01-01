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

    /// Lead sheets, Improvisation and Transposition, whose tempo follows what is right: after a hundred right ones it is 120.
    @Test(arguments: [Subject.leads, .solo, .transposing]) func whatFollowsTheResult(_ subject: Subject) {
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), item = course.path[0]
        for day in 1...100 { course.today = { day }; course.played(harmony: item, share: 1) }
        let name = subject == .leads ? Leads.group(item) : subject == .solo ? Harmony.group(item) : item
        #expect(course.tempo(harmony: name) <= 120 && course.tempo(harmony: name) > 100, "\(course.tempo(harmony: name))")
    }
}
