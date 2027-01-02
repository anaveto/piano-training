import Foundation

// What the page of a training that asks questions says: of the question, of the answers so far, and of what is being learned.

extension Settings {
    /// Of Notes and chords by ear nothing is chosen that could be asked.
    var lacksNotes: Bool { !autoNotes && (asksNotes ? notes.isEmpty : heard.list.isEmpty) }
    /// Of Chord notation no chord is.
    var lacksChords: Bool { !autoChords && !byFrequency && (roots.isEmpty || chords.isEmpty) }
}

extension Trainer {
    /// The staves for every question that these settings allow, as long as this one.
    func room(_ settings: Settings) -> StaffLayout.Room {
        let steps = ((settings.autoNotes ? course.room : settings.notes) + tried.map(\.key)).map { Written(key: $0).step }
        return .init(steps: (steps.min() ?? 28)...(steps.max() ?? 34), count: question.isEmpty ? settings.autoNotes ? 1 : settings.count : max(row.moments.count, tries.count), chords: !row.isLine)
    }

    /// What it says of the question that is open.
    func prompt(_ settings: Settings) -> String { settings.autoNotes && course.isPlacing ? [course.placingText, state(settings)].filter { $0 != " " }.joined(separator: ": ") : state(settings) }

    private func state(_ settings: Settings) -> String {
        if isApart { return "The right notes, but not together" }
        if incorrect, row.isPiece { return "\(SkillReport.percent(share)) of the notes; \(SkillReport.percent(EarRow.enough)) are enough" }
        if incorrect, isShifted { return question.count == 1 ? "The right note, in another octave" : "The right notes, in another octave" }
        if !settings.autoNotes, settings.notes.isEmpty { return "No chosen note in this range" }
        if given != nil, !isNamed { return " " }
        switch phase {
        case .answering:
            let count = question.count, what = row.item.split(separator: ":").first
            if isNew { return "A new note: play what you hear" }
            if count == 1 { return "Play the note" }
            let task = row.isLine ? "Play the \(count) notes" : what == "p" ? "Play the \(row.moments.count) pairs" : what == "m" ? "Play notes and \(row.item.contains("pair") ? "pairs" : "chords")"
                : what == "r" ? row.item == "r:1" ? "Play the bar with both hands" : "Play the \(row.item.dropFirst(2)) bars with both hands" : "Play with both hands"
            return "\(task)\(row.isGiven ? ", the first note stands there" : ""): \(played.count) of \(count)\(row.isLine ? "" : " notes")"
        case .told: return question.count == 1 ? "Play this note" : "Play these notes"
        // Where it is from.
        case .shown: return isNamed ? "New note: \(course.name("\(question[0])"))" : row.title ?? " "
        case .stopped, .playing: return " "
        }
    }

    /// Of the answer that stands there; nothing where there is none.
    var isRight: Bool? { incorrect ? false : phase == .shown && !played.isEmpty ? true : nil }
}

extension ChordTrainer {
    /// What it says of the chord that is open.
    func prompt(_ settings: Settings) -> String {
        if chord == nil { return settings.lacksChords ? "No chord is chosen" : " " }
        if isTurned { return "The notes are right, the lowest one is not" }
        if let given { return given.isIncomplete ? "The chord was not complete" : " " }
        return !answer.isEmpty ? " " : !help.isEmpty ? "Play these notes" : settings.autoChords && course.isPlacing ? "\(course.placingText): Play the chord" : isNew ? "New chord"
            : newWriting != nil ? "New way of writing" : "Play the chord"
    }

    /// Once there is an answer, the usual way of writing the chord, where it was written in another one.
    var usual: String? {
        guard let chord, !answer.isEmpty || !help.isEmpty else { return nil }
        let name = Chord(root: chord.root, type: chord.type, bass: chord.bass).symbol
        return name == symbol ? nil : "= \(name)"
    }
}

/// What the lists beside a question by ear say while it is open: what they said before.
struct ListsBefore: Equatable {
    let session: [String: Tally], all: [String: Tally], learning: [String], steps: [String: Int]

    /// They stay as they were from the moment that a question is open, however many tries it takes, until its answer is told.
    @MainActor static func next(_ told: ListsBefore?, _ trainer: any Asking, _ statistics: Statistics) -> ListsBefore? {
        let course = trainer.course, subject = course.subject
        return trainer.isTold ? nil : told ?? ListsBefore(session: statistics.session(subject), all: statistics.allTime(subject), learning: course.learning, steps: Dictionary(course.learning.map { ($0, course[$0].steps) }) { $1 })
    }
}

extension Score {
    /// How much was right since the start: of answers their number, too. Nothing before the first one.
    struct Words: Equatable {
        let text: String, spoken: String
        init?(_ score: Score? = nil, share: Double?) {
            guard let share = share?.formatted(.percent.precision(.fractionLength(0))) else { return nil }
            text = (score.map { "\($0.right)/\($0.answers)   " } ?? "") + share
            spoken = score.map { "Score \($0.right) of \($0.answers), \(share)" } ?? "Accuracy \(share)"
        }
    }
    var share: Double? { answers == 0 ? nil : Double(right) / Double(answers) }
    var words: Words? { .init(self, share: share) }

    /// Of one answer; nothing while there is none.
    static func said(_ isRight: Bool?) -> String { isRight.map { $0 ? "Correct" : "Incorrect" } ?? " " }
}

/// What a training is at that goes by itself. `told`: while a question by ear is open, what was said before it.
@MainActor struct CourseAt {
    let course: Course
    var told: ListsBefore?

    var learning: [String] { told?.learning ?? course.learning }
    /// So many of them stand there where there is room, with their names.
    var most: Int { min(learning.count, max(2, min(3, course.drilled.count))) }
    func steps(_ item: String) -> Int { told?.steps[item] ?? course[item].steps }
    /// Of those that stand there no longer, or of none.
    func more(than count: Int) -> String? { count == 0 ? "Nothing new" : learning.count > count ? "and \(learning.count - count) more" : nil }

    /// What comes in next, unless it would tell the answer.
    var next: String? { told != nil ? nil : course.climbs ? course.newest : course.upcoming.map(course.name) }
    var checkUp: String { course.isPlacing ? course.placingText : "Begins with a check-up" }
    var known: [(name: String, value: String)] {
        [("Known", course.standing)] + (course.subject == .chords ? [("Reads the symbols of tunes", "up to level \(course.settings.symbolLevel(of: course.items(.known)))")] : [])
            + (course.subject == .notes ? [("Chords of tunes known by ear", course.tuneChords)] : []) + [("Due today", "\(course.due.count)")]
    }
    /// Of Technique and Pieces: exercises on the way to their tempo.
    var climbing: (shown: [(name: String, value: String)], more: String?) {
        let work = course.atWork
        return (work.prefix(3).map { ($0.name, SkillReport.percent($0.share)) }, work.isEmpty ? "Nothing yet" : work.count > 3 ? "and \(work.count - 3) more" : nil)
    }
}
