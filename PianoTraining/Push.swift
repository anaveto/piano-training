import Foundation
import Observation

/// How the speed of an exercise is pushed. It begins slowly and goes through all its keys at one tempo; while all are clean it comes
/// faster. The first tempo with a mistake is the limit of the day, a wall. The keys that had one are then played by themselves, from a
/// slower tempo back up to the one before the wall. After that the exercise rests until the next day. On the days that follow it is only
/// these keys, until each of them is clean at its wall; then all keys come back, to find the next one.
struct Push: Codable, Equatable {
    /// Where it begins: per cent of the tempo at which all keys were clean the last time.
    var first = 87
    /// Per cent faster after a clean round; twice as much on the first day, and up to what was clean before.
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

    static let slowest = 20

    let day: Int
    /// The keys in their order; one alone for a passage.
    let keys: [Int]
    /// At which tempo each of them was clean the last time.
    let before: [Int: Int]
    /// The tempos at which these keys failed on a day before: today it is only about them.
    let walls: [Int: Int]
    /// Faster than that it need not be.
    let most: Int
    /// Notes to a beat where the tempo is that of the notes.
    var per = 1
    /// Quarter notes a minute, in the automatic mode of Technique notes a minute, of the next time.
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
    init(day: Int, keys: [Int], start: Int, before: [Int: Int] = [:], walls: [Int: Int] = [:], most: Int = 400, _ push: Push) {
        let keys = walls.isEmpty ? keys : keys.filter { walls[$0] != nil }
        (self.day, self.keys, self.before, self.walls, self.most, queue) = (day, keys, before, walls.mapValues { min($0, most) }, most, keys)
        tempo = min(most, max(Self.slowest, start))
        if !walls.isEmpty { begin(push) } else if let last = before.values.min() { tempo = min(most, max(Self.slowest, Int((Double(last * push.first) / 100).rounded()))) }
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
        let before = top == nil ? before.values.min() : queue.first.flatMap { self.before[$0] }, step = before == nil && top == nil || tempo < before ?? 0 ? 2 * push.faster : push.faster, next = max(tempo + 1, Int((Double(tempo) * (1 + Double(step) / 100)).rounded()))
        // Not in one leap over what was clean before.
        if let before, tempo < before, next > before { return before }
        return next
    }

    private func slower(_ tempo: Int, _ share: Double) -> Int { max(Self.slowest, min(tempo - 1, Int((Double(tempo) * share).rounded()))) }

