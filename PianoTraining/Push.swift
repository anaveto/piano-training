import Foundation
import Observation

/// How the speed of an exercise is pushed. It begins slowly and goes through all its keys at one tempo; while all are clean it comes
/// faster. The first tempo with a mistake is the limit of the day, a wall. The keys that had one are then played by themselves, from a
/// slower tempo back up to the one before the wall. After that the exercise rests until the next day. On the days that follow it is only
/// these keys, until each of them is clean at its wall; then all keys come back, to find the next one. A mistake at a tempo that was clean before
/// ends the day too, but it is a slip and no limit, unless many come in a row. Where already the first tempo is too fast, it falls step by step
/// to one that is clean, and stays there. An exercise that was never played has more than one try at its first tempo. As it goes, its keys open one after the
/// other there: the first one that does not go is played by itself, and those after it come once it does.
struct Push: Codable, Equatable {
    /// The very first time: beats a minute, for who is faster than that by far `begins` of the tempo that is expected; and how often a key is tried there before a mistake
    /// makes it slower.
    var firstTempo = 60
    var tries = 2
    /// Where the next day begins: per cent of the limit of the day before.
    var begins = 60
    /// Per cent faster after a clean round; twice as much up to what was clean before.
    var faster = 8
    /// Where a key that had a mistake begins by itself: per cent of the limit.
    var alone = 75
    /// Clean ones at the tempo before the limit.
    var again = 2
    /// Clean ones more at the tempo that was found from a start that was too fast.
    var fallen = 4
    /// So many slips of a key in a row, at tempos that were clean on days before, are no slips any more.
    var slips = 6

    /// What is new begins at the first tempo, `first` of it, or as a later day does where that is faster. `expected`: what a check-up, or others of its kind, let expect.
    func first(_ first: Double, expected: Double) -> Double { max(first, expected * Double(begins) / 100) }
}

/// The way of one exercise through a day.
struct Climb: Codable, Equatable {
    enum Turn { case clean, mistake }

    static let slowest = 20

    let day: Int
    /// The keys in their order; one alone for a passage.
    private(set) var keys: [Int]
    /// These keys are new. When all of them went at the first tempo, the day goes on where they are all that the exercise has and a day holds them.
    let opens: Bool?, goesOn: Bool?
    /// New, and by what was found so far it goes at this tempo.
    let known: Int?
    /// At which tempo each of them was clean the last time, and where its last mistake was.
    let before: [Int: Int]
    let limits: [Int: Int]?
    /// The tempos at which these keys failed on a day before: today it is only about them.
    let walls: [Int: Int]
    /// Those of them that lie above what the whole may have while a place of it is worked on (Wall.most): they stand on.
    private var held: [Int: Int]?
    /// The tempos at which a key slipped, today and on the days before: it was not clean there although it had been that fast, and not since either.
    private(set) var slips: [Int: [Int]]?
    /// So many of them in a row are no slips any more; none in a climb that an earlier version saved.
    private var slipsMost: Int?
    /// Faster than that it need not be.
    let most: Int
    /// The very first time: how many tries each key has at the first tempo, and how many were not clean.
    let tries: Int?
    private var tried: [Int: Int]?
    /// Notes to a beat where the tempo is that of the notes; quarter notes to a beat where that is a dotted one.
    var per = 1.0
    /// Quarter notes a minute, in the automatic mode of Technique notes a minute, of the next time.
    private(set) var tempo: Int
    /// The keys still to come at this tempo, and those that had a mistake at it.
    private(set) var queue: [Int]
    private(set) var failed: [Int] = []
    /// The tempo at which all keys were clean today, and the one with the first mistake.
    private(set) var clean: Int?
    private(set) var limit: Int?
    /// At which tempo each key was clean the last time today, the fastest of these, and the slowest from there on at which it had a mistake: a fall below
    /// what was clean is no limit.
    private(set) var reached: [Int: Int] = [:]
    private(set) var fastest: [Int: Int]?
    private(set) var missed: [Int: Int]?
    /// A key by itself: up to which tempo, how many clean ones are to come there, and what was clean on the way.
    private(set) var top: Int?
    private(set) var left = 0
    private var way: Int?
    /// It began too fast: the tempo at which the next key begins by itself, and how many clean ones this key needs where it is clean.
    private var fallen: Int?
    private var needs: Int?
    /// How far a key by itself was when another one went before it.
    private struct Alone: Codable, Equatable { let top: Int, tempo: Int, left: Int, way: Int?, needs: Int? }
    private var kept: [Int: Alone]?
    /// Put away until the next day.
    private(set) var isOver = false

