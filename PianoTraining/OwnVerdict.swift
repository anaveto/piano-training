import Foundation
import Observation

/// The player says how it went before the app does: right or wrong, and where. Only then the page shows the app's own verdict, by which everything goes
/// on. Each engine has one; what stands on the page for it (`VerdictPanel`) is the same for all.
@MainActor @Observable
final class OwnVerdict {
    /// `asked`: right or wrong? `marking`: the mistakes are pointed out. `told`: the app's verdict stands beside the player's.
    enum Stage { case asked, marking, told }

    /// Where a mistake is: the number of a note, or none for a key too many; its moment and its staff.
    struct Place: Hashable { var note: Int?, tick = 0, staff = 0 }

    /// What the app has found.
    struct Judged {
        let isCorrect: Bool, mistakes: [Place]
        /// Something is to be read although it was correct: a yellow note.
        var hasMore = false
        /// The beat and the bar of a moment, by their numbers.
        var part: (Int) -> (beat: Int, bar: Int) = { ($0, $0) }
    }

    /// What an engine asks for. `places`: where on the page a key of the piano is written, in order; nothing to mark where one note was all.
    struct Asked {
        var marks = true
        /// Nothing tells where the answer ends: a key that comes before the player has said anything still belongs to it.
        var goesOn = false
        let places: (_ key: Int) -> [Place]
        /// From here on the page shows the app's verdict.
        let judge: () -> Judged
        let goOn: () -> Void
    }

    private(set) var stage: Stage?
    /// What the player says.
    private(set) var isCorrect: Bool?
    private(set) var marks: Set<Place> = []
    private(set) var judged: Judged?
    /// The two verdicts in words; they stay until the next question.
    private(set) var said: String?
    var isOpen: Bool { stage != nil }
    /// The app's verdict is not known to the player yet.
    var isAsking: Bool { stage == .asked || stage == .marking }

    /// How often the player's verdict was the same as the app's, by training.
    struct Tally: Codable { var asked = 0, agreed = 0 }
    static func tally(_ subject: Subject) -> Tally { tallies[subject.rawValue] ?? Tally() }
    private static var tallies: [String: Tally] { Kept.defaults([String: Tally].self, "ownVerdicts") ?? [:] }

    /// Where both say correct and there is nothing more to read, it goes on after so many seconds.
    static let glance = 2.0
    @ObservationIgnored private var asked: Asked?
    @ObservationIgnored private var near = Nearness.beat
    @ObservationIgnored private var subject = Subject.keys
    /// The key that made the last mark: the same key once more moves it on.
    @ObservationIgnored private var last: (key: Int, place: Place)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored var note: (NoteLog.OwnVerdict) -> Void = { _ in }

    func ask(_ subject: Subject, _ settings: Settings, _ asked: Asked) {
        drop()
        (self.asked, self.subject, near, said) = (asked, subject, settings.verdictNear, nil)
        stage = .asked
        log.notice("own verdict asked in \(subject.rawValue, privacy: .public)")
    }

    /// The page is left, or the question is given up.
    func drop() {
        task?.cancel()
        (stage, isCorrect, marks, judged, asked, last) = (nil, nil, [], nil, nil, nil)
    }

    /// Another page stands above this one: nothing goes on by itself until `resume`.
    func hold() { task?.cancel() }

    func resume() {
        guard stage == .told, isCorrect == true, let judged, judged.isCorrect, !judged.hasMore else { return }
        task?.cancel()
        task = Task {
            guard (try? await Task.sleep(for: .seconds(Self.glance))) != nil, !Task.isCancelled else { return }
            goOn()
        }
    }

    func act(_ act: Act) {
        switch (stage, act) {
        case (.asked, .left): say(false)
        case (.asked, .right): say(true)
        case (.marking, .left): (stage, isCorrect, marks, last) = (.asked, nil, [], nil)
        case (.marking, _): judge()
        case (.told, .confirm), (.told, .right): goOn()
        default: break
        }
    }

    private func say(_ isCorrect: Bool) {
        self.isCorrect = isCorrect
        if !isCorrect, asked?.marks == true { stage = .marking } else { judge() }
    }

