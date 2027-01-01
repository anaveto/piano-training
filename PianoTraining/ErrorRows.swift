import Foundation

// What the lists of errors and the page of progress of a training say.

extension Tally {
    /// "75%"; nothing without an answer.
    var right: String? { count == 0 ? nil : (points / Double(count)).formatted(.percent.precision(.fractionLength(0))) }
    /// "3 of 4": a yellow note counts half.
    var wrong: String { "\(errors.formatted(.number.precision(.fractionLength(0...1)))) of \(count)" }
}

extension Subject {
    /// Notes, chords and keys have short ones; Notes and chords by ear has both.
    func hasLongNames(_ names: [String]) -> Bool { self == .notes ? names.contains { $0.count > 3 } : ![.chords, .keys].contains(self) }
}

extension Statistics {
    /// The most errors, in the session or since the first day. `told`: what stands there while a question is open.
    func errors(_ subject: Subject, all: Bool, told: ListsBefore?, rows: Int) -> [(name: String, tally: Tally)] {
        Array(subject.ranked(all ? told?.all ?? allTime(subject) : told?.session ?? session(subject)).filter { $0.tally.errors > 0 }.prefix(rows))
    }
    /// Where there is none to show.
    func noErrors(_ subject: Subject, told: ListsBefore?) -> String {
        told != nil && told?.session != session(subject) ? "Shown in a pause: here they would tell the answer" : "No errors yet"
    }
}

/// The days beside each other on a line: the past week at least, up to the end of today. A few have their number beside them.
struct DayRange {
    let points: [(day: Date, value: Double)]
    var now = Date.practice

    var isNumbered: Bool { points.count <= 10 }
    var days: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: now), week = Calendar.current.date(byAdding: .day, value: -6, to: today)!
        return min(points.first?.day ?? week, week)...today.addingTimeInterval(43200)
    }
}

/// The answers of a training by day: of all, or of the one row that is chosen.
@MainActor struct AnswerSums {
    let statistics: Statistics, subject: Subject
    var chosen: String?

    var total: String {
        let total = sum(statistics.allTime(subject))
        return total.right.map { "All time: \($0) right of \(total.count)" } ?? "No answers yet"
    }

    var heading: String { "Right by day" + (chosen.map { ": \($0)" } ?? "") }

    /// Of Theory: by what is asked, as far as it was.
    var parts: [(name: String, tally: Tally)] {
        subject == .theory ? Quiz.Kind.Part.allCases.map { (name: $0.rawValue, tally: sum(statistics.allTime(subject), of: $0.rawValue)) }.filter { $0.tally.count > 0 } : []
    }

    /// What one row counts; all of them without one. A part of Theory has the questions of several.
    private func sum(_ tallies: [String: Tally], of name: String? = nil) -> Tally {
        let name = name ?? chosen
        if let part = name.flatMap(Quiz.Kind.Part.init) { return tallies.filter { Quiz.kind($0.key)?.part == part }.values.reduce(Tally(), +) }
        return subject.ranked(tallies).filter { name == nil || $0.name == name }.reduce(Tally()) { $0 + $1.tally }
    }

    var points: [(day: Date, value: Double)] {
        statistics.history(subject).compactMap { day, tallies in
            let sum = self.sum(tallies)
            return sum.count == 0 ? nil : (day, sum.points / Double(sum.count))
        }
    }

    /// After a tap on a row: a second one gives all of them back.
    func tapped(_ name: String) -> String? { chosen == name ? nil : name }
}

extension Course {
    /// The level that is read on each day, in a style or on average.
    func points(_ style: String?) -> [(day: Date, value: Double)] {
        let first = DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!
        return curve.compactMap { own in
            let level = style.map { own.levels[$0] } ?? own.reader ?? (own.levels.isEmpty ? nil : own.levels.values.reduce(0, +) / Double(own.levels.count))
            return level.map { (Calendar.current.date(byAdding: .day, value: own.day, to: first)!, Scale.reading.level($0)) }
        }
    }

    /// The styles to choose from, with the level of each.
    var styles: [(name: String, words: String)] { levels.keys.sorted().map { ($0, "\($0), \(Scale.reading.number(levels[$0]!))") } }

    /// On the scale, from the level that is read now.
    private func steps(_ off: Double) -> Double {
        let now = reader ?? 1
        return Scale.reading.level(now + max(0, off)) - Scale.reading.level(now + min(0, off))
    }

    /// What makes a difference and was met often enough, the hardest first.
    var differences: [(name: String, words: String)] {
        guard let fit else { return [] }
        return zip(Library.difficulties + ["seven signs in the key"], zip(fit.weights, fit.counts)).map { ($0, $1.0, $1.1) }.filter { abs($0.1) >= 0.15 && $0.2 >= 10 }.sorted { $0.1 > $1.1 }
            .map { name, off, count in (name, "\(abs(steps(off)).formatted(.number.precision(.fractionLength(1)))) \(off > 0 ? "harder" : "easier"), \(count) extracts") }
    }
}