    /// `start`: the tempo of the very first time. `isNew`: that is now. `opens`: the keys are new and come one after the other as long as they go.
    init(day: Int, keys: [Int], start: Int, opens: Bool = false, goesOn: Bool = false, known: Int? = nil, before: [Int: Int] = [:], limits: [Int: Int] = [:], walls: [Int: Int] = [:], slips: [Int: [Int]] = [:], most: Int = 400, holds: Bool = false, isNew: Bool = false, _ push: Push) {
        let keys = walls.isEmpty ? keys : keys.filter { walls[$0] != nil }
        (tries, slipsMost, self.opens, self.goesOn) = (isNew ? push.tries : nil, push.slips, opens, goesOn)
        self.known = known.map { max(Self.slowest, $0) }
        (self.day, self.keys, self.before, self.limits, self.walls, self.slips, self.most, queue) = (day, keys, before, limits, walls.mapValues { min($0, most) }, slips, most, keys)
        if holds { held = walls.filter { $0.value > most } }
        tempo = min(most, max(Self.slowest, start))
        if !walls.isEmpty { begin(push) } else if let last = keys.compactMap(found).min() { tempo = begins(last, push) }
    }

    /// For the log, as it begins.
    var account: String {
        func list(_ all: [Int: Int]) -> String { all.sorted { $0.key < $1.key }.map { "\($0.key) at \($0.value)" }.joined(separator: " ") }
        return (["at \(tempo) of \(most == 400 ? "any" : "\(most)") in \(keys.count) keys"] + [tries.map { "new, \($0) tries" }, before.isEmpty ? nil : "clean before: " + list(before), limits?.isEmpty != false ? nil : "mistakes before: " + list(limits!),
                                                                                                  walls.isEmpty ? nil : "walls: " + list(walls), clean.map { "goes on, clean today at \($0)" }].compactMap { $0 }).joined(separator: "; ")
    }

    /// The limit of a key on the day before; one that is past it by now counts by what was clean.
    private func found(_ key: Int) -> Int? { [limits?[key], before[key]].compactMap { $0 }.max() }
    private func begins(_ limit: Int, _ push: Push) -> Int { min(most, max(Self.slowest, Int((Double(limit * push.begins) / 100).rounded()))) }

    /// The next key by itself: after a wall of today up to the tempo before it, on a later day up to the wall.
    private mutating func begin(_ push: Push) {
        guard let key = queue.first else { return }
        if let own = kept?.removeValue(forKey: key) { return (top, tempo, left, way, needs) = (own.top, own.tempo, own.left, own.way, own.needs) }
        (left, way, needs) = (max(1, push.again), nil, nil)
        if let fallen { fall(to: fallen, push) } else if let wall = walls[key] {
            (top, tempo) = (wall, min(wall, begins(found(key) ?? wall, push)))
        } else if let limit, let clean { (top, tempo) = (clean, min(clean, slower(limit, Double(push.alone) / 100))) }
    }

    // MARK: What stands on the page

    /// It is played first: a key that is still to come today has its turn now, and the one that was at work goes on after it.
    private mutating func turn(to key: Int, _ push: Push) {
        guard !isOver, key != queue.first, let index = queue.firstIndex(of: key) else { return }
        if let top, let own = queue.first { kept = (kept ?? [:]).merging([own: Alone(top: top, tempo: tempo, left: left, way: way, needs: needs)]) { $1 } }
        queue.remove(at: index)
        queue.insert(key, at: 0)
        if isAlone { begin(push) }
    }

