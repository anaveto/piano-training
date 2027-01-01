import Foundation
import os

extension Date {
    /// A day of practice ends in the night: who plays on after midnight is still in the same one, and what was put away until tomorrow stays away.
    var ofPractice: Date {
        let own = addingTimeInterval(-3600 * Double(UserDefaults.standard.object(forKey: "dayBegins") as? Int ?? 4)), zone = Calendar.current.timeZone
        // By the clock on the wall, in the night in which it changes too.
        return own.addingTimeInterval(Double(zone.secondsFromGMT(for: self) - zone.secondsFromGMT(for: own)))
    }
    static var practice: Date { practice(at: now) }
    /// Practice that goes on past that hour still belongs to the day on which it began, until nothing was played for half an hour.
    static func practice(at now: Date) -> Date {
        let own = now.ofPractice
        guard let run = run.withLock({ $0 }), run.goesOn(at: now), !Calendar.current.isDate(run.first.ofPractice, inSameDayAs: own) else { return own }
        return run.first.ofPractice
    }
    static func practised(at now: Date = .now) {
        run.withLock { own in own = Run(first: own.flatMap { $0.goesOn(at: now) ? $0.first : nil } ?? now, last: now) }
    }
    private struct Run {
        let first: Date, last: Date
        func goesOn(at now: Date) -> Bool { (0..<1800).contains(now.timeIntervalSince(last)) }
    }
    private static let run = OSAllocatedUnfairLock<Run?>(initialState: nil)
    /// The days since the first one of a year, by the calendar.
    static func days(since year: Int) -> Int {
        // Asked for each item of a path, thousands of times for one question: the calendar takes too long for that.
        let time = Int(now.timeIntervalSinceReferenceDate / 10)
        return counted.withLock { own in
            if own.time != time { own = (time, [:]) }
            if let days = own.days[year] { return days }
            let days = Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: year, month: 1, day: 1).date!, to: .practice).day!
            own.days[year] = days
            return days
        }
    }
    /// The day of practice of this moment, counted in the same way.
    func day(since year: Int) -> Int { Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: year, month: 1, day: 1).date!, to: ofPractice).day! }
    private static let counted = OSAllocatedUnfairLock<(time: Int, days: [Int: Int])>(initialState: (0, [:]))
}
