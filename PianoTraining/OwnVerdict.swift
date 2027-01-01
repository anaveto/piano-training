import Foundation
import Observation

/// The player says how it went before the app does: right or wrong, and where. Only then the page shows the app's own verdict. That one counts, unless the
/// player says that the app is wrong. Each engine has one; what stands on the page for it (`VerdictPanel`) is the same for all.
@MainActor @Observable
final class OwnVerdict {
    /// `asked`: right or wrong? `marking`: the mistakes are pointed out. `told`: the app's verdict stands beside the player's.
    enum Stage { case asked, marking, told }

    /// Where a mistake is: the number of a note, or none for a key too many; its moment and its staff.
    struct Place: Hashable { var note: Int?, tick = 0, staff = 0 }

    /// "Mine is right": what counts in place of the app's verdict.
    struct Mine { let isCorrect: Bool, marks: Set<Place> }

    /// What the app has found.
    struct Judged {
        let isCorrect: Bool, mistakes: [Place]
        /// Something is to be read although it was correct: a yellow note.
        var hasMore = false
        /// The beat and the bar of a moment, by their numbers.
        var part: (Int) -> (beat: Int, bar: Int) = { ($0, $0) }
        /// The answer counts, once: as the app says where there is nothing else. Where the verdicts differ that waits for the player.
        var count: (Mine?) -> Void = { _ in }
    }

    /// What an engine asks for. `places`: where on the page a key of the piano is written, in order; nothing to mark where one note was all.
    struct Asked {
        var marks = true
        /// Nothing tells where the answer ends: a key that comes before the player has said anything still belongs to it.
        var goesOn = false
        /// Not where the notes of the answer stood there already: that says nothing about the player's ear for mistakes.
        var counts = true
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
    var asksWhere: String { marks.isEmpty ? "Where was it? Tap the place, or play its key" : "\(counted(marks.count, "place")) marked" }
    /// The app's verdict is not known to the player yet.
    var isAsking: Bool { stage == .asked || stage == .marking }
    /// The two verdicts are not the same: the player may say that the app is wrong.
    var differs: Bool { stage == .told && judged?.isCorrect != isCorrect }

    /// How often the player's verdict was the same as the app's, by training.
    struct Tally: Codable {
        var asked = 0, agreed = 0
        var words: String { "Your verdict was right \(agreed) of \(asked) times" }
    }
    static func tally(_ subject: Subject) -> Tally { tallies[subject.rawValue] ?? Tally() }
    private static var tallies: [String: Tally] { Kept.list("ownVerdicts", "counts of your own verdicts") }

    /// Where both say correct and there is nothing more to read, it goes on after so many seconds.
    static let glance = 2.0
    @ObservationIgnored private var asked: Asked?
    @ObservationIgnored private var near = Nearness.beat
    @ObservationIgnored private var subject = Subject.keys
    /// The key that made the last mark: the same key once more moves it on.
    @ObservationIgnored private var last: (key: Int, place: Place)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isCounted = false
    @ObservationIgnored var note: (NoteLog.OwnVerdict) -> Void = { _ in }
    /// "Too easy" and "Too hard" (Levels.swift) stand beside the verdicts, too: they speak of what is over, in place of the player's verdict or after it.
    @ObservationIgnored var leave: (Level) -> Void = { _ in }

    func ask(_ subject: Subject, _ settings: Settings, _ asked: Asked) {
        drop()
        (self.asked, self.subject, near, said) = (asked, subject, settings.verdictNear, nil)
        stage = .asked
        log.notice("own verdict asked in \(subject.rawValue, privacy: .public)")
    }

    /// The page is left, or the question is given up.
    func drop() {
        task?.cancel()
        count()
        (stage, isCorrect, marks, judged, asked, last, isCounted) = (nil, nil, [], nil, nil, nil, false)
    }