    /// The climb when this key is played next, and at which tempo it comes. One that is done for today, since another key was not clean, comes once
    /// more before the limit.
    func standing(_ key: Int, _ push: Push) -> (climb: Climb, tempo: Int, isNext: Bool) {
        var own = self
        own.turn(to: key, push)
        let isNext = !isOver && own.queue.first == key
        return (own, isNext || isOver ? own.tempo : clean ?? fallen ?? (failed.contains(key) ? slower(tempo, push) : tempo), isNext)
    }

    /// Counts what stood on the page. One that comes once more changes nothing of what follows.
    mutating func count(_ turn: Turn, of key: Int, at now: Int, _ push: Push, name: (Int) -> String = { _ in "" }) -> String {
        guard !isOver else { return "\(turn == .clean ? "clean" : "not clean") at \(say(now)) once more" }
        self.turn(to: key, push)
        if queue.first == key, tempo == now { return count(turn, push, name: name) }
        slip(turn, key, at: now)
        let best = max(fastest?[key] ?? 0, reached[key] ?? 0)
        if turn == .clean { (reached[key], fastest) = (max(reached[key] ?? 0, now), (fastest ?? [:]).merging([key: max(best, now)]) { $1 }) } else if now >= best { missed = (missed ?? [:]).merging([key: now]) { min($0, $1) } }
        return "\(turn == .clean ? "clean" : "not clean") at \(say(now)) once more"
    }

    /// Slower, until it is clean; there it stays.
    private mutating func fall(to tempo: Int, _ push: Push) {
        needs = 1 + max(0, push.fallen)
        (top, self.tempo, left, way) = (tempo, tempo, needs!, nil)
    }
    /// Begun once more on the same day: what fell below its last clean tempo goes on there.
    func again(_ push: Push) -> Climb {
        guard !isOver, let key = queue.first, let last = reached[key], let top, top < last else { return self }
        var own = self
        (own.top, own.tempo, own.left, own.way) = (last, last, needs ?? max(1, push.again), nil)
        return own
    }
    /// It is on the way down: no tempo was clean yet today.
    var isFalling: Bool { needs != nil && left == needs }

    /// The very first time: which try at the first tempo the next one is.
    var attempt: Int? { !isOver && top == nil && clean == nil && tries ?? 1 > 1 ? (tried?[key] ?? 0) + 1 : nil }

    /// The new key that tells whether another one comes: the first one of the day, and one whose first try was not clean.
    var unsure: Int? { opens != true || clean != nil || limit != nil || isOver ? nil : queue.first { tried?[$0] != nil } ?? (reached.isEmpty ? queue.first : nil) }

    /// What is played next.
    var key: Int { queue.first ?? keys[0] }
    /// The keys that had a mistake are played by themselves.
    var isAlone: Bool { top != nil }
    /// The walls that stand after today: of the keys that failed, and of those that are not past theirs.
    var stand: [Int: Int] { walls.filter { reached[$0.key] ?? 0 < $0.value }.merging(held ?? [:]) { $1 }.merging(limit.map { limit in failed.filter { limit > before[$0] ?? 0 || isSlower($0) }.map { ($0, limit) } } ?? []) { $1 } }

