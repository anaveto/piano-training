import Foundation

// What the page of Automatic practice shows and offers: the card before each area, the line over it while it runs, and what was done at the end (AutomaticView.swift).

extension Settings {
    /// What another keyboard changes: its keys, and what it leaves out.
    struct Fitted: Equatable { let room: Room, most: Int, without: Set<String>, withoutAreas: Set<String> }
    var fitted: Fitted { .init(room: room, most: mostKeys, without: practiceWithout, withoutAreas: practiceWithoutAreas) }
}

extension WorkRun.Sign {
    /// What the start page of a training and the card say before there is an engine: the same as the work itself once it stands there.
    @MainActor static func before(_ subject: Subject, _ settings: Settings) -> WorkRun.Sign { .start(sparesRight: subject.isPlayed, hearsAgain: subject == .byEar && settings.byEar.isFree) }
}

/// What comes next, and why. It goes by itself, and the training stands ready; the pedal starts it at once.
@MainActor struct PracticeCard {
    let practice: Practice, block: Practice.Block
    var hasKeyboard = true
    /// The app is in front.
    var isActive = true
    /// The settings stand above it.
    var isSet = false
    var notices = Notices.shared

    var head: String { block.id == 0 ? "First" : "Next" }
    var reason: String { hasKeyboard ? block.reason : "Keyboard disconnected" }
    /// How to start it at once; not where nothing waits for the pedal.
    var sign: WorkRun.Sign? { practice.asksPedal && hasKeyboard ? .before(block.subject, practice.settings) : nil }

    func pedal() { if hasKeyboard, !isSet { practice.begin(started: true) } }

    /// Between two areas is the place for a message, and for a break.
    func opened() {
        told()
        notices.gap(breakAfter: practice.settings.practiceBreak)
    }
    func told() { notices.settings = practice.settings }

    /// Its time runs: not while nobody can play, and not under something else.
    var runs: Bool { hasKeyboard && isActive && !isSet && !notices.holds }
    /// Whenever it begins to run it has its whole time.
    func wait() async {
        guard runs, (try? await pause(Double(practice.settings.practiceCard))) != nil else { return }
        practice.begin()
    }
}

extension Practice {
    /// A session with these trainings: it stands at its first card.
    static func opened(_ courses: Courses, _ statistics: Statistics, _ settings: Settings) -> Practice {
        let own = Practice(courses.all(settings), statistics, settings)
        own.start()
        return own
    }

    /// Asked before each question: the page changes when the one at hand is done with. `share`: how much was right.
    func closes(_ share: @escaping () -> Double?) -> Bool {
        guard isOver() else { return false }
        then { self.finish(share: share()) }
        return true
    }
    /// What was ended meanwhile does not end the one after it.
    private func then(_ ends: @escaping () -> Void) {
        let own = block?.id
        Task { if block?.id == own { ends() } }
    }

    /// Nothing of it can be asked any more: where nothing was answered either, it is not taken again today.
    func leaves(_ share: @escaping () -> Double?) {
        then { self.finish(share: share(), isEmpty: share() == nil) }
    }

    // MARK: The line over an area

    var skipWords: String { block?.kind == .checkUp ? "Skip the check-up" : "Next training" }
    var moreWords: String { more == 0 ? "More of this" : "+ \(Int(more / 60)) min" }
    /// How much of it is done, from 0 to 1.
    var done: Double { left?.share ?? 0 }
    var doneWords: String { left?.share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "" }
    var leftWords: String? { left.flatMap { $0.text.isEmpty ? nil : $0.text } }

    /// "Next training": what was answered until now counts.
    func skip(_ statistics: Statistics) {
        guard let subject = block?.home else { return }
        settle?()
        let tallies = statistics.session(subject).values.reduce(Tally(), +)
        finish(share: tallies.count == 0 ? nil : tallies.points / Double(tallies.count), isSkipped: true)
    }
    func notToday(_ statistics: Statistics) {
        leaveOut()
        skip(statistics)
    }

    // MARK: What was done

    struct Line: Equatable { let title: String, right: String?, time: String, learned: String? }
    func line(_ block: Block) -> Line {
        .init(title: block.title, right: block.share.map { "\($0.formatted(.percent.precision(.fractionLength(0)))) right" }, time: spoken(block.seconds),
              learned: block.learned.isEmpty ? nil : "Learned: " + block.learned.prefix(12).joined(separator: ", "))
    }
    var nothing: String? { blocks.isEmpty ? "Nothing left for today: every training was left out." : nil }
    var totalWords: String { "This session: \(spoken(total))" }
}
