import Foundation

// What the home screen and the page of all statistics say of the time that was practised.

/// One training in one bar. Its time has to stand in the chart's data: a chart is drawn again when its data changes, not when what it reads does.
struct BarPart: Identifiable, Equatable {
    let start: Date, subject: Subject, seconds: Double
    var isFull = true
    var id: String { "\(start.timeIntervalSince1970) \(subject.rawValue)" }
}

/// The card of the last seven days on the home screen.
@MainActor struct PracticeWeek {
    let statistics: Statistics, subjects: [Subject]

    func name(_ day: Date, _ days: [Date]) -> String { day == days.last ? "Today" : day.formatted(.dateTime.weekday(.abbreviated)) }

    /// "1:25 h": "1 h 25 min" would touch its neighbour.
    func total(_ day: Date) -> String {
        let sum = subjects.reduce(0) { $0 + statistics.seconds($1, on: day) }, minutes = Int((sum / 60).rounded())
        return sum == 0 ? "–" : sum < 3570 ? spoken(sum) : "\(minutes / 60):\(String(format: "%02d", minutes % 60)) h"
    }

    /// As it is read out, also that the target is reached.
    func spokenToday(_ subject: Subject) -> String? { today(subject).map { "Today \(subject.title): \($0)\(statistics.isReached(subject, on: .practice) ? ", reached" : "")" } }
    func spokenWeek(_ subject: Subject, _ days: [Date]) -> String { "7 days \(subject.title): \(sum([subject], days))" }

    /// Whole minutes that are full: a target is not reached before it is.
    func today(_ subject: Subject) -> String? {
        let seconds = statistics.seconds(subject, on: .practice)
        return statistics.target(subject).map { "\(Int(seconds / 60)) of \(Int($0 / 60)) min" } ?? (seconds > 0 ? spoken(seconds) : nil)
    }

    /// How far it is on the way to its target of today: 1 is all of it. Nothing where there is no target.
    func way(_ subject: Subject) -> Double? { statistics.target(subject).map { min(1, statistics.seconds(subject, on: .practice) / $0) } }

    func sum(_ own: [Subject], _ days: [Date]) -> String { spoken(own.reduce(0) { $0 + statistics.seconds($1, days) }) }

    /// The sentence about the pale bars has something to tell.
    var hasTargets: Bool { subjects.contains { statistics.target($0) != nil } }

    struct Bars {
        /// Side by side there is room for the numbers of four trainings a day; more stand on each other.
        let isStacked: Bool
        /// Seconds of the highest bar.
        let most: Double
        let parts: [BarPart]

        /// Minutes, up to where the chart goes.
        var top: Double { max(10, most / 60 * 1.12) }

        /// The minutes in or over a part, where it is high enough for them.
        func number(_ part: BarPart) -> String? {
            if isStacked { return part.seconds > 0.15 * max(600, most) ? "\(Int((part.seconds / 60).rounded()))" : nil }
            return part.seconds > 0 ? part.seconds < 30 ? "<1" : "\(Int((part.seconds / 60).rounded()))" : nil
        }
    }

    func bars(_ days: [Date]) -> Bars {
        let practised = subjects.filter { subject in days.contains { statistics.seconds(subject, on: $0) > 0 } }, isStacked = practised.count > 4
        let most = isStacked ? days.map { day in subjects.reduce(0) { $0 + statistics.seconds($1, on: day) } }.max()! : days.flatMap { day in subjects.map { statistics.seconds($0, on: day) } }.max()!
        return Bars(isStacked: isStacked, most: most, parts: days.flatMap { day in
            (isStacked ? practised : subjects).map { subject in
                BarPart(start: day, subject: subject, seconds: statistics.seconds(subject, on: day), isFull: statistics.target(subject) == nil || statistics.isReached(subject, on: day))
            }
        })
    }
}

/// How long back the page of all statistics looks.
enum PracticeSpan: String, CaseIterable {
    case week = "7 days", month = "30 days", year = "12 months", all = "All time"

    var byMonth: Bool { self == .year || self == .all }