    /// The answer counts, if it has not yet.
    private func count(as mine: Mine? = nil) {
        guard !isCounted, let judged, let isCorrect else { return }
        isCounted = true
        note(.init(training: subject.rawValue, own: isCorrect, app: judged.isCorrect, marked: marks.count, found: Self.found(marks, judged, near), mistakes: judged.mistakes.count, overruled: mine.map { _ in true }))
        judged.count(mine)
    }

    /// The app is wrong, says the player.
    private func overrule() {
        guard differs, let isCorrect else { return }
        log.notice("the player's verdict counts: \(isCorrect ? "correct" : "incorrect", privacy: .public)")
        if asked?.counts == true { tally(0, 1) }
        said = said.map { $0 + " Yours counts." }
        count(as: Mine(isCorrect: isCorrect, marks: marks))
        goOn()
    }

    /// In a check-up "Too easy" and "Too hard" take its place. False: the app has judged already, and it only goes on.
    func yields() -> Bool {
        if stage == .told {
            goOn()
            return false
        }
        drop()
        return true
    }

    /// Another page stands above this one: nothing goes on by itself until `resume`.
    func hold() { task?.cancel() }

    func resume() {
        guard stage == .told, isCorrect == true, let judged, judged.isCorrect, !judged.hasMore else { return }
        task?.cancel()
        task = Task {
            try? await Clock.wait(Self.glance)
            guard !Task.isCancelled else { return }
            goOn()
        }
    }

    /// `false`: it has no use here now.
    @discardableResult func act(_ act: Act) -> Bool {
        switch (stage, act) {
        case (.asked, .no): say(false)
        case (.asked, .yes): say(true)
        case (.marking, .back): (stage, isCorrect, marks, last) = (.asked, nil, [], nil)
        case (.marking, .confirm): judge()
        case (.told, .mine) where differs: overrule()
        case (.told, .goOn): goOn()
        default: return false
        }
        return true
    }
    /// The first of them that has a use here.
    @discardableResult func act(_ acts: [Act]) -> Bool { acts.contains { act($0) } }

    /// The player says nothing this time: the app judges and counts as always, nothing is counted of the player's own, and it goes on.
    func skip() {
        guard isAsking, let asked else { return }
        log.notice("own verdict skipped")
        asked.judge().count(nil)
        goOn()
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
        if asked.counts { tally(1, isCorrect == judged.isCorrect ? 1 : 0) }
        if !differs { count() }
        log.notice("own verdict \(isCorrect ? "correct" : "incorrect", privacy: .public), the app \(judged.isCorrect ? "correct" : "incorrect", privacy: .public), found \(found) of \(judged.mistakes.count)")
        resume()
    }

    private func tally(_ asked: Int, _ agreed: Int) {
        var all = Self.tallies, own = all[subject.rawValue] ?? Tally()
        (own.asked, own.agreed) = (own.asked + asked, own.agreed + agreed)
        all[subject.rawValue] = own
        Kept.set(all, "ownVerdicts")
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

    /// In all trainings, also those of a later version, or in none.
    mutating func askVerdicts(_ asks: Bool) { (verdictEverywhere, verdictIn) = (asks, []) }
    /// What is looked for in free tempo is not judged as a whole.
    func isJudged(_ subject: Subject) -> Bool {
        switch subject { case .byEar: !byEar.isFree; case .harmony: harmony.hasBeat(autoHarmony); default: true }
    }

    mutating func askVerdict(_ asks: Bool, in subject: Subject) {
        guard subject.hasVerdict else { return }
        if verdictEverywhere { (verdictEverywhere, verdictIn) = (false, Set(Subject.allCases.filter(\.hasVerdict).map(\.rawValue))) }
        if asks { verdictIn.insert(subject.rawValue) } else { verdictIn.remove(subject.rawValue) }
        // All of them: then also what a later version brings.
        if verdictIn.count == Subject.allCases.filter(\.hasVerdict).count { (verdictEverywhere, verdictIn) = (true, []) }
    }
}

/// An answer as it was played. It stands on the page for the player's own verdict; what was right in it shows when the app has said so.
struct PlayedAnswer {
    struct Note {
        var written: Written
        /// None: it was asked for, and not played.
        var place: OwnVerdict.Place?
        /// Nothing before the app's verdict.
        var isRight: Bool?
    }
    private(set) var moments: [[Note]] = []
    /// It was wrong, although no note in it was: some were missing.
    private(set) var isIncomplete = false
    private let isByChord: Bool

