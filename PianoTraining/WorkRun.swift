import Foundation
import Observation

/// When the work of a training runs, is held and goes on: what the pedal and the button, the keyboard, another page, a message and a change of the settings do to it, and which time counts.
/// `WorkPage` shows it and tells it what comes; nothing of this is decided in the page.
@MainActor @Observable
final class WorkRun {
    /// What stands around it at this moment, as the page knows it.
    struct Around {
        let engine: any Engine
        var settings: Settings
        /// Whose minutes it counts for.
        let home: Subject
        let statistics: Statistics
        /// The session that this is a part of.
        var practice: Practice?
        var hasKeyboard = true
        /// The app is in front.
        var isActive = true
        /// Another page stands above this one.
        var isCovered = false
        /// Nothing is chosen for it.
        var isEmpty = false
        /// What is over can begin again: a piece by itself.
        var repeats = false
        /// Begins, or goes on where it was paused; with `true` it only stands ready.
        let start: (Bool) -> Void
    }

    /// What stands at the lower end of the page while the work waits.
    enum Sign: Equatable {
        /// How to start and how to pause. `sparesRight`: the right pedal is played with there, so that it cannot pause. `hearsAgain`: it plays once more what is looked for.
        case start(sparesRight: Bool, hearsAgain: Bool)
        /// The panel for the player's own verdict.
        case verdict
    }

    /// The button beside the settings.
    enum Button: String { case begin = "Begin", pause = "Pause", goOn = "Continue", again = "Again" }

    /// Switched by the pedal and the button. What stands above the page only holds the work.
    private(set) var isOn: Bool
    /// The explanations, or the settings, stand above the page.
    var isGuided = false
    var isSet = false
    /// It stands ready, it was played, and it runs now.
    private(set) var isReady = false
    private(set) var began = false
    private(set) var running = false
    @ObservationIgnored private let notices = Notices.shared

    init(waiting: Bool) { isOn = !waiting }

    /// Without the keyboard only what is answered by a tap goes on, and in Automatic practice nothing.
    func lacksKeys(_ now: Around) -> Bool { !now.hasKeyboard && (now.practice != nil || !now.engine.hasTapped(now.settings)) }
    func isAway(_ now: Around) -> Bool { lacksKeys(now) || !now.isActive }
    /// Something stands above the page.
    func isAbove(_ now: Around) -> Bool { now.isCovered || isGuided || isSet }
    func runs(_ now: Around) -> Bool { isOn && !isAway(now) && !isAbove(now) && !now.isEmpty && !notices.holds }
    func isOver(_ now: Around) -> Bool { isReady && now.engine.isAtEnd }
    func canStart(_ now: Around) -> Bool { !isAway(now) && !now.isEmpty && (!isOver(now) || now.repeats) }

    func sign(_ now: Around) -> Sign? {
        if isOn { return now.engine.verdict.isOpen && !lacksKeys(now) ? .verdict : nil }
        return canStart(now) ? .start(sparesRight: now.engine.usesRightPedal, hearsAgain: now.engine.willAskAgain ?? (now.engine.course.subject == .byEar && now.settings.byEar.isFree)) : nil
    }

    func button(_ now: Around) -> Button { isOver(now) && now.repeats ? .again : isOn ? .pause : began ? .goOn : .begin }

    func toggle(_ now: Around) {
        guard canStart(now), !isAbove(now) else { return }
        isOn.toggle()
    }

    /// What was chosen in a break begins, unless the pedal is waited for.
    func goOn(_ now: Around) { if running { now.start(false) } else if !isOn, !now.settings.waitForPedal { toggle(now) } }

