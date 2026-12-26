import Foundation
import Observation

/// How the speed of an exercise is pushed. It begins slowly and goes through all its keys at one tempo; while all are clean it comes
/// faster. The first tempo with a mistake is the limit of the day, a wall. The keys that had one are then played by themselves, from a
/// slower tempo back up to the one before the wall. After that the exercise rests until the next day. On the days that follow it is only
/// these keys, until each of them is clean at its wall; then all keys come back, to find the next one.
struct Push: Codable, Equatable {
    /// Where it begins: per cent of the tempo at which all keys were clean the last time.
    var first = 75
    /// Per cent faster after a clean round; twice as much on the first day.
    var faster = 8
    /// Where a key that had a mistake begins by itself: per cent of the limit.
    var alone = 75
    /// Clean ones at the tempo before the limit.
    var again = 2
    /// One beat that is only slightly uneven, as trained pianists have them too: the same once more decides.
    var confirms = true
}

/// The way of one exercise through a day.
struct Climb: Codable, Equatable {
    enum Turn { case clean, doubtful, mistake }

    static let slowest = 20, fastest = 400

    let day: Int
    /// The keys in their order; one alone for a passage.
    let keys: [Int]
    /// At which tempo each of them was clean the last time.
    let before: [Int: Int]
    /// The tempos at which these keys failed on a day before: today it is only about them.
    let walls: [Int: Int]
    /// Quarter notes a minute, of the next time.
    private(set) var tempo: Int
    /// The keys still to come at this tempo, and those that had a mistake at it.
    private(set) var queue: [Int]
    private(set) var failed: [Int] = []
    /// The tempo at which all keys were clean today, and the one with the first mistake.
    private(set) var clean: Int?
    private(set) var limit: Int?
    /// At which tempo each key was clean the last time today.
    private(set) var reached: [Int: Int] = [:]
    /// A key by itself: up to which tempo, how many clean ones are to come there, and what was clean on the way.
    private(set) var top: Int?
    private(set) var left = 0
    private var way: Int?
    /// It was not certain at this tempo.
    private(set) var isDoubtful = false
    /// Put away until the next day.
    private(set) var isOver = false

    /// `start`: the tempo of the very first time.
    init(day: Int, keys: [Int], start: Int, before: [Int: Int] = [:], walls: [Int: Int] = [:], _ push: Push) {
        let keys = walls.isEmpty ? keys : keys.filter { walls[$0] != nil }
        (self.day, self.keys, self.before, self.walls, queue) = (day, keys, before, walls, keys)
        tempo = min(Self.fastest, max(Self.slowest, start))
        if !walls.isEmpty { begin(push) } else if let last = before.values.min() { tempo = max(Self.slowest, Int((Double(last * push.first) / 100).rounded())) }
    }

    /// The next key by itself: after a wall of today up to the tempo before it, on a later day up to the wall.
    private mutating func begin(_ push: Push) {
        guard let key = queue.first else { return }
        (left, way) = (max(1, push.again), nil)
        if let wall = walls[key] {
            (top, tempo) = (wall, min(wall, max(Self.slowest, Int((Double((before[key] ?? wall) * push.first) / 100).rounded()))))
        } else if let limit, let clean { (top, tempo) = (clean, min(clean, slower(limit, Double(push.alone) / 100))) }
    }

    /// What is played next.
    var key: Int { queue.first ?? keys[0] }
    /// The keys that had a mistake are played by themselves.
    var isAlone: Bool { top != nil }
    /// The walls that stand after today: of the keys that failed, and of those that are not past theirs.
    var stand: [Int: Int] { walls.filter { reached[$0.key] ?? 0 < $0.value }.merging(limit.map { limit in failed.map { ($0, limit) } } ?? []) { $1 } }

    private func faster(_ push: Push) -> Int {
        let before = before.values.min(), step = before == nil && top == nil ? 2 * push.faster : push.faster, next = max(tempo + 1, Int((Double(tempo) * (1 + Double(step) / 100)).rounded()))
        // Not in one leap over what was clean before.
        if top == nil, let before, tempo < before, next > before { return before }
        return next
    }