    /// `byChord`: a chord is right or wrong, and marked, as one.
    init(_ played: [[Written]], byChord: Bool = false) {
        isByChord = byChord
        var number = 0
        for (tick, notes) in played.enumerated() {
            moments.append(notes.indices.map { Note(written: notes[$0], place: .init(note: byChord ? tick : number + $0, tick: tick)) })
            number += notes.count
        }
    }

    private var played: [Note] { moments.joined().filter { $0.place != nil } }
    var mistakes: [OwnVerdict.Place] { played.filter { $0.isRight == false }.compactMap(\.place).reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
    func places(_ key: Int) -> [OwnVerdict.Place] { played.filter { $0.written.key == key }.compactMap(\.place) }

    /// A moment beside the one that was asked for there; either may be missing. `wrong`: its wrong keys, or nothing where all of it was right.
    typealias Pair = (played: Int?, asked: Int?, wrong: Set<Int>?)

    /// Notes one after the other beside what was asked for, with the least mistakes: a note too many or too few does not make all after it wrong.
    static func lineUp(_ keys: [Int], _ count: Int, isRight: (_ played: Int, _ asked: Int) -> Bool) -> (cost: Int, pairs: [Pair]) {
        // The least mistakes for the first i keys and the first j notes.
        var costs = (0...keys.count).map { i in (0...count).map { i + $0 } }
        for i in keys.indices { for j in 0..<count { costs[i + 1][j + 1] = min(costs[i][j] + (isRight(i, j) ? 0 : 1), costs[i][j + 1] + 1, costs[i + 1][j] + 1) } }
        var pairs: [Pair] = [], i = keys.count, j = count
        while i > 0 || j > 0 {
            if i > 0, j > 0, costs[i][j] == costs[i - 1][j - 1] + (isRight(i - 1, j - 1) ? 0 : 1) {
                (i, j) = (i - 1, j - 1)
                pairs.append((i, j, isRight(i, j) ? nil : [keys[i]]))
            } else if i > 0, costs[i][j] == costs[i - 1][j] + 1 {
                i -= 1
                pairs.append((i, nil, [keys[i]]))
            } else {
                j -= 1
                pairs.append((nil, j, []))
            }
        }
        return (costs[keys.count][count], pairs.reversed())
    }

    /// The app's verdict. Where it was wrong, what was asked for stands behind it, if it is to be told.
    mutating func judge(_ pairs: [Pair], _ answer: [[Written]], tells: Bool) {
        let before = moments
        moments = []
        for (played, asked, wrong) in pairs {
            let own = asked.map { answer[$0] } ?? []
            if let played {
                moments.append(before[played].map { note in
                    // The chord as one is written octaves below its keys where it was played high.
                    let key = note.written.key, isRight = isByChord ? wrong == nil : wrong?.contains(key) != true
                    // What is right is written as the question writes it.
                    let name = isRight ? own.first { ($0.key - key) % 12 == 0 } : nil
                    return Note(written: name.map { Written(step: $0.step + (key - $0.key) / 12 * 7, alter: $0.alter) } ?? note.written, place: note.place, isRight: isRight)
                })
            }
            if tells, wrong != nil, !own.isEmpty { moments.append(own.map { Note(written: $0) }) }
        }
        isIncomplete = mistakes.isEmpty && pairs.contains { $0.wrong != nil }
    }
}