    /// A mistake at a tempo that was clean before, and faster than what is clean today; clean there, it is forgotten.
    private mutating func slip(_ turn: Turn, _ key: Int, at now: Int) {
        let best = max(fastest?[key] ?? 0, reached[key] ?? 0)
        if turn == .clean { slips?[key]?.removeAll { $0 <= now } } else if now > best, now <= before[key] ?? 0 { slips = (slips ?? [:]).merging([key: [now]], uniquingKeysWith: +) }
    }
    private func isSlower(_ key: Int) -> Bool { slips?[key]?.count ?? 0 >= slipsMost ?? Push().slips }
    /// What the next day begins from. A slip ends the climb of the day, but the limit stays, and what was clean before; so it does where another key ended the climb.
    func kept(_ key: Int) -> (tempo: Int, limit: Int?, slips: [Int])? {
        guard let last = before[key], !isSlower(key) else { return (reached[key] ?? (isOver ? Self.slowest : before[key])).map { ($0, missed?[key] ?? limits?[key], []) } }
        return (max(last, reached[key] ?? 0), missed?[key].flatMap { $0 > last ? $0 : nil } ?? limits?[key], slips?[key] ?? [])
    }

    private func faster(_ push: Push) -> Int {
        let before = top == nil ? before.values.min() : queue.first.flatMap { self.before[$0] }, step = tempo < before ?? 0 ? 2 * push.faster : push.faster, next = max(tempo + 1, Int((Double(tempo) * (1 + Double(step) / 100)).rounded()))
        // Not in one leap over what was clean before.
        if let before, tempo < before, next > before { return before }
        return next
    }

    private func slower(_ tempo: Int, _ share: Double) -> Int { max(Self.slowest, min(tempo - 1, Int((Double(tempo) * share).rounded()))) }
    /// One step down, as far as one goes up.
    private func slower(_ tempo: Int, _ push: Push) -> Int { slower(tempo, 100 / Double(100 + push.faster)) }
    /// Where nothing went yet: halfway to the tempo at which it should go, as long as that is more than two steps, then there; below it, and where nothing is known, step by step.
    private func lower(_ tempo: Int, _ push: Push) -> Int {
        let next = slower(tempo, push)
        guard let known, known < next, reached.isEmpty else { return next }
        let half = (tempo + known) / 2
        return half <= slower(next, push) ? half : known
    }

    /// Counts one time through it, and says how it goes on. `name`: of a key.
    mutating func count(_ turn: Turn, _ push: Push, name: (Int) -> String = { _ in "" }) -> String {
        guard !isOver, let key = queue.first else { return "" }
        let now = tempo
        if turn != .clean, top == nil, clean == nil, let tries, tried?[key] ?? 0 < tries - 1 {
            // Read for the first time: this one changes nothing.
            tried = (tried ?? [:]).merging([key: 1], uniquingKeysWith: +)
            return "\(keys.count == 1 || name(key).isEmpty ? "" : name(key) + " ")not clean at \(say(now)): once more at \(say(now))"
        }
        slip(turn, key, at: now)
        let best = max(fastest?[key] ?? 0, reached[key] ?? 0)
        if turn == .clean { (reached[key], fastest) = (now, (fastest ?? [:]).merging([key: max(best, now)]) { $1 }) } else if now >= best { missed = (missed ?? [:]).merging([key: now]) { min($0, $1) } }
        if let top { return alone(turn == .clean, key, top, push, name) }

        if turn != .clean, opens == true, clean == nil {
            // The first new key that does not go: those after it wait until it does. What was heard of them and was clean stays.
            (keys, queue, failed, limit, fallen) = (keys.filter { $0 == key || reached[$0] != nil }, [key], [key], now, lower(now, push))
            begin(push)
            return "\(name(key).isEmpty ? "" : name(key) + " ")not clean at \(say(now)): no other key today, now \(say(tempo))"
        }
        let all = keys.count > 2 ? " in all \(keys.count) keys" : keys.count == 2 ? " in both keys" : ""
        if turn != .clean {
            limit = now
            if clean == nil, failed.count + 1 >= min(3, keys.count), 2 * (failed.count + 1) > keys.count - queue.count + 1 {
                // The first time through, and more keys fail than not: it began too fast. These, and those that were not heard yet, each by itself.
                (queue, failed) = (failed + queue, [])
                guard now > Self.slowest else {
                    isOver = true
                    return "not clean at \(say(now)): rests until tomorrow"
                }
                fallen = lower(now, push)
                begin(push)
                return "not clean at \(say(now)), too fast to begin with: \(keys.count == 1 || name(queue[0]).isEmpty ? "" : name(queue[0]) + " alone, ")now \(say(tempo))"
            }
            if keys.count == 1, let clean {
                // It came up just now: back before the limit at once.
                (top, tempo, left, way) = (clean, clean, max(1, push.again), nil)
                return "\(say(now)) is the limit today, back to \(say(clean))"
            }
            failed.append(key)
        }
        queue.removeFirst()
        guard queue.isEmpty else { return turn == .clean ? "clean at \(say(now))" : "\(say(now)) is the limit today" }
        guard failed.isEmpty else {
            // At the first tempo already: these keys come slower, the others were fine.
            if clean == nil { fallen = lower(now, push) }
            queue = failed
            begin(push)
            return "\(say(now)) is the limit today: \(Self.list(failed.map(name))) alone now, " + (clean.map { "from \(say(tempo)) up to \(say($0))" } ?? "now \(say(tempo))")
        }
        clean = now
        if opens == true, goesOn != true {
            isOver = true
            return "clean at \(say(now)) in \(keys.count == 1 ? "the last new key" : "all \(keys.count) new keys"): rests until tomorrow"
        }
        let next = min(most, faster(push))
        if now >= most {
            isOver = true
            return "clean\(all) at \(say(now)), fast enough: rests until tomorrow"
        }
        (tempo, queue) = (next, keys)
        return "clean\(all) at \(say(now)), now \(say(next))"
    }

