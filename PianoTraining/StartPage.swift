import Foundation

// The page before the work of a training (SetUpPage.swift): whether something can be played, what is said above the button, and how the work is opened.

/// What the choice on a start page comes to.
struct StartState: Equatable {
    /// Nothing is chosen, or there is nothing to do.
    var isEmpty = false
    /// What had its turn today, said above the button; it can be played all the same.
    var note: String?

    /// Of so many that are chosen `resting` are put away until tomorrow; `isEmpty`: nothing else is left.
    init(isEmpty: Bool, resting: Int = 0) {
        self.isEmpty = isEmpty
        note = resting == 0 ? nil : isEmpty ? "Everything rests until tomorrow." : "\(resting) rest\(resting == 1 ? "s" : "") until tomorrow"
    }
}

@MainActor extension Settings {
    var soloStart: StartState { .init(isEmpty: !autoSolo && solo.list.isEmpty) }

    var spareStart: StartState { .init(isEmpty: spare.keys.isEmpty || spare.reading.chosen?.isEmpty == true) }

    var harmonyStart: StartState {
        if autoHarmony { return .init(isEmpty: false) }
        // In free tempo nothing gets faster, and nothing rests.
        if harmony.waits { return .init(isEmpty: harmony.works.isEmpty) }
        let works = harmony.works, resting = works.filter { $0.climb(harmony.tempo, push) == nil }.count
        return .init(isEmpty: resting == works.count, resting: resting)
    }

    /// By itself, too, only the chosen tunes come.
    func leadsStart(_ book: LeadBook = .shared) -> StartState {
        .init(isEmpty: autoLeads ? book.takes(leads, whole: leads.whole && leads.chosen).isEmpty || leads.items.isEmpty
            : leads.keys.isEmpty || !leads.plays.contains { !book.takes(leads, $0.way, $0.style, whole: leads.isWhole($0.way, automatic: false)).isEmpty })
    }

    var fingersStart: StartState { .init(isEmpty: !autoFingers && fingering.stages.isEmpty) }

    var othersStart: StartState { .init(isEmpty: autoOthers ? others.path.isEmpty : !others.has(others.step, others.stage)) }

    var rhythmStart: StartState {
        if autoRhythm { return .init(isEmpty: false) }
        // What is heard comes new each time: nothing of it rests.
        let own = rhythm, works = own.kind == .echo ? [] : own.works, resting = works.filter { $0.climb(own.tempo, push) == nil }.count
        let lacksRhythm = own.kind != .against && own.skills.isEmpty, lacksKeys = own.on != .tap && own.keys.isEmpty
        let isDone = own.on == .pieces ? own.inPieces.there.isEmpty : own.kind != .echo && resting == works.count
        return .init(isEmpty: lacksRhythm || lacksKeys || isDone, resting: resting)
    }

    /// By itself, too, it may rest: of a few that are chosen each may have had its turn. In free tempo nothing gets faster, and nothing rests.
    func techniqueStart(_ course: Course) -> StartState {
        if autoTechnique { return !course.awaitsPlacement && course.isResting ? .init(isEmpty: true, resting: 1) : .init(isEmpty: false) }
        // Of real pieces another one comes each time.
        if technique.inPieces { return .init(isEmpty: !technique.groups.contains { Figures.name($0) != nil }) }
        if technique.isFree { return .init(isEmpty: technique.list.isEmpty) }
        let all = technique.exercises, resting = all.filter { $0.climb(technique, push) == nil }.count
        return .init(isEmpty: resting == all.count, resting: resting)
    }

    /// Of the exercises that are chosen by hand, at which tempo they were clean: the three fastest, and how many more there are.
    var fastest: String? {
        guard !autoTechnique else { return nil }
        let best = technique.exercises.flatMap { own in own.keys.compactMap { key in Speeds.shared.best["\(own.id):\(key.rawValue)"].map { (name: own.drill.title(in: key), tempo: $0.tempo) } } }.sorted { $0.tempo > $1.tempo }
        return best.isEmpty ? nil : best.prefix(3).map { "\($0.name) \($0.tempo)" }.joined(separator: " · ") + (best.count > 3 ? " · and \(best.count - 3) more" : "")
    }
}

@MainActor struct StartPage {
    let course: Course, settings: Settings, statistics: Statistics
    var isEmpty = false

    /// The list of errors stands there once there is something to list.
    var hasErrors: Bool { !statistics.allTime(course.subject).isEmpty }
    /// What waits for another keyboard.
    var lacks: String? { !course.lacksKeys ? nil : settings.room.isPart ? "Waits for more keys: only \(settings.room.name) are set for the keyboard in use" : "Waits for a keyboard with more keys: the one in use has \(settings.keyCount)" }
    var isOff: Bool { isEmpty || course.lacksKeys }
    /// The page of progress has the levels of Sight reading.
    var levels: Course? { course.subject == .keys ? course : nil }
}

/// What a start page has opened: the work, or a sheet above itself.
struct StartOpens: Equatable {
    var showsProgress = false, showsSettings = false
    var isBegun = false
    private var byPedal = false
    /// What rests is played all the same.
    private(set) var anyway = false

    mutating func start(byPedal: Bool) { (self.byPedal, anyway, isBegun) = (byPedal, false, true) }
    mutating func playAnyway() { (byPedal, anyway, isBegun) = (false, true, true) }

    /// Under another page the pedal does not start it.
    func isCovered(_ byAnother: Bool) -> Bool { byAnother || showsProgress || showsSettings }
    /// The work stands ready until the pedal is pressed; the one that has opened it counts.
    func waits(_ settings: Settings) -> Bool { settings.waitForPedal && !byPedal }
}