    @MainActor func days(_ statistics: Statistics, now: Date = .practice) -> [Date] {
        let today = Statistics.last(1, now: now)[0]
        switch self {
        case .week: return Statistics.last(7, now: now)
        case .month: return Statistics.last(30, now: now)
        case .year:
            let month = Calendar.current.dateInterval(of: .month, for: today)!.start
            return stretch(Calendar.current.date(byAdding: .month, value: -11, to: month)!, today)
        case .all: return stretch(statistics.practised.first ?? today, today)
        }
    }

    @MainActor private func stretch(_ first: Date, _ last: Date) -> [Date] {
        Statistics.last(max(1, 1 + Calendar.current.dateComponents([.day], from: first, to: last).day!), now: last)
    }

    /// The days, or their months with the days in them.
    func parts(_ days: [Date]) -> [(start: Date, days: [Date])] {
        guard byMonth else { return days.map { ($0, [$0]) } }
        return Dictionary(grouping: days) { Calendar.current.dateInterval(of: .month, for: $0)!.start }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    func name(_ start: Date) -> String { start.formatted(byMonth ? .dateTime.month(.wide).year() : .dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// Minutes, up to where the chart goes.
    @MainActor func top(_ parts: [(start: Date, days: [Date])], _ statistics: Statistics) -> Double { max(5, parts.map { statistics.seconds($0.days) / 60 }.max() ?? 0) }

    /// From one line of the chart to the next, where so many bars stand in it.
    func step(_ bars: Int) -> (unit: Calendar.Component, count: Int) { byMonth ? (.month, max(1, bars / 12)) : (.day, self == .week ? 1 : 5) }
}

extension Statistics {
    func seconds(_ subject: Subject, _ days: [Date]) -> Double { days.reduce(0) { $0 + seconds(subject, on: $1) } }
    /// Of all trainings.
    func seconds(_ days: [Date]) -> Double { Subject.there.reduce(0) { $0 + seconds($1, days) } }

    /// What the page says of the time on these days.
    func sums(_ days: [Date]) -> [(name: String, value: String)] {
        let all = Set(days), practised = practised.filter(all.contains), sums = days.map { seconds([$0]) }, total = sums.reduce(0, +)
        let timed = sums.filter { $0 > 0 }.count, streak = streak()
        return [("In all", spoken(total)), ("Days with practice", "\(practised.count) of \(days.count)"), ("On average, on a day with practice", spoken(timed == 0 ? 0 : total / Double(timed))),
                ("The most in one day", spoken(sums.max() ?? 0)), ("Days in a row", "\(streak.now) now, \(streak.longest) at most")]
    }

    /// And of one training.
    func facts(_ subject: Subject, _ days: [Date], _ course: Course) -> [(name: String, value: String)] {
        let all = Set(days), tally = history(subject).filter { all.contains($0.day) }.flatMap(\.tallies.values).reduce(Tally(), +)
        let reached = days.filter { isReached(subject, on: $0) }.count
        return [("Time", spoken(seconds(subject, days))), ("Target reached", target(subject) == nil ? "–" : reached == 1 ? "1 day" : "\(reached) days"),
                ([.notes, .chords, .byEar, .shift, .theory].contains(subject) ? "Answers" : "Notes", "\(tally.count)"),
                ("Right", tally.right ?? "–"),
                ("Known now", course.standing)]
    }

    /// The days or months with practice, the last one first.
    func shown(_ parts: [(start: Date, days: [Date])]) -> [(start: Date, days: [Date])] { parts.reversed().filter { part in Subject.there.contains { seconds($0, part.days) > 0 } } }
    /// Only what was practised then.
    func trained(_ days: [Date]) -> [(subject: Subject, words: String)] { Subject.there.filter { seconds($0, days) > 0 }.map { ($0, "\($0.title) \(spoken(seconds($0, days)))") } }

    /// From one line of a chart of minutes to the next: five lines at most.
    static func step(upTo most: Double) -> Double { [1.0, 5, 10, 15, 30, 60, 120, 300, 600, 1200].first { most / $0 <= 5 } ?? 3000 }
}