    /// A key by itself. A mistake on the way up is a limit as well: no faster than what was clean before it.
    private mutating func alone(_ isClean: Bool, _ key: Int, _ top: Int, _ push: Push, _ name: (Int) -> String) -> String {
        let now = tempo, own = keys.count == 1 || name(key).isEmpty ? "" : name(key) + " "
        guard isClean else {
            // As slow as it can be: another day.
            guard now > Self.slowest else { return done("\(own)not clean at \(say(now))", push, name) }
            if let way, way < now { (self.top, tempo, left) = (way, way, max(1, push.again)) } else if reached[key] == nil || needs != nil { fall(to: lower(now, push), push) } else {
                (tempo, left, self.way) = (slower(now, push), max(1, push.again), nil)
                self.top = tempo
            }
            return "\(own)not clean at \(say(now)), \(isFalling ? "now" : "back to") \(say(tempo))"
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
        let key = queue.removeFirst(), text = text + (walls[key].map { reached[key] ?? 0 >= $0 && held?[key] == nil ? ", past the old limit" : "" } ?? "")
        // After a start that was too fast for most keys the next one begins where the best of these was clean.
        if fallen != nil, failed.isEmpty, let limit, let best = reached.values.filter({ $0 < limit }).max() { fallen = best }
        guard let next = queue.first else {
            isOver = true
            // Tomorrow it is only about the keys whose wall stands.
            let stand = keys.count > 1 || !walls.isEmpty ? keys.filter { self.stand[$0] != nil } : []
            return text + (keys.count == 1 && walls.isEmpty ? missed?[key].map { ", below the limit of \(say($0))" } ?? "" : "") + ": rests until tomorrow" + (stand.isEmpty ? walls.isEmpty ? "" : ", then all keys again" : ", then \(Self.list(stand.map(name))) again")
        }
        begin(push)
        return "\(text); \(name(next)) alone now, " + (fallen == nil ? "from \(say(tempo)) up to \(say(top!))" : "\(say(tempo))")
    }

    /// The tempo of the beat.
    func say(_ tempo: Int) -> Int { Int((Double(tempo) / max(0.25, per)).rounded()) }

    static func list(_ names: [String]) -> String { names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " and " + names.last! }
}

/// How fast each exercise and each passage was clean, in quarter notes a minute, and which are put away today.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }
    /// What was clean in a key at the end of its last day, whether it was put away then, the limit on the last day that had one, and the slips since.
    struct Last: Codable, Equatable { var tempo: Int, day: Int, isOver: Bool, limit: Int? = nil, slips: [Int]? = nil }

