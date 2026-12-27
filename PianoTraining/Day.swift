import Foundation
import os

extension Date {
    /// A day of practice ends in the night: who plays on after midnight is still in the same one, and what was put away until tomorrow stays away.
    var ofPractice: Date { addingTimeInterval(-3600 * Double(UserDefaults.standard.object(forKey: "dayBegins") as? Int ?? 4)) }
    static var practice: Date { now.ofPractice }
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
    private static let counted = OSAllocatedUnfairLock<(time: Int, days: [Int: Int])>(initialState: (0, [:]))
}