    /// A tap: marks the place, or takes the mark away.
    func mark(_ place: Place) {
        guard stage == .marking else { return }
        (marks, last) = (marks.symmetricDifference([place]), nil)
    }

    /// A key of the piano marks its next note on the page; the same key once more moves the mark on to the one after, past the last one it is gone.
    /// `false`: the key is none for the verdict, the answer goes on with it.
    @discardableResult func key(_ key: Int) -> Bool {
        if stage == .asked, asked?.goesOn == true {
            drop()
            return false
        }
        guard stage == .marking, let all = asked?.places(key), !all.isEmpty else { return true }
        var from = 0
        if let last, last.key == key, let index = all.firstIndex(of: last.place) {
            marks.remove(last.place)
            from = index + 1
        }
        let next = all[from...].first { !marks.contains($0) }
        if let next { marks.insert(next) }
        last = next.map { (key, $0) }
        return true
    }

    private func judge() {
        guard let asked, let isCorrect else { return }
        let judged = asked.judge(), found = Self.found(marks, judged, near)
        (self.judged, stage) = (judged, .told)
        said = Self.words(isCorrect, judged, marks.isEmpty ? nil : found)
        var all = Self.tallies, own = all[subject.rawValue] ?? Tally()
        (own.asked, own.agreed) = (own.asked + 1, own.agreed + (isCorrect == judged.isCorrect ? 1 : 0))
        all[subject.rawValue] = own
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: "ownVerdicts")
        note(.init(training: subject.rawValue, own: isCorrect, app: judged.isCorrect, marked: marks.count, found: found, mistakes: judged.mistakes.count))
        log.notice("own verdict \(isCorrect ? "correct" : "incorrect", privacy: .public), the app \(judged.isCorrect ? "correct" : "incorrect", privacy: .public), found \(found) of \(judged.mistakes.count)")
        resume()
    }

    private func goOn() {
        let goOn = asked?.goOn
        drop()
        goOn?()
    }

    static func words(_ own: Bool, _ judged: Judged, _ found: Int?) -> String {
        let count = judged.mistakes.count, name = { (isCorrect: Bool) in isCorrect ? "correct" : "incorrect" }
        let more = judged.isCorrect || count == 0 ? nil : found.map { "Found \($0) of \(count)." } ?? (own ? "\(count) mistake\(count == 1 ? "" : "s")." : nil)
        return ["You: \(name(own)).", "The app: \(name(judged.isCorrect)).", more].compactMap { $0 }.joined(separator: " ")
    }

    /// How many of the mistakes have a mark on them, or near enough in the same staff. Of a key too many the staff is only guessed, by its height.
    nonisolated static func found(_ marks: Set<Place>, _ judged: Judged, _ near: Nearness) -> Int {
        judged.mistakes.filter { wrong in
            marks.contains { mark in
                if mark.note != nil, mark.note == wrong.note { return true }
                guard mark.staff == wrong.staff || wrong.note == nil else { return false }
                let here = judged.part(mark.tick), there = judged.part(wrong.tick)
                return switch near {
                // A key too many has no note: there the beat is as near as it can be said.
                case .note: (mark.note == nil || wrong.note == nil) && here == there
                case .beat: here == there
                case .bar: here.bar == there.bar
                }
            }
        }.count
    }
}

extension Settings {
    /// Whether the player's own verdict comes first in a training.
    func asksVerdict(_ subject: Subject) -> Bool { subject.hasVerdict && (verdictEverywhere || verdictIn.contains(subject.rawValue)) }

    mutating func askVerdict(_ asks: Bool, in subject: Subject) {
        guard subject.hasVerdict else { return }
        if verdictEverywhere { (verdictEverywhere, verdictIn) = (false, Set(Subject.allCases.filter(\.hasVerdict).map(\.rawValue))) }
        if asks { verdictIn.insert(subject.rawValue) } else { verdictIn.remove(subject.rawValue) }
        // All of them: then also what a later version brings.
        if verdictIn.count == Subject.allCases.filter(\.hasVerdict).count { (verdictEverywhere, verdictIn) = (true, []) }
    }
}