    /// An exercise of the automatic mode, over the days: at which tempo all its keys were clean after each of its last turns, whether it is
    /// done, and when it comes back. `atGoal`: on how many days it was clean in all keys at the tempo that is wanted.
    /// `opened`: the day from which it makes room for others. `count`: how many turns it had in all.
    /// `stood`: in how many turns in a row the same keys came to their wall and not past it.
    struct Record: Codable, Equatable {
        var turns: [Int] = [], isDone = false, due = 0, gap = 0, atGoal: Int? = nil, opened: Int? = nil, count: Int? = nil, stood: Int? = nil
        /// The speed that gave it its shape when it was new, and its first tempo: each of its keys begins like that.
        var shape: Int? = nil, first: Int? = nil

        /// For the log.
        func account(_ today: Int) -> String { "\(isDone ? "done" : gap > 0 ? "stuck" : "on its way"), \(count ?? 0) turns, \(atGoal ?? 0) days at its goal, the last tempos \(turns), again in \(due - today) days" }
    }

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
    /// By the exercise and the key: its last turns, try by try; and by the exercise the wall at which it stands (Wall.swift).
    var turns: [String: [Wall.Turn]]
    var stops: [String: Wall]
    /// The checks set another day.
    @ObservationIgnored var today: () -> Int = { Date.days(since: 2026) }
    @ObservationIgnored private let isKept: Bool

    init(isKept: Bool = true) {
        func saved<Value: Decodable>(_ key: String) -> [String: Value] { !isKept ? [:] : Kept.defaults([String: Value].self, key) ?? [:] }
        (self.isKept, best, last, climbs, walls, records, spots, turns, stops) = (isKept, saved("speeds"), saved("lastSpeeds"), saved("climbs"), saved("walls"), saved("records"), saved("spots"), saved("turns"), saved("stops"))
    }
    func keepWalls() {
        guard isKept else { return }
        Kept.set(turns, "turns")
        Kept.set(stops, "stops")
    }

    /// It was put away today in this key: it comes again tomorrow.
    func rests(_ id: String, _ key: Int) -> Bool { last["\(id):\(key)"].map { $0.isOver && $0.day == today() } ?? false }

    /// The same exercise was put away today, also in another training: "major:run" of the automatic mode is "major:run:2o4" by itself.
    func restsAnywhere(_ id: String) -> Bool { climbs.contains { ($0.key == id || $0.key.hasPrefix(id + ":") || id.hasPrefix($0.key + ":")) && $0.value.isOver && $0.value.day == today() } }

    /// Where it stands today: at the beginning, or where it was broken off; nothing if it is put away in all these keys. `start`: the tempo of the very first time; `isNew`: that is now.
    /// `opens`, `goesOn`, `known`: see `Climb`.
    func climb(_ id: String, _ keys: [Int], start: Int, most: Int = 400, isNew: Bool = false, opens: Bool = false, goesOn: Bool = false, known: Int? = nil, _ push: Push) -> Climb? {
        let open = keys.filter { !rests(id, $0) }, wall = walls[id, default: [:]].filter { open.contains($0.key) }
        if let own = climbs[id], own.day == today(), !own.isOver, own.keys == (own.walls.isEmpty ? open : open.filter { own.walls[$0] != nil }) { return own.again(push) }
        // The other keys rest as long as one of them has its wall, and on the day on which the last one got past it.
        if open.isEmpty || climbs[id].map({ $0.day == today() && $0.isOver && !$0.walls.isEmpty }) == true || wall.isEmpty && keys.contains(where: { walls[id]?[$0] != nil }) { return nil }
        let before = Dictionary(uniqueKeysWithValues: open.compactMap { key in (last["\(id):\(key)"]?.tempo ?? best["\(id):\(key)"]?.tempo).map { (key, $0) } })
        let limits = Dictionary(uniqueKeysWithValues: open.compactMap { key in last["\(id):\(key)"]?.limit.map { (key, $0) } })
        let slips = Dictionary(uniqueKeysWithValues: open.compactMap { key in last["\(id):\(key)"]?.slips.map { (key, $0) } })
        let isUnplayed = before.isEmpty && limits.isEmpty && wall.isEmpty
        return Climb(day: today(), keys: open, start: start, opens: opens && isUnplayed, goesOn: goesOn, known: isNew && isUnplayed ? known : nil, before: before, limits: limits, walls: wall, slips: slips, most: most, holds: stops[id]?.isAtWork == true, isNew: isNew && isUnplayed, push)
    }