    /// Counts one time through it, and says how it goes on. `name`: of a key.
    mutating func count(_ turn: Turn, _ push: Push, name: (Int) -> String = { _ in "" }) -> String {
        guard !isOver, let key = queue.first else { return "" }
        let now = tempo
        if turn == .doubtful, push.confirms, !isDoubtful {
            isDoubtful = true
            return "\(say(now)) once more, to be certain"
        }
        // A slip at a tempo that was clean on a day before is no wall yet.
        if turn == .mistake, push.confirms, !isDoubtful, let before = before[key], now <= before {
            isDoubtful = true
            return "\(say(now)) once more: \(say(before)) was clean before"
        }
        isDoubtful = false
        if turn == .clean { reached[key] = now }
        if let top { return alone(turn == .clean, key, top, push, name) }

        let all = keys.count > 2 ? " in all \(keys.count) keys" : keys.count == 2 ? " in both keys" : ""
        if turn != .clean {
            if clean == nil, 2 * (failed.count + 1) > keys.count - queue.count + 1 {
                // The first time through, and more keys fail than not: it began too fast. What was clean before stays so.
                limit = min(limit ?? now, now)
                (tempo, queue, failed) = (slower(now, 0.85), keys, [])
                if tempo < now { return "not clean at \(say(now)), too fast to begin with: now \(say(tempo))" }
                isOver = true
                return "not clean at \(say(now)): put away until tomorrow"
            }
            limit = now
            if keys.count == 1, let clean {
                // It came up just now: back before the limit at once.
                (top, tempo, left, way) = (clean, clean, max(1, push.again), nil)
                return "\(say(now)) is the limit today, back to \(say(clean))"
            }
            failed.append(key)
        }
        queue.removeFirst()
        guard queue.isEmpty else { return turn == .clean ? "clean at \(say(now))" : "\(say(now)) is the wall today" }
        guard failed.isEmpty else {
            // At the first tempo already: these keys come up to somewhat less, the others were fine.
            if clean == nil { clean = slower(now, 100 / Double(100 + push.faster)) }
            queue = failed
            begin(push)
            return "\(say(now)) is the wall today: \(Self.list(failed.map(name))) alone now, from \(say(tempo)) up to \(say(clean!))"
        }
        clean = now
        let next = min(most, faster(push))
        if now >= most {
            isOver = true
            return "clean\(all) at \(say(now)), as fast as it has to be: put away until tomorrow"
        }
        if let limit, next >= limit {
            if keys.count == 1, push.again > 1 {
                (queue, top, left) = (keys, now, push.again - 1)
                return "clean at \(say(now)), \(left) more"
            }
            isOver = true
            return "clean\(all) at \(say(now)), before the limit of \(say(limit)): put away until tomorrow"
        }
        (tempo, queue) = (next, keys)
        return "clean\(all) at \(say(now)), now \(say(next))"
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
            if tempo < now { return "\(own)not clean at \(say(now)), back to \(say(tempo))" }
            // As slow as it can be: another day.
            return done("\(own)not clean at \(say(now))", push, name)
        }
        way = now
        if now < top {
            tempo = min(top, faster(push))
            return "\(own)clean at \(say(now)), now \(say(tempo))"
        }
        left -= 1
        return left > 0 ? "\(own)clean at \(say(now)), \(left) more" : done("\(own)clean at \(say(now))", push, name)
    }

    /// On to the next key that had a mistake, or away with it until tomorrow.
    private mutating func done(_ text: String, _ push: Push, _ name: (Int) -> String) -> String {
        let key = queue.removeFirst(), text = text + (walls[key].map { reached[key] ?? 0 >= $0 ? ", past the wall" : "" } ?? "")
        guard let next = queue.first else {
            isOver = true
            // Tomorrow it is only about the keys whose wall stands.
            let stand = keys.count > 1 || !walls.isEmpty ? keys.filter { self.stand[$0] != nil } : []
            return text + (keys.count == 1 && walls.isEmpty ? limit.map { ", before the limit of \(say($0))" } ?? "" : "") + ": put away until tomorrow" + (stand.isEmpty ? walls.isEmpty ? "" : ", then all keys again" : ", then \(Self.list(stand.map(name))) again")
        }
        begin(push)
        return "\(text); \(name(next)) alone now, from \(say(tempo)) up to \(say(top!))"
    }

    /// The tempo of the beat.
    func say(_ tempo: Int) -> Int { Int((Double(tempo) / Double(max(1, per))).rounded()) }

    static func list(_ names: [String]) -> String { names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " and " + names.last! }
}

