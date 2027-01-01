import Foundation
import Observation

/// What the app says without being asked: that it is time for a break, or that something is due. It never comes in the middle of something, but at
/// the next place where an exercise is counted off or a question begins, and there one at a time.
@MainActor @Observable
final class Notices {
    static let shared = Notices()

    /// `button`: what else can be done with it than to take it away.
    struct Notice: Identifiable {
        let id: String, text: String
        var icon = "bell", button: String?, action: () -> Void = {}

        /// What a pop-up offers, each with the pedal or the key that does the same.
        struct Choice: Equatable { let name: String, act: Act }
        var choices: [Choice] { button.map { [Choice(name: "Not now", act: .away), Choice(name: $0, act: .accept)] } ?? [Choice(name: "Go on", act: .away)] }
    }

    private(set) var open: Notice?
    /// It is a pop-up: the work waits until it is taken away.
    private(set) var holds = false
    /// The training that is open sets them: how a notice stands, after how many minutes of practice a break is suggested between two of its exercises,
    /// 0 for never, and whether it runs.
    @ObservationIgnored var settings = Settings()
    @ObservationIgnored var breakAfter = 0
    @ObservationIgnored var isAtWork = false
    @ObservationIgnored private var waiting: [Notice] = []
    /// One that held the work was just taken away: the next has its turn at the next place, not at this one.
    @ObservationIgnored private var hasHeld = false
    /// Seconds of practice since the last break or the last word of one, and when the last of them was.
    @ObservationIgnored private(set) var practised = 0.0
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var task: Task<Void, Never>?

    /// So much was practised, in whichever training.
    func practised(_ seconds: Double, now: Date) {
        rested(now)
        (practised, last) = (practised + seconds, now)
    }

    /// Who was away for a while has had a break.
    private func rested(_ now: Date) { if let last, now.timeIntervalSince(last) >= Double(60 * settings.breakLength) { practised = 0 } }

    /// Comes at the next place for it. One that waits already takes the new words.
    func add(_ notice: Notice) {
        if let index = waiting.firstIndex(where: { $0.id == notice.id }) { waiting[index] = notice } else { waiting.append(notice) }
    }

    /// Here an exercise is counted off next, or a question comes: every engine says so. `true`: the work waits first.
    @discardableResult func gap(breakAfter minutes: Int? = nil, now: Date = .now) -> Bool {
        if hasHeld {
            hasHeld = false
            return false
        }
        rested(now)
        let minutes = minutes ?? breakAfter
        if minutes > 0, practised >= Double(60 * minutes) {
            waiting.removeAll { $0.id == "break" }
            waiting.insert(Notice(id: "break", text: "\(spoken(practised)) of practice: time for a short break", icon: "cup.and.saucer"), at: 0)
            practised = 0
        }
        guard open == nil, !waiting.isEmpty else { return holds }
        let next = waiting.removeFirst()
        (open, holds) = (next, settings.noticeHolds)
        log.notice("notice \(next.id, privacy: .public)\(self.holds ? ", waits" : "", privacy: .public): \(next.text, privacy: .public)")
        guard !holds else { return true }
        task = Task {
            try? await Clock.wait(Double(settings.noticeSeconds))
            guard !Task.isCancelled else { return }
            dismiss()
        }
        return false
    }

    /// Says it at once, above what goes on: what the player has just done, and how to take it back. It holds nothing, also where all others do.
    func tell(_ notice: Notice) {
        task?.cancel()
        if let open, holds { waiting.insert(open, at: 0) }
        (open, holds) = (notice, false)
        log.notice("notice \(notice.id, privacy: .public): \(notice.text, privacy: .public)")
        task = Task {
            guard (try? await Task.sleep(for: .seconds(max(5, settings.noticeSeconds)))) != nil, !Task.isCancelled else { return }
            dismiss()
        }
    }

    /// Drawn upwards, so far as the finger would go, it is thrown away.
    func drawn(_ height: Double) { if height < -30 { dismiss() } }

    func dismiss() {
        guard let open else { return }
        log.notice("notice \(open.id, privacy: .public) goes")
        task?.cancel()
        (self.open, holds, hasHeld) = (nil, false, holds)
    }

    /// Its button.
    func accept() {
        let action = open?.action
        dismiss()
        action?()
    }

    /// What a pedal or a key does with it. `isUsed`: that was all of its use, or it is no note; `rest`: what the page below may still do with the same press.
    func act(_ acts: [Act]) -> (isUsed: Bool, rest: [Act]) {
        guard let open else { return (false, acts) }
        if holds {
            if acts.contains(.accept), open.button != nil { accept() } else if acts.contains(.accept) || acts.contains(.away) { dismiss() }
            return (true, [])
        }
        // The right pedal may belong to the music that is played or begins.
        if !isAtWork, acts.contains(.accept), open.button != nil {
            accept()
            return (true, [])
        }
        guard acts.contains(.away) else { return (false, acts) }
        dismiss()
        // While the music is played the same press does not pause, and a key that is a button elsewhere is a note, too. On a page that waits for the pedal the same press begins it.
        return isAtWork ? acts.contains(.pause) ? (true, []) : (false, acts) : (true, acts.filter { !$0.isButton })
    }

    /// A key came down: one that does not wait is in nobody's way.
    func played() { if !holds { dismiss() } }
}