    /// What a pedal or a key of the piano does that stands for an act; `false`: it has no use here. `pressed`: its number.
    func act(_ act: Act, pressed: Int?, _ now: Around) -> Bool {
        let engine = now.engine
        // While the player's verdict is asked for nothing pauses.
        if running, engine.verdict.isOpen { return engine.verdict.act(act) || act == .pause }
        if running, engine.act(act) { return true }
        guard [.done, .again, .pause, .start].contains(act) else { return false }
        // While it is played with, the right pedal says nothing.
        if isOn, pressed == 64, engine.usesRightPedal { return true }
        switch act {
        // In free tempo, once a key was struck.
        case .done where running && engine.asksDone && !engine.awaitsNotes: engine.done()
        case .again where running && engine.asksAgain: engine.replay()
        case .pause where isOn, .start where !isOn: toggle(now)
        default: return false
        }
        return true
    }
    /// The first of them that has a use here.
    func act(_ acts: [Act], pressed: Int?, _ now: Around) -> Bool { acts.contains { act($0, pressed: pressed, now) } }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int, _ now: Around) {
        if down, running, now.engine.verdict.isOpen, now.engine.verdict.key(note) { return }
        if down { now.statistics.notes.strike(note, velocity) }
        now.engine.key(note, down, at: time, velocity: velocity)
        if running, !now.engine.verdict.isOpen { practised(now) }
    }

    /// "Too easy" or "Too hard" in the panel for the player's verdict. Where the next movement of a piece stands ready then, it begins.
    func leave(_ level: Level, _ now: Around) {
        now.engine.skip(level)
        if (now.engine as? SightReader)?.phase == .ready { now.start(false) }
    }

    /// What the page goes by when it asks for `look`.
    struct Seen: Equatable { let runs, isAway, isEmpty, hasKeyboard, isOver, isBetween, isAbove, isVerdictOpen: Bool, settings: Settings }
    func seen(_ now: Around) -> Seen {
        Seen(runs: runs(now), isAway: isAway(now), isEmpty: now.isEmpty, hasKeyboard: now.hasKeyboard, isOver: isOver(now), isBetween: now.engine.isBetween, isAbove: isAbove(now), isVerdictOpen: now.engine.verdict.isOpen, settings: now.settings)
    }
    @ObservationIgnored private var last: Seen?

    /// The page was made anew: whatever is another than at the last look has its effect. `false`: nothing is.
    @discardableResult func look(_ now: Around) -> Bool {
        let seen = seen(now), old = last
        guard seen != old else { return false }
        last = seen
        guard let old else {
            update(now)
            return true
        }
        if [seen.runs, seen.isAway, seen.isEmpty, seen.hasKeyboard] != [old.runs, old.isAway, old.isEmpty, old.hasKeyboard] { update(now) }
        // It came to its end, or a part of it did: it waits until it is told to go on.
        if seen.isOver && !old.isOver || seen.isBetween && !old.isBetween { isOn = false }
        if seen.settings != old.settings { tell(now) }
        // While a page stands above, the settings may still be changing, and back again.
        if !seen.isAbove, seen.settings != old.settings || old.isAbove { adopt(now) }
        if seen.isVerdictOpen != old.isVerdictOpen { verdictTurned(now) }
        return true
    }

    private func update(_ now: Around) {
        let engine = now.engine
        // The hands are at the piano again when the pedal says so.
        if isAway(now), isReady, now.settings.waitForPedal { isOn = false }
        let ran = running
        running = runs(now)
        engine.isTapped = !now.hasKeyboard && now.practice == nil
        notices.isAtWork = running
        if engine.verdict.isOpen {
            running ? engine.verdict.resume() : engine.verdict.hold()
            if !running { rest(now) }
            return
        }
        if running || !isReady && !isAway(now) && !now.isEmpty {
            (isReady, began) = (true, began || running)
            engine.adopt(now.settings)
            now.start(!running)
            // There is nothing to play.
            if engine.isAtEnd { now.practice?.finish(share: nil, isEmpty: true) }
        } else if now.isEmpty, isReady, !isAway(now) {
            // Nothing is chosen any more: the question that stood open goes.
            now.start(false)
            engine.hold()
        } else if ran {
            log.notice("work on \(engine.course.subject.rawValue, privacy: .public) is held\(isAway(now) ? ": keyboard or app away" : isOn ? ": another page" : "", privacy: .public)")
            engine.hold()
        }
        if running {
            log.notice("work on \(engine.course.subject.rawValue, privacy: .public) runs")
            return practised(now)
        }
        rest(now)
    }

    /// The player's verdict stays open as long as its question does; where another one comes in a pause, that waits.
    private func adopt(_ now: Around) {
        let wasOpen = now.engine.verdict.isOpen, wasOut = now.engine.isOut
        now.engine.adopt(now.settings)
        if wasOpen, !now.engine.verdict.isOpen, !running { now.engine.hold() }
        if wasOut, running { now.start(false) }
    }

    /// The time of the exercise ends where the player's verdict begins.
    private func verdictTurned(_ now: Around) {
        if now.engine.verdict.isOpen {
            rest(now)
            // An answer in words is given without a key: a message does not take the pedals from the panel.
            notices.played()
        } else if running { practised(now) }
    }

    /// Once a second while it runs.
    func second(_ now: Around) { if now.engine.isAttended, !now.engine.verdict.isOpen { practised(now) } }

    func close(_ now: Around) {
        now.engine.verdict.drop()
        now.engine.stop()
        rest(now)
        notices.isAtWork = false
    }

    /// What a notice goes by while this page is open. In Automatic practice a break comes only between two areas.
    func tell(_ now: Around) { (notices.settings, notices.breakAfter) = (now.settings, now.practice == nil ? now.settings.otherBreak : 0) }

    private func practised(_ now: Around) { if let practice = now.practice { practice.practise() } else { now.statistics.practise(now.home) } }
    private func rest(_ now: Around) { if let practice = now.practice { practice.rest() } else { now.statistics.rest() } }
}