    private func slower(_ tempo: Int, _ share: Double) -> Int { max(Self.slowest, min(tempo - 1, Int((Double(tempo) * share).rounded()))) }

    /// Counts one time through it, and says how it goes on. `most`: faster than that it need not be. `name`: of a key.
    mutating func count(_ turn: Turn, _ push: Push, most: Int = fastest, name: (Int) -> String = { _ in "" }) -> String {
        guard !isOver, let key = queue.first else { return "" }
        let now = tempo, most = min(most, Self.fastest)
        if turn == .doubtful, push.confirms, !isDoubtful {
            isDoubtful = true
            return "\(now) once more, to be certain"
        }
        isDoubtful = false
        if turn == .clean { reached[key] = now }
        if let top { return alone(turn == .clean, key, top, push, name) }

        let all = keys.count > 2 ? " in all \(keys.count) keys" : keys.count == 2 ? " in both keys" : ""
        if turn != .clean {
            guard let clean else {
                // Not even the first time through all keys: it began too fast. What was clean before stays so.
                limit = min(limit ?? now, now)
                tempo = slower(now, 0.85)
                if tempo < now { return "not clean at \(now), too fast to begin with: now \(tempo)" }
                isOver = true
                return "not clean at \(now): put away until tomorrow"
            }
            limit = now
            if keys.count == 1 {
                // It came up just now: back before the limit at once.
                (top, tempo, left, way) = (clean, clean, max(1, push.again), nil)
                return "\(now) is the limit today, back to \(clean)"
            }
            failed.append(key)
        }
        queue.removeFirst()
        guard queue.isEmpty else { return turn == .clean ? "clean at \(now)" : "\(now) is the wall today" }
        guard failed.isEmpty else {
            queue = failed
            begin(push)
            return "\(now) is the wall today: \(Self.list(failed.map(name))) alone now, from \(tempo) up to \(clean!)"
        }
        clean = now
        let next = min(most, faster(push))
        if now >= most {
            isOver = true
            return "clean\(all) at \(now), as fast as it has to be: put away until tomorrow"
        }
        if let limit, next >= limit {
            if keys.count == 1, push.again > 1 {
                (queue, top, left) = (keys, now, push.again - 1)
                return "clean at \(now), \(left) more"
            }
            isOver = true
            return "clean\(all) at \(now), before the limit of \(limit): put away until tomorrow"
        }
        (tempo, queue) = (next, keys)
        return "clean\(all) at \(now), now \(next)"
    }

    /// A key by itself. A mistake on the way up is a limit as well: no faster than what was clean before it.
    private mutating func alone(_ isClean: Bool, _ key: Int, _ top: Int, _ push: Push, _ name: (Int) -> String) -> String {
        let now = tempo, own = keys.count == 1 || name(key).isEmpty ? "" : name(key) + " "
        guard isClean else {
            if let way, way < now { (self.top, tempo) = (way, way) } else {
                tempo = slower(now, 0.85)
                self.top = max(tempo, min(top, slower(now, 100 / Double(100 + push.faster))))
            }
            left = max(1, push.again)
            if tempo < now { return "\(own)not clean at \(now), back to \(tempo)" }
            // As slow as it can be: another day.
            return done("\(own)not clean at \(now)", push, name)
        }
        way = now
        if now < top {
            tempo = min(top, faster(push))
            return "\(own)clean at \(now), now \(tempo)"
        }
        left -= 1
        return left > 0 ? "\(own)clean at \(now), \(left) more" : done("\(own)clean at \(now)", push, name)
    }

    /// On to the next key that had a mistake, or away with it until tomorrow.
    private mutating func done(_ text: String, _ push: Push, _ name: (Int) -> String) -> String {
        let key = queue.removeFirst(), text = text + (walls[key].map { reached[key] ?? 0 >= $0 ? ", past the wall" : "" } ?? "")
        guard let next = queue.first else {
            isOver = true
            // Tomorrow it is only about the keys whose wall stands.
            let stand = keys.count > 1 || !walls.isEmpty ? keys.filter { self.stand[$0] != nil } : []
            return text + (keys.count == 1 && walls.isEmpty ? limit.map { ", before the limit of \($0)" } ?? "" : "") + ": put away until tomorrow" + (stand.isEmpty ? walls.isEmpty ? "" : ", then all keys again" : ", then \(Self.list(stand.map(name))) again")
        }
        begin(push)
        return "\(text); \(name(next)) alone now, from \(tempo) up to \(top!)"
    }

