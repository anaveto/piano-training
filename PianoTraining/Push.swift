import Foundation
import Observation

/// How the speed of an exercise is pushed: it begins slowly and comes faster after each clean time. The first mistake is the limit
/// of the day. Then it goes back before the limit, is played cleanly once or twice more, and rests until the next day.
struct Push: Codable, Equatable {
    /// Where it begins: per cent of the tempo at which it was clean the last time.
    var first = 70
    /// Per cent faster after a clean one; half as much beyond the tempo that was clean the last time.
    var faster = 8
    /// Clean ones before the limit, at the end.
    var again = 2
    /// One beat that is only slightly uneven, as trained pianists have them too: the same tempo once more decides.
    var confirms = true
}

/// The way of one exercise through a day.
struct Climb: Codable, Equatable {
    enum Turn { case clean, doubtful, mistake }

    static let slowest = 20, fastest = 400

    /// Quarter notes a minute, of the next time.
    private(set) var tempo: Int
    /// The last clean tempo of this day, and that of the day before.
    private(set) var clean: Int?
    private(set) var before: Int?
    /// Where the first mistake was made.
    private(set) var limit: Int?
    /// Clean ones that are still to come after it.
    private(set) var left = 0
    /// It was not certain at this tempo.
    private(set) var isDoubtful = false
    /// Put away until the next day.
    private(set) var isOver = false
    let day: Int

    /// `start`: the tempo of the very first time.
    init(day: Int, start: Int, before: Int?, _ push: Push) {
        (self.day, self.before) = (day, before)
        tempo = min(Self.fastest, max(Self.slowest, before.map { Int((Double($0 * push.first) / 100).rounded()) } ?? start))
    }

    private func faster(_ push: Push) -> Int {
        let step = Double(tempo * push.faster) / 100, next = max(tempo + 1, Int((Double(tempo) + step).rounded()))
        guard let before, next > before else { return min(Self.fastest, next) }
        // Not in one leap over what was clean before.
        return min(Self.fastest, tempo < before ? before : max(tempo + 1, Int((Double(tempo) + step / 2).rounded())))
    }

    private func slower(_ push: Push) -> Int { max(Self.slowest, min(tempo - 1, Int((Double(tempo) / (1 + Double(push.faster) / 100)).rounded()))) }

    /// Counts one time through it, and says how it goes on. `most`: faster than that it need not be.
    mutating func count(_ turn: Turn, _ push: Push, most: Int = fastest) -> String {
        let now = tempo
        if turn == .doubtful, push.confirms, !isDoubtful {
            isDoubtful = true
            return "\(now) once more, to be certain"
        }
        isDoubtful = false
        guard let limit else {
            if turn == .clean {
                clean = now
                if now >= min(most, Self.fastest) {
                    isOver = true
                    return "clean at \(now), as fast as it has to be: put away until tomorrow"
                }
                tempo = min(most, faster(push))
                return "clean at \(now), now \(tempo)"
            }
            (limit, left) = (now, max(1, push.again))
            tempo = clean ?? slower(push)
            return "\(now) is the limit today, back to \(tempo)"
        }
        if turn == .clean {
            (clean, left) = (now, left - 1)
            isOver = left <= 0
            return isOver ? "clean at \(now), before the limit of \(limit): put away until tomorrow" : "clean at \(now), \(left) more"
        }
        // It has to be clean at the end: slower until it is.
        (tempo, left) = (slower(push), max(1, push.again))
        isOver = tempo == now
        return "not clean at \(now), back to \(tempo)"
    }
}

/// How fast each exercise and each passage was clean, in quarter notes a minute, and which are put away today.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }

    static let shared = Speeds()
    private(set) var best: [String: Best]
    /// The last day of each.
    private(set) var climbs: [String: Climb]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!, to: .now).day! }
    @ObservationIgnored private let isKept: Bool

    init(isKept: Bool = true) {
        func saved<Value: Decodable>(_ key: String) -> [String: Value] { !isKept ? [:] : UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Value].self, from: $0) } ?? [:] }
        (self.isKept, best, climbs) = (isKept, saved("speeds"), saved("climbs"))
    }

    /// It was put away today: it comes again tomorrow.
    func rests(_ id: String) -> Bool { climbs[id].map { $0.isOver && $0.day == today() } ?? false }

    /// Where it stands today: at the beginning, or where it was broken off. `start`: the tempo of the very first time.
    func climb(_ id: String, start: Int, _ push: Push) -> Climb {
        let last = climbs[id]
        if let last, last.day == today() { return last }
        return Climb(day: today(), start: start, before: last?.clean ?? last?.before ?? best[id]?.tempo, push)
    }

    /// Whether it was never clean as fast before.
    func keep(_ climb: Climb, of id: String, clean tempo: Int?) -> Bool {
        climbs[id] = climb
        let isBest = tempo ?? 0 > best[id]?.tempo ?? 0
        if isBest { best[id] = Best(tempo: tempo!, at: .now) }
        if isKept {
            UserDefaults.standard.set(try? JSONEncoder().encode(climbs), forKey: "climbs")
            if isBest { UserDefaults.standard.set(try? JSONEncoder().encode(best), forKey: "speeds") }
        }
        return isBest
    }
}
