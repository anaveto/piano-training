import Foundation

/// Somebody who plays Technique day after day, each exercise to its end, clean up to so many beats a minute.
@MainActor final class Learner {
    /// `value`: notes to a beat; the tempos in beats a minute.
    struct Done: Equatable { let key: String, id: String, level: String, value: Double, first: Int, clean: Int }
    let course: Course, settings: Settings
    private(set) var day: Int
    /// The exercises after which a real piece came.
    private(set) var pieces: [String] = []
    /// An exercise whose turns are kept with the place at which they break: a note of the right hand.
    var breaks: (id: String, note: Int)?

    init(_ settings: Settings = Settings(), in home: URL = scratch.appending(path: UUID().uuidString), day: Int = 1, focus: String? = Area.keys) {
        (self.settings, self.day) = (settings, day)
        course = Course(.technique, settings, home)
        course.hasOneKey = true
        course.focus(on: focus)
        nextDay(to: day)
    }

    func nextDay(to day: Int) {
        self.day = day
        course.today = { day }; Speeds.shared.today = { day }
    }
    func nextDay() { nextDay(to: day + 1) }

    /// So many rounds of what comes next, or all of it. Nothing where nothing comes.
    @discardableResult func work(upTo able: Int, rounds: Int = 1000) -> Done? {
        guard case .climb(let own, let climb)? = course.nextTurn(settings.push) else { return nil }
        return play(own, climb, upTo: able, rounds: rounds)
    }
    /// The same of an exercise that came already.
    @discardableResult func play(_ own: Course.Exercise, _ next: Climb, upTo able: Int, rounds: Int = 1000) -> Done {
        var climb = next, count = 0
        let first = climb.say(climb.tempo)
        while !climb.isOver, count < rounds {
            count += 1
            var turn = Climb.Turn.free, tempo = 0
            if case .graded(let asked) = climb.round {
                (turn, tempo) = (climb.say(asked) <= able ? .clean : .mistake, asked)
                if let breaks, breaks.id == own.id { Speeds.shared.tried(own.id, climb.key, at: asked, turn == .clean, turn == .clean ? [] : [(breaks.note, 0)], goal: own.goal) }
            }
            _ = climb.count(turn, settings.push)
            _ = Speeds.shared.keep(climb, of: own.id, clean: turn == .clean ? tempo : nil)
        }
        if climb.isOver { course.climbed(own, climb) }
        while let group = course.takePiece() {
            pieces.append(group)
            course.played(piece: group, share: 0.9)
        }
        return Done(key: MusicKey(rawValue: climb.key).name, id: own.id, level: own.level ?? "", value: climb.per, first: first, clean: climb.say(climb.fastest ?? 0))
    }
    /// All of a day, or so many.
    func practise(upTo able: Int, most: Int = 50) -> [Done] {
        var out: [Done] = []
        while out.count < most, let own = work(upTo: able) { out.append(own) }
        return out
    }
}