    /// It was played before, in any key.
    func knows(_ id: String) -> Bool { records[id] != nil || walls[id] != nil || last.keys.contains { $0.hasPrefix(id + ":") } || best.keys.contains { $0.hasPrefix(id + ":") } }

    /// How much of an exercise is there, 0 to 1: how near each key is to the tempo that is wanted, one that was not played yet by the tempo that
    /// is expected. Once it is done it fades while it is overdue.
    func share(_ id: String, _ keys: [Int], goal: Int, expected: Double = 0) -> Double {
        if let record = records[id], record.isDone { return pow(2, -Double(max(0, today() - record.due)) / Double(2 * max(1, record.gap))) }
        return keys.reduce(0) { $0 + min(1, (last["\(id):\($1)"].map { Double($0.tempo) } ?? expected) / Double(goal)) } / Double(max(1, keys.count))
    }

    /// An exercise of the automatic mode was put away: is it done, stuck, or on its way? `gaps`: the days until it comes back once it is done, at first, and after so many days and so many more that it was late. `stuck`: after so many turns that brought nothing it rests for so many days; `rounds`: it takes so many until each key had one. `enough`: at this tempo already
    /// it makes room for others, with which it takes turns. `days`: on so many days it has to be clean at its tempo.
    func settle(_ id: String, _ keys: [Int], goal: Int, days: Int = 1, enough: Int? = nil, gaps: (first: Int, next: (_ days: Int, _ late: Int) -> Int), stuck: (turns: Int, days: Int), rounds: Int = 1) {
        var record = records[id] ?? Record()
        let before = record.count ?? record.turns.count
        // What was clean today, not what is kept of the days before.
        let own = climbs[id].flatMap { $0.day == today() ? $0 : nil }
        let reached = keys.map { own?.keys.contains($0) == true ? own!.reached[$0] ?? 0 : last["\(id):\($0)"]?.tempo ?? 0 }.min() ?? 0, walls = walls[id]?.count ?? 0
        let longer = record.gap > 0 ? gaps.next(record.gap, today() - record.due) : gaps.first
        let isThere = reached >= goal && walls == 0
        record.stood = own?.walls.isEmpty == false && walls > 0 ? (record.stood ?? 0) + 1 : nil
        if isThere { record.atGoal = (record.atGoal ?? 0) + 1 }
        if isThere, record.atGoal! < days, !record.isDone {
            (record.gap, record.turns) = (0, [])
        } else if isThere {
            record.gap = record.isDone ? longer : gaps.first
            (record.isDone, record.turns) = (true, [])
        } else if let enough, reached >= enough {
            // No rest before it is perfect: it takes turns with the others that are not.
            (record.isDone, record.gap, record.turns) = (false, 0, [])
        } else {
            (record.isDone, record.gap) = (false, 0)
            record.turns = (record.turns + [keys.reduce(0) { $0 + (last["\(id):\($1)"]?.tempo ?? 0) } / max(1, keys.count)]).suffix(stuck.turns * rounds + 1)
            if isStuck(record, stuck.turns, rounds) { (record.turns, record.gap) = ([record.turns.last!], stuck.days) }
        }
        if record.opened == nil, let enough, reached >= enough { record.opened = today() }
        record.count = before + 1
        record.due = today() + max(1, record.gap)
        records[id] = record
        if isKept { Kept.set(records, "records") }
    }