    static func list(_ names: [String]) -> String { names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " and " + names.last! }
}

/// How fast each exercise and each passage was clean, in quarter notes a minute, and which are put away today.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }
    /// What was clean in a key at the end of its last day, and whether it was put away then.
    struct Last: Codable, Equatable { var tempo: Int, day: Int, isOver: Bool }

    static let shared = Speeds()
    /// By the exercise and the key, "major:run:2o4:7".
    private(set) var best: [String: Best]
    private(set) var last: [String: Last]
    /// By the exercise: how far it is today.
    private(set) var climbs: [String: Climb]
    /// By the exercise: the keys that failed, and at which tempo.
    private(set) var walls: [String: [Int: Int]]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!, to: .now).day! }
    @ObservationIgnored private let isKept: Bool

    init(isKept: Bool = true) {
        func saved<Value: Decodable>(_ key: String) -> [String: Value] { !isKept ? [:] : UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Value].self, from: $0) } ?? [:] }
        (self.isKept, best, last, climbs, walls) = (isKept, saved("speeds"), saved("lastSpeeds"), saved("climbs"), saved("walls"))
    }

    /// It was put away today in this key: it comes again tomorrow.
    func rests(_ id: String, _ key: Int) -> Bool { last["\(id):\(key)"].map { $0.isOver && $0.day == today() } ?? false }

    /// Where it stands today: at the beginning, or where it was broken off; nothing if it is put away in all these keys. `start`: the tempo of the very first time.
    func climb(_ id: String, _ keys: [Int], start: Int, _ push: Push) -> Climb? {
        let open = keys.filter { !rests(id, $0) }, wall = walls[id, default: [:]].filter { open.contains($0.key) }
        if let own = climbs[id], own.day == today(), !own.isOver, own.keys == (own.walls.isEmpty ? open : open.filter { own.walls[$0] != nil }) { return own }
        // The other keys rest as long as one of them has its wall, and on the day on which the last one got past it.
        if open.isEmpty || climbs[id].map({ $0.day == today() && $0.isOver && !$0.walls.isEmpty }) == true || wall.isEmpty && keys.contains(where: { walls[id]?[$0] != nil }) { return nil }
        let before = Dictionary(uniqueKeysWithValues: open.compactMap { key in (last["\(id):\(key)"]?.tempo ?? best["\(id):\(key)"]?.tempo).map { (key, $0) } })
        return Climb(day: today(), keys: open, start: start, before: before, walls: wall, push)
    }

    /// Keeps where it stands. `clean`: the key and the tempo that were clean just now; whether that was never so fast before.
    func keep(_ climb: Climb, of id: String, clean: (key: Int, tempo: Int)?) -> Bool {
        climbs = climbs.filter { $0.value.day == climb.day }
        climbs[id] = climb
        for key in climb.keys {
            guard let tempo = climb.reached[key] ?? climb.before[key] ?? (climb.isOver ? Climb.slowest : nil) else { continue }
            last["\(id):\(key)"] = Last(tempo: tempo, day: climb.day, isOver: climb.isOver)
        }
        // A wall stands until its key is past it.
        for key in climb.keys { walls[id, default: [:]][key] = climb.stand[key] }
        if walls[id]?.isEmpty == true { walls[id] = nil }
        var isBest = false
        if let clean, clean.tempo > best["\(id):\(clean.key)"]?.tempo ?? 0 {
            best["\(id):\(clean.key)"] = Best(tempo: clean.tempo, at: .now)
            isBest = true
        }
        if isKept {
            UserDefaults.standard.set(try? JSONEncoder().encode(climbs), forKey: "climbs")
            UserDefaults.standard.set(try? JSONEncoder().encode(last), forKey: "lastSpeeds")
            UserDefaults.standard.set(try? JSONEncoder().encode(walls), forKey: "walls")
            if isBest { UserDefaults.standard.set(try? JSONEncoder().encode(best), forKey: "speeds") }
        }
        return isBest
    }
}