/// How fast each exercise and each passage was clean, in quarter notes a minute, and which are put away today.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }
    /// What was clean in a key at the end of its last day, and whether it was put away then.
    struct Last: Codable, Equatable { var tempo: Int, day: Int, isOver: Bool }

    /// An exercise of the automatic mode, over the days: at which tempo all its keys were clean after each of its last turns, whether it is
    /// done, and when it comes back.
    struct Record: Codable, Equatable { var turns: [Int] = [], isDone = false, due = 0, gap = 0 }

    /// The checks set one that is not kept.
    static var shared = Speeds()
    /// By the exercise and the key, "major:run:2o4:7".
    private(set) var best: [String: Best]
    private(set) var last: [String: Last]
    /// By the exercise: how far it is today.
    private(set) var climbs: [String: Climb]
    /// By the exercise: the keys that failed, and at which tempo.
    private(set) var walls: [String: [Int: Int]]
    private(set) var records: [String: Record]
    /// By the exercise and the key: the places at which it went wrong the last times, a note of an exercise or a bar of a passage, and in which hand.
    private(set) var spots: [String: [[Int]]]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Calendar.current.dateComponents([.day], from: DateComponents(calendar: .current, year: 2026, month: 1, day: 1).date!, to: .now).day! }
    @ObservationIgnored private let isKept: Bool

    init(isKept: Bool = true) {
        func saved<Value: Decodable>(_ key: String) -> [String: Value] { !isKept ? [:] : UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Value].self, from: $0) } ?? [:] }
        (self.isKept, best, last, climbs, walls, records, spots) = (isKept, saved("speeds"), saved("lastSpeeds"), saved("climbs"), saved("walls"), saved("records"), saved("spots"))
    }

    /// It was put away today in this key: it comes again tomorrow.
    func rests(_ id: String, _ key: Int) -> Bool { last["\(id):\(key)"].map { $0.isOver && $0.day == today() } ?? false }

    /// The same exercise was put away today, also in another training: "major:run" of the automatic mode is "major:run:2o4" by itself.
    func restsAnywhere(_ id: String) -> Bool { climbs.contains { ($0.key == id || $0.key.hasPrefix(id + ":") || id.hasPrefix($0.key + ":")) && $0.value.isOver && $0.value.day == today() } }

    /// Where it stands today: at the beginning, or where it was broken off; nothing if it is put away in all these keys. `start`: the tempo of the very first time.
    func climb(_ id: String, _ keys: [Int], start: Int, most: Int = 400, _ push: Push) -> Climb? {
        let open = keys.filter { !rests(id, $0) }, wall = walls[id, default: [:]].filter { open.contains($0.key) }
        if let own = climbs[id], own.day == today(), !own.isOver, own.keys == (own.walls.isEmpty ? open : open.filter { own.walls[$0] != nil }) { return own }
        // The other keys rest as long as one of them has its wall, and on the day on which the last one got past it.
        if open.isEmpty || climbs[id].map({ $0.day == today() && $0.isOver && !$0.walls.isEmpty }) == true || wall.isEmpty && keys.contains(where: { walls[id]?[$0] != nil }) { return nil }
        let before = Dictionary(uniqueKeysWithValues: open.compactMap { key in (last["\(id):\(key)"]?.tempo ?? best["\(id):\(key)"]?.tempo).map { (key, $0) } })
        return Climb(day: today(), keys: open, start: start, before: before, walls: wall, most: most, push)
    }

    /// How much of an exercise is there, 0 to 1: how near each key is to the tempo that is wanted, one that was not played yet by the tempo that
    /// is expected. Once it is done it fades while it is overdue.
    func share(_ id: String, _ keys: [Int], goal: Int, expected: Double = 0) -> Double {
        if let record = records[id], record.isDone { return pow(2, -Double(max(0, today() - record.due)) / Double(2 * max(1, record.gap))) }
        return keys.reduce(0) { $0 + min(1, (last["\(id):\($1)"].map { Double($0.tempo) } ?? expected) / Double(goal)) } / Double(max(1, keys.count))
    }

    /// An exercise of the automatic mode was put away: is it done, stuck, or on its way? `gaps`: the days until it comes back once it is done, at first,
    /// by how much they grow, and the most. `stuck`: after so many turns that brought nothing it rests for so many days. `enough`: at this tempo already
    /// it makes room for others and comes back after such a gap.
    func settle(_ id: String, _ keys: [Int], goal: Int, enough: Int? = nil, gaps: (first: Int, growth: Double, most: Int), stuck: (turns: Int, days: Int)) {
        var record = records[id] ?? Record()
        let reached = keys.map { last["\(id):\($0)"]?.tempo ?? 0 }.min() ?? 0, walls = walls[id]?.count ?? 0
        let longer = record.gap > 0 ? min(gaps.most, max(record.gap + 1, Int((Double(record.gap) * gaps.growth).rounded()))) : gaps.first
        if reached >= goal, walls == 0 {
            record.gap = record.isDone ? longer : gaps.first
            (record.isDone, record.turns) = (true, [])
        } else if let enough, reached >= enough {
            (record.isDone, record.gap, record.turns) = (false, longer, [])
        } else {
            (record.isDone, record.gap) = (false, 0)
            record.turns = (record.turns + [keys.reduce(0) { $0 + (last["\(id):\($1)"]?.tempo ?? 0) } / max(1, keys.count)]).suffix(stuck.turns + 1)
            if stuck.turns > 0, record.turns.count > stuck.turns, Double(record.turns.last!) < 1.05 * Double(record.turns.first!) { (record.turns, record.gap) = ([record.turns.last!], stuck.days) }
        }
        record.due = today() + max(1, record.gap)
        records[id] = record
        if isKept { UserDefaults.standard.set(try? JSONEncoder().encode(records), forKey: "records") }
    }

    /// The check-up passed it at this tempo.
    func take(_ id: String, _ keys: [Int], tempo: Int, due: Int) {
        for key in keys where last["\(id):\(key)"] == nil { last["\(id):\(key)"] = Last(tempo: tempo, day: 0, isOver: false) }
        records[id] = Record(due: due)
        keepRecords()
        if isKept { UserDefaults.standard.set(try? JSONEncoder().encode(last), forKey: "lastSpeeds") }
    }

    // MARK: A smaller part

    func note(_ places: [(place: Int, hand: Int)], of id: String, _ key: Int) {
        guard !places.isEmpty else { return }
        spots["\(id):\(key)"] = ((spots["\(id):\(key)"] ?? []) + places.map { [$0.place, $0.hand] }).suffix(30)
        if isKept { UserDefaults.standard.set(try? JSONEncoder().encode(spots), forKey: "spots") }
    }

    /// Where it goes wrong most, in this key or in all of them, with the notes beside it; and in which hand, if nearly always in the same.
    func spot(_ id: String, _ key: Int? = nil) -> (place: Int, hand: Int)? {
        let own = key.flatMap { spots["\(id):\($0)"] } ?? spots.filter { $0.key.hasPrefix(id + ":") }.flatMap(\.value)
        guard !own.isEmpty else { return nil }
        func count(_ place: Int) -> Int { own.reduce(0) { $0 + (abs($1[0] - place) < 2 ? 1 : 0) + ($1[0] == place ? 1 : 0) } }
        let right = Double(own.filter { $0[1] == 0 }.count) / Double(own.count)
        return (Set(own.map { $0[0] }).sorted().max { count($0) < count($1) }!, right > 0.8 ? 0 : right < 0.2 ? 1 : 2)
    }

    /// Whether the last turns of it, so many, brought nothing.
    func isStuck(_ id: String, _ turns: Int) -> Bool {
        guard turns > 0, let own = records[id], !own.isDone, own.turns.count > turns else { return false }
        return Double(own.turns.last!) < 1.05 * Double(own.turns[own.turns.count - 1 - turns])
    }

    /// A smaller part of it comes in its place from tomorrow on.
    func shorten(_ id: String) {
        records[id + "~part"] = Record(due: today() + 1)
        keepRecords()
    }

    /// The whole of it again: tomorrow, or after a rest.
    func lengthen(_ id: String, after days: Int = 1) {
        let part = id + "~part"
        (records[part], climbs[part], walls[part]) = (nil, nil, nil)
        last = last.filter { !$0.key.hasPrefix(part + ":") }
        spots = spots.filter { !$0.key.hasPrefix(id + ":") }
        var own = records[id] ?? Record()
        (own.turns, own.due) = (own.turns.suffix(1), today() + days)
        records[id] = own
        keepRecords()
        guard isKept else { return }
        for (value, key) in [(try? JSONEncoder().encode(last), "lastSpeeds"), (try? JSONEncoder().encode(climbs), "climbs"), (try? JSONEncoder().encode(walls), "walls"), (try? JSONEncoder().encode(spots), "spots")] { UserDefaults.standard.set(value, forKey: key) }
    }

    private func keepRecords() { if isKept { UserDefaults.standard.set(try? JSONEncoder().encode(records), forKey: "records") } }

    /// What was deleted begins from the start if it comes again. `gone`: asked of the name of the exercise, without a key.
    func forget(_ gone: (String) -> Bool) {
        func name(_ id: String) -> String { String(id.prefix { $0 != "~" }) }
        func own(_ id: String) -> String { id.split(separator: ":").dropLast().joined(separator: ":") }
        (best, last) = (best.filter { !gone(name(own($0.key))) }, last.filter { !gone(name(own($0.key))) })
        (climbs, walls, records) = (climbs.filter { !gone(name($0.key)) }, walls.filter { !gone(name($0.key)) }, records.filter { !gone(name($0.key)) })
        guard isKept else { return }
        func save(_ value: some Encodable, _ key: String) { UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key) }
        save(best, "speeds"); save(last, "lastSpeeds"); save(climbs, "climbs"); save(walls, "walls"); save(records, "records")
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