    func shape(_ id: String, _ speed: Double, first: Int?) {
        records[id]?.shape = Int(speed.rounded())
        records[id]?.first = first
        keepRecords()
    }

    /// The check-up passed it at this tempo. It was not played there: the first mistake up to it is no slip.
    func take(_ id: String, _ keys: [Int], tempo: Int, due: Int, _ push: Push) {
        for key in keys where last["\(id):\(key)"] == nil { last["\(id):\(key)"] = Last(tempo: tempo, day: 0, isOver: false, slips: Array(repeating: tempo, count: push.slips - 1)) }
        records[id] = Record(due: due, opened: today())
        keepRecords()
        if isKept { Kept.set(last, "lastSpeeds") }
    }

    // MARK: A smaller part

    func note(_ places: [(place: Int, hand: Int)], of id: String, _ key: Int) {
        guard !places.isEmpty else { return }
        spots["\(id):\(key)"] = ((spots["\(id):\(key)"] ?? []) + places.map { [$0.place, $0.hand] }).suffix(30)
        if isKept { Kept.set(spots, "spots") }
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
    func isStuck(_ id: String, _ turns: Int, _ rounds: Int = 1) -> Bool { records[id].map { !$0.isDone && isStuck($0, turns, rounds) } ?? false }
    /// While the same keys stand at their wall each turn counts, else so many in which each key had one.
    private func isStuck(_ own: Record, _ some: Int, _ rounds: Int) -> Bool {
        let turns = own.stood ?? 0 >= some ? some : some * rounds
        return turns > 0 && own.turns.count > turns && Double(own.turns.last!) < 1.05 * Double(own.turns[own.turns.count - 1 - turns])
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
        Kept.set(last, "lastSpeeds"); Kept.set(climbs, "climbs"); Kept.set(walls, "walls"); Kept.set(spots, "spots")
    }

    /// It rests for so many days.
    func rest(_ id: String, days: Int) {
        records[id, default: Record()].due = today() + days
        keepRecords()
    }

    private func keepRecords() { if isKept { Kept.set(records, "records") } }

    /// What was deleted begins from the start if it comes again. `gone`: asked of the name of the exercise, without a key.
    func forget(_ gone: (String) -> Bool) {
        func name(_ id: String) -> String { String(id.prefix { $0 != "~" }) }
        func own(_ id: String) -> String { id.split(separator: ":").dropLast().joined(separator: ":") }
        (best, last) = (best.filter { !gone(name(own($0.key))) }, last.filter { !gone(name(own($0.key))) })
        (climbs, walls, records) = (climbs.filter { !gone(name($0.key)) }, walls.filter { !gone(name($0.key)) }, records.filter { !gone(name($0.key)) })
        (turns, stops) = (turns.filter { !gone(name(own($0.key))) }, stops.filter { !gone($0.key) })
        keepWalls()
        guard isKept else { return }
        Kept.set(best, "speeds"); Kept.set(last, "lastSpeeds"); Kept.set(climbs, "climbs"); Kept.set(walls, "walls"); Kept.set(records, "records")
    }

    /// Keeps where it stands. `clean`: the key and the tempo that were clean just now; whether that was never so fast before.
    func keep(_ climb: Climb, of id: String, clean: (key: Int, tempo: Int)?) -> Bool {
        climbs = climbs.filter { $0.value.day == climb.day }
        climbs[id] = climb
        for key in climb.keys {
            guard let own = climb.kept(key) else { continue }
            last["\(id):\(key)"] = Last(tempo: own.tempo, day: climb.day, isOver: climb.isOver, limit: own.limit, slips: own.slips)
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
            Kept.set(climbs, "climbs")
            Kept.set(last, "lastSpeeds")
            Kept.set(walls, "walls")
            if isBest { Kept.set(best, "speeds") }
        }
        return isBest
    }
}
